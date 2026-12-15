import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// The Sections page, in two tabs:
//   Installed     every section on its own: version, where it came from,
//                 whether it is the latest; Update and Remove; install one
//                 section from a GitHub link
//   Get & share   paste a deck code or link and get it; share your deck as a
//                 code; the links you follow (OmaCentral's own first)
// Everything shared is a deck: sections, and usually where they go. Opening one
// shows a preview: which decks it offers, a grid of the chosen one, and every
// section ticked or not. Get installs the ticked ones and, if chosen, arranges
// the main page like the deck.
// It owns no logic: scripts/omacentral-sections and scripts/omacentral-layout do, and print
// one JSON object per call. `status` (local, quick) feeds both tabs; `poll`
// (Reload) fetches first. Both also write ~/.cache/omacentral/status.json.
Column {
  id: mg

  property string pluginDir: ""
  property string tab: "installed"

  signal back()
  signal registryChanged()
  signal editRequested()

  // ---- state from status.json -------------------------------------------
  property var sections: []
  property var sources: []
  property var presets: []
  property var layoutState: ({})
  property var badges: ({})
  property string polledAt: ""

  property bool polling: false
  property bool loading: false
  property string message: ""
  property bool messageError: false
  property bool needsRestart: false

  // The OmaCentral version this code is. Qt keeps loaded QML cached until the shell
  // restarts (`omarchy plugin update` only reloads plugins), so after OmaCentral
  // updates, manifest.json on disk is newer than the code running here. Kept
  // equal to manifest.json by scripts/validate.sh.
  readonly property string codeVersion: "0.16.0"
  property string diskVersion: ""
  readonly property bool staleCode: diskVersion !== "" && diskVersion !== codeVersion

  FileView {
    path: mg.pluginDir !== "" ? mg.pluginDir + "/manifest.json" : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { mg.diskVersion = String(JSON.parse(text()).version || "") } catch (e) {}
    }
  }

  // Installed tab
  property string armedId: ""
  // A section whose update was refused for local edits: its row then offers
  // to replace the copy (update --force), so the UI is never stuck there.
  property string forceId: ""
  property string busyId: ""
  property bool installing: false

  // Get & share tab
  property var opened: null           // what `open` printed, or null
  property string openInput: ""
  property string openPath: ""
  property int deckIndex: 0
  property var takes: ({})            // section id -> ticked
  property bool useLayout: true
  property string shareBusy: ""       // "open", "get", "code", "export", "undo", or a link id
  property string linkArmedId: ""
  property string code: ""

  readonly property var deck: opened && opened.decks && opened.decks.length > deckIndex
    ? opened.decks[deckIndex] : null

  readonly property string sectionsHelper: pluginDir + "/scripts/omacentral-sections"
  readonly property string layoutHelper: pluginDir + "/scripts/omacentral-layout"
  // OmaCentral's spatial cursor stands down while any field on this page has focus.
  readonly property bool keyboardEditing: urlField.typing || pathField.typing
    || getField.typing || getPathField.typing
  readonly property string statusPath: Quickshell.env("HOME") + "/.cache/omacentral/status.json"

  spacing: Style.space(4)

  function applyStatus(res) {
    if (!res || res.ok !== true) return
    sections = res.sections || []
    sources = res.sources || []
    presets = res.presets || []
    layoutState = res.layout || ({})
    badges = res.badges || ({})
    polledAt = String(res.polledAt || "")
  }

  // Quick and local: what is installed, what each source lists, the layouts.
  function refresh() {
    if (statusProc.running) { statusAgain = true; return }
    loading = true
    statusProc.running = true
  }
  property bool statusAgain: false

  // Fetch everything, then the same.
  function poll() {
    if (pollProc.running) return
    polling = true
    message = ""
    pollProc.running = true
  }

  function say(text, isError) {
    message = String(text || "")
    messageError = isError === true
  }

  function run(proc, args) {
    proc.command = args
    proc.running = true
  }

  function act(args, id) {
    if (busyId !== "") return
    busyId = id
    message = ""
    run(actProc, ["bash", sectionsHelper].concat(args))
  }

  // Open anything pasted (or a followed link's id) as a preview.
  function openShare(input, path, preferDeck) {
    if (shareBusy !== "") return
    input = String(input || "").trim()
    if (input === "") { say("Paste a deck code or a link first", true); return }
    openInput = input
    openPath = String(path || "").trim()
    preferredDeck = String(preferDeck || "")
    shareBusy = "open"
    message = ""
    var args = ["bash", sectionsHelper, "open", input]
    if (openPath !== "") args = args.concat(["--path", openPath])
    run(openProc, args)
  }
  property string preferredDeck: ""

  function closeShare() {
    opened = null
    deckIndex = 0
    takes = ({})
  }

  function chooseDeck(i) {
    deckIndex = i
    var d = opened.decks[i]
    var t = ({})
    for (var k = 0; k < d.sections.length; k++) t[d.sections[k].id] = d.sections[k].take === true
    takes = t
    useLayout = d.hasLayout === true
  }

  function setTake(id, on) {
    var t = ({})
    for (var k in takes) t[k] = takes[k]
    t[id] = on
    takes = t
  }

  // What Get would do with the current ticks.
  readonly property int toInstall: {
    if (!deck) return 0
    var n = 0
    for (var i = 0; i < deck.sections.length; i++) {
      var e = deck.sections[i]
      if (takes[e.id] && !e.have && e.available) n++
    }
    return n
  }
  readonly property bool willArrange: deck !== null && deck.hasLayout === true && useLayout
  readonly property string getLabel: {
    if (!deck) return ""
    if (willArrange && toInstall > 0) return "Get " + toInstall + (toInstall === 1 ? " section" : " sections") + " and apply"
    if (willArrange) return "Apply this layout"
    if (toInstall > 0) return "Get " + toInstall + (toInstall === 1 ? " section" : " sections")
    return "Nothing to get"
  }

  function getShare() {
    if (!deck || shareBusy !== "") return
    var ids = []
    for (var i = 0; i < deck.sections.length; i++)
      if (takes[deck.sections[i].id]) ids.push(deck.sections[i].id)
    var args = ["bash", sectionsHelper, "get", openInput, "--deck", String(deck.id), "--take", ids.join(",")]
    if (openPath !== "") args = args.concat(["--path", openPath])
    if (willArrange) args.push("--layout")
    shareBusy = "get"
    message = ""
    run(getProc, args)
  }

  function ago(iso) {
    if (!iso) return ""
    var t = Date.parse(iso)
    if (isNaN(t)) return ""
    var s = Math.max(0, Math.round((Date.now() - t) / 1000))
    if (s < 60) return "just now"
    if (s < 3600) return Math.round(s / 60) + " min ago"
    if (s < 86400) return Math.round(s / 3600) + " h ago"
    return Math.round(s / 86400) + " d ago"
  }

  // ---- installed rows ----------------------------------------------------
  function originText(s) {
    if (s.kind === "host") return ""
    var out = String(s.origin || "")
    var via = s.via || ({})
    if ((via.type || "github") === "github" && s.slug)
      out += " · " + s.slug + (s.path ? "/" + s.path : "")
    if (s.originState) out += " (" + s.originState + ")"
    return out
  }

  // Version and origin first, the check's verdict last: while checking, a
  // spinner holds the verdict's place, so nothing before it moves.
  function statusText(s) {
    var out = String(s.versionLabel || "") || "no version"
    var from = originText(s)
    if (from !== "") out += "  ·  " + from
    if (polling) return out + "  ·"
    if (s.state === "latest") out += "  ·  latest"
    else if (s.state === "update") out += "  ·  " + String(s.latestLabel || "newer") + " available"
    else if (s.state === "ahead") out += "  ·  ahead of GitHub"
    else if (s.state === "unknown") out += "  ·  not checked"
    else if (s.state === "gone") out += "  ·  no longer in its repository"
    else if (s.state === "local") out += "  ·  local"
    if (s.dirty === true) out += "  ·  edited here"
    return out
  }

  // ---- processes ---------------------------------------------------------
  FileView {
    path: mg.statusPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { mg.applyStatus(JSON.parse(text() || "{}")) } catch (e) {}
    }
  }

  Process {
    id: statusProc
    command: ["bash", mg.sectionsHelper, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try { mg.applyStatus(JSON.parse(String(text || "{}"))) } catch (e) {}
      }
    }
    onExited: {
      mg.loading = false
      if (mg.statusAgain) { mg.statusAgain = false; mg.refresh() }
    }
  }

  Process {
    id: pollProc
    command: ["bash", mg.sectionsHelper, "poll"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var res = JSON.parse(String(text || "{}"))
          if (res.ok === false) mg.say(res.error, true)
          else mg.applyStatus(res)
        } catch (e) {}
      }
    }
    onExited: mg.polling = false
  }

  Process {
    id: actProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var id = mg.busyId
        mg.busyId = ""
        var raw = String(text || "").trim()
        try {
          var res = JSON.parse(raw)
          if (res.ok === false) {
            if (/local edits/.test(String(res.error || ""))) {
              mg.forceId = id
              mg.say("This copy was changed on this machine. Replace my copy discards those changes.", true)
            } else {
              mg.say(res.error || "that did not work", true)
            }
          } else {
            mg.forceId = ""
            if (res.updated) { mg.needsRestart = true; mg.say("Updated " + id + (res.now && res.now !== id ? " (now " + res.now + ")" : "")) }
            if (res.removed) mg.say("Removed " + id)
            mg.registryChanged()
          }
        } catch (e) {
          mg.say(raw !== "" ? raw : "that did not work", true)
        }
        mg.refresh()
      }
    }
  }

  Process {
    id: installProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        mg.installing = false
        try {
          var res = JSON.parse(String(text || "{}"))
          if (res.ok === true) {
            urlField.text = ""
            pathField.text = ""
            mg.say("Installed " + String(res.title || res.id) + ". It starts hidden: place it from Edit → + Add.")
            mg.registryChanged()
          } else {
            mg.say(res.error || "install failed", true)
          }
        } catch (e) { mg.say("install failed", true) }
        mg.refresh()
      }
    }
  }

  Process {
    id: openProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        mg.shareBusy = ""
        var res = null
        try { res = JSON.parse(String(text || "{}")) } catch (e) {}
        if (!res || res.ok !== true) { mg.say(res && res.error ? res.error : "that could not be opened", true); return }
        if (!res.decks || res.decks.length === 0) { mg.say("There is nothing to get there", true); return }
        mg.opened = res
        // A deck that changed since it was applied first; else the asked one.
        var pick = 0
        for (var i = 0; i < res.decks.length; i++) {
          if (res.decks[i].id === mg.preferredDeck) { pick = i; break }
          if (res.decks[i].changed) pick = i
        }
        mg.chooseDeck(pick)
        mg.refresh()
      }
    }
  }

  Process {
    id: getProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        mg.shareBusy = ""
        var res = null
        try { res = JSON.parse(String(text || "{}")) } catch (e) {}
        if (!res) { mg.say("that did not work", true); mg.refresh(); return }
        var parts = []
        var n = (res.installed || []).length
        if (n > 0) parts.push("Installed " + res.installed.map(function(x) { return x.title }).join(", "))
        if (res.applied) parts.push("arranged the main page like " + res.deck)
        else if (n > 0) parts.push("hidden until you place " + (n === 1 ? "it" : "them") + " from Edit → + Add")
        if (res.ok === false) mg.say(res.error || "that did not work", true)
        else mg.say(parts.length ? parts.join("; ") + "." : "Nothing to do: you have all of it.")
        if (n > 0) mg.registryChanged()
        if (res.ok !== false) {
          if (res.link) mg.say(mg.message + " Following " + res.name + ": Reload shows what changes.")
          mg.closeShare()
        }
        mg.refresh()
      }
    }
  }

  Process {
    id: linkProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var what = mg.shareBusy
        mg.shareBusy = ""
        try {
          var res = JSON.parse(String(text || "{}"))
          if (res.ok === false) mg.say(res.error, true)
          else if (res.removed) mg.say("Stopped following. What you got from it stays installed.")
          else if (res.code) {
            mg.code = res.code
            Quickshell.execDetached(["wl-copy", res.code])
            var note = res.unshareable && res.unshareable.length
              ? " Not in it, because they have no repository: " + res.unshareable.join(", ") + "." : ""
            mg.say("Copied a code for " + res.count + " sections. Paste it anywhere; whoever opens it gets your deck." + note)
          } else if (res.refreshed !== undefined) mg.say("Refreshed")
        } catch (e) { mg.say("that did not work", true) }
        mg.refresh()
      }
    }
  }

  Process {
    id: layoutProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var what = mg.shareBusy
        mg.shareBusy = ""
        try {
          var res = JSON.parse(String(text || "{}"))
          if (res.ok === false) mg.say(res.error, true)
          else if (what === "export") mg.say("Saved " + res.count + " tiles to " + res.path)
          else if (what === "undo") mg.say("Put back the layout from before")
        } catch (e) { mg.say("that did not work", true) }
        mg.refresh()
      }
    }
  }

  Timer {
    id: disarm
    interval: 3500
    onTriggered: { mg.armedId = ""; mg.linkArmedId = "" }
  }

  // ---- small parts ---------------------------------------------------------
  component Chip: Rectangle {
    id: chip
    property string label: ""
    property bool primary: false
    property bool warn: false
    property bool busy: false
    property bool active: true
    signal picked()

    width: chipRow.implicitWidth + Style.space(16)
    height: Style.space(20)
    radius: Style.cornerRadius
    opacity: chip.active ? 1 : 0.45
    color: chipMouse.containsMouse && chip.active
      ? Util.alpha(chip.warn ? Color.urgent : Color.accent, Style.hoverFillAlpha)
      : "transparent"
    border.width: 1
    border.color: chip.primary ? Util.alpha(Color.accent, 0.55)
      : chip.warn ? Util.alpha(Color.urgent, 0.6)
      : Util.alpha(Color.foreground, 0.32)

    Row {
      id: chipRow
      anchors.centerIn: parent
      spacing: Style.space(4)

      Spinner {
        visible: chip.busy
        anchors.verticalCenter: parent.verticalCenter
        color: chipText.color
      }

      Text {
        id: chipText
        anchors.verticalCenter: parent.verticalCenter
        text: chip.label
        color: chip.primary ? Color.accent : chip.warn ? Color.urgent : Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    MouseArea {
      id: chipMouse
      anchors.fill: parent
      anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
      hoverEnabled: true
      enabled: chip.active && !chip.busy
      cursorShape: Qt.PointingHandCursor
      onClicked: chip.picked()
    }
  }

  component Spinner: Text {
    id: spin
    text: "󰦖"
    color: Util.alpha(Color.foreground, 0.55)
    font.family: Style.font.family
    font.pixelSize: Style.font.caption

    RotationAnimator on rotation {
      running: spin.visible && !Style.reduceMotion
      from: 0; to: 360
      duration: Style.duration(800)
      loops: Animation.Infinite
    }
  }

  component Caps: Text {
    color: Util.alpha(Color.foreground, 0.45)
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.letterSpacing: 1.5
  }

  component Note: Text {
    width: parent ? parent.width : 0
    wrapMode: Text.Wrap
    color: Util.alpha(Color.foreground, 0.45)
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
  }

  component Rule: Rectangle {
    width: parent ? parent.width : 0
    height: 1
    color: Util.alpha(Color.foreground, 0.1)
  }

  component Pill: Rectangle {
    property string label: ""
    property color tone: Color.accent
    width: pillText.implicitWidth + Style.space(8)
    height: pillText.implicitHeight + Style.space(2)
    radius: height / 2
    color: Util.alpha(tone, 0.16)

    Text {
      id: pillText
      anchors.centerIn: parent
      text: parent.label
      color: parent.tone
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.bold: true
    }
  }

  component Entry: Rectangle {
    property alias text: input.text
    // Read by OmaCentral's key catcher (keyboardEditing, above): while typing here,
    // arrows and letters belong to the field, not to the grid cursor.
    readonly property bool typing: input.activeFocus
    property string placeholder: ""
    signal accepted()
    width: parent ? parent.width : 0
    height: Style.space(28)
    radius: Style.cornerRadius
    color: Util.alpha(Color.foreground, 0.05)
    border.width: 1
    border.color: input.activeFocus ? Util.alpha(Color.accent, 0.7) : Util.alpha(Color.foreground, 0.22)

    Text {
      anchors.fill: parent
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      verticalAlignment: Text.AlignVCenter
      visible: input.text === ""
      text: parent.placeholder
      color: Util.alpha(Color.foreground, 0.35)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    TextInput {
      id: input
      anchors.fill: parent
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      verticalAlignment: TextInput.AlignVCenter
      color: Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      clip: true
      selectByMouse: true
      Accessible.role: Accessible.EditableText
      Accessible.name: parent.placeholder
      Keys.onEscapePressed: input.focus = false
      onAccepted: parent.accepted()
    }
  }

  // One line of a preview: "Hides  Battery, Calendar".
  component Change: Text {
    property string head: ""
    property var items: []
    visible: items.length > 0
    width: parent ? parent.width : 0
    wrapMode: Text.Wrap
    textFormat: Text.StyledText
    text: "<b>" + head + "</b>  " + items.join(", ")
    color: Util.alpha(Color.foreground, 0.75)
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
  }

  // A two-line row: title, a caption under it, actions on the right.
  component Line: Item {
    id: line
    property string title: ""
    property string caption: ""
    property color captionColor: Util.alpha(Color.foreground, 0.55)
    property bool spinning: false
    property alias actions: actionRow.data
    property alias badge: badgeSlot.data
    // Rows hide their quieter actions (Remove) until the pointer is on them.
    readonly property bool hovered: lineHover.hovered
    width: parent ? parent.width : 0
    height: Style.space(40)

    HoverHandler { id: lineHover }

    Column {
      anchors.left: parent.left
      anchors.right: actionRow.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      spacing: 1

      Row {
        width: parent.width
        spacing: Style.space(6)

        Text {
          id: titleText
          width: Math.min(implicitWidth, parent.width - badgeSlot.width - parent.spacing)
          elide: Text.ElideRight
          text: line.title
          color: Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
        }

        Item {
          id: badgeSlot
          width: childrenRect.width
          height: titleText.height
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(4)

        Text {
          id: cap
          width: Math.min(implicitWidth, parent.width - (spin.visible ? spin.width + parent.spacing : 0))
          elide: Text.ElideRight
          text: line.caption
          color: line.captionColor
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Spinner {
          id: spin
          visible: line.spinning
          anchors.verticalCenter: cap.verticalCenter
        }
      }
    }

    Row {
      id: actionRow
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)
    }
  }

  // ---- header: ← OmaCentral › Sections ------------------------------- Reload
  Item {
    width: parent.width
    height: Style.space(24)

    Rectangle {
      id: backArrow
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(24)
      height: Style.space(24)
      radius: Style.cornerRadius
      color: arrowMouse.containsMouse ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent"
      border.width: 1
      border.color: Util.alpha(Color.foreground, Style.normalBorderAlpha)

      Text {
        anchors.centerIn: parent
        text: "←"
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      MouseArea {
        id: arrowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: mg.back()
      }
    }

    Text {
      id: backText
      anchors.left: backArrow.right
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: "OmaCentral"
      color: backMouse.containsMouse ? Color.accent : Util.alpha(Color.foreground, 0.6)
      font.family: Style.font.family
      font.pixelSize: Style.font.title

      MouseArea {
        id: backMouse
        anchors.fill: parent
        anchors.margins: -Style.space(4)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: mg.back()
      }
    }

    Text {
      id: crumb
      anchors.left: backText.right
      anchors.leftMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      text: "›"
      color: Util.alpha(Color.foreground, 0.4)
      font.family: Style.font.family
      font.pixelSize: Style.font.title
    }

    Text {
      id: crumbTitle
      anchors.left: crumb.right
      anchors.leftMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      text: "Sections"
      color: Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.title
      font.bold: true
    }

    // Between the title and Reload, never under either: cut short when the
    // card is narrow.
    Text {
      anchors.left: crumbTitle.right
      anchors.leftMargin: Style.space(12)
      anchors.right: reloadChip.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      elide: Text.ElideRight
      text: mg.polling ? "Checking…"
        : mg.polledAt !== "" ? "Checked " + mg.ago(mg.polledAt) : "Not checked yet"
      color: Util.alpha(Color.foreground, 0.45)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Chip {
      id: reloadChip
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      label: "Reload"
      busy: mg.polling
      onPicked: mg.poll()
    }
  }

  // ---- tabs ----
  Item {
    width: parent.width
    height: Style.space(28)

    Row {
      anchors.left: parent.left
      anchors.bottom: parent.bottom
      spacing: Style.space(16)

      Repeater {
        model: [
          { id: "installed", label: "Installed", count: Number(mg.badges.installed || 0) },
          { id: "share", label: "Get & share", count: Number(mg.badges.sources || 0) }
        ]

        delegate: Item {
          id: tabItem
          required property var modelData
          readonly property bool current: mg.tab === modelData.id
          width: tabRow.implicitWidth
          height: Style.space(26)

          Row {
            id: tabRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(5)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: tabItem.modelData.label
              color: tabItem.current ? Color.foreground
                : tabMouse.containsMouse ? Color.accent : Util.alpha(Color.foreground, 0.55)
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.bold: tabItem.current
            }

            Pill {
              visible: tabItem.modelData.count > 0
              anchors.verticalCenter: parent.verticalCenter
              label: String(tabItem.modelData.count)
            }
          }

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 2
            radius: 1
            visible: tabItem.current
            color: Color.accent
          }

          MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { mg.tab = tabItem.modelData.id; mg.message = "" }
          }
        }
      }
    }
  }

  Rule {}

  // After an update the running shell still holds the old code.
  Item {
    visible: mg.needsRestart || mg.staleCode
    width: parent.width
    height: Style.space(26)

    // Short, and stops before the button: it never runs under it.
    Text {
      anchors.left: parent.left
      anchors.right: restartChip.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: mg.staleCode ? "OmaCentral " + mg.diskVersion + " is ready" : "Updated"
      elide: Text.ElideRight
      color: Color.accent
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Chip {
      id: restartChip
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      label: "Restart shell"
      primary: true
      onPicked: Quickshell.execDetached(["omarchy", "restart", "shell"])
    }
  }

  // What the last action did, on every tab.
  Note {
    visible: mg.message !== ""
    text: mg.message
    color: mg.messageError ? Color.urgent : Util.alpha(Color.foreground, 0.7)
  }

  // ======================================================================
  // Installed
  // ======================================================================
  Column {
    width: parent.width
    spacing: Style.space(2)
    visible: mg.tab === "installed"

    Repeater {
      model: mg.sections

      delegate: Line {
        id: row
        required property var modelData
        readonly property bool armed: mg.armedId === modelData.id
        title: String(modelData.title)
        caption: mg.statusText(modelData)
        spinning: mg.polling
        captionColor: mg.polling ? Util.alpha(Color.foreground, 0.55)
          : modelData.state === "update" ? Color.accent
          : modelData.state === "unknown" || modelData.state === "gone" ? Color.urgent
          : Util.alpha(Color.foreground, 0.55)

        actions: [
          Chip {
            visible: row.modelData.state === "update" && !mg.polling
            readonly property bool force: mg.forceId === row.modelData.id
            label: force ? "Replace my copy" : "Update"
            primary: !force
            warn: force
            busy: mg.busyId === row.modelData.id
            onPicked: mg.act(force ? ["update", row.modelData.id, "--force"] : ["update", row.modelData.id], row.modelData.id)
          },
          // Remove waits for the row to be hovered (it was a full chip on
          // every row, one slip from a click), and still asks to confirm.
          // It keeps its place in the row so Update never shifts.
          Chip {
            visible: row.modelData.removable === true
            opacity: row.hovered || row.armed || mg.busyId === row.modelData.id ? 1 : 0
            active: opacity > 0
            label: row.armed ? "Confirm remove" : "Remove"
            warn: row.armed
            busy: mg.busyId === row.modelData.id && row.modelData.state !== "update"
            onPicked: {
              if (row.armed) {
                mg.armedId = ""
                mg.act(["remove", row.modelData.id], row.modelData.id)
              } else {
                mg.armedId = row.modelData.id
                disarm.restart()
              }
            }
          }
        ]
      }
    }

    Note {
      visible: mg.sections.length <= 1 && !mg.loading
      text: "No sections installed. Import some from Sources."
    }

    Item { width: 1; height: Style.space(6) }
    Rule {}
    Item { width: 1; height: Style.space(4) }

    Caps { text: "INSTALL FROM A GITHUB LINK" }

    Note {
      text: "One section from a repository, or from a folder in it. It starts hidden; place it from Edit → + Add."
    }

    Entry {
      id: urlField
      placeholder: "github.com/owner/repo  or  …/tree/main/folder"
      onAccepted: installChip.picked()
    }

    Entry {
      id: pathField
      placeholder: "Folder in the repository (optional), e.g. sections/weather"
      onAccepted: installChip.picked()
    }

    Item {
      width: parent.width
      height: Style.space(26)

      Chip {
        id: installChip
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        label: "Install"
        busy: mg.installing
        onPicked: {
          var url = urlField.text.trim()
          if (url === "") { mg.say("Paste a GitHub link first", true); return }
          var args = ["bash", mg.sectionsHelper, "install", url, "--via", "github", "--hidden"]
          if (pathField.text.trim() !== "") args = args.concat(["--path", pathField.text.trim()])
          mg.installing = true
          mg.message = ""
          mg.run(installProc, args)
        }
      }
    }
  }

  // ======================================================================
  // Get & share
  // ======================================================================
  Column {
    width: parent.width
    spacing: Style.space(2)
    visible: mg.tab === "share"

    // ---- get: paste anything ----
    Caps { text: "GET A DECK" }

    Note {
      text: "Paste a deck code, or a link: a repository, a folder in one, a file, or a gist. You see everything before anything changes."
    }

    Entry {
      id: getField
      placeholder: "deck1:…  or  github.com/owner/repo"
      onAccepted: openChip.picked()
    }

    Entry {
      id: getPathField
      placeholder: "Folder in the repository (optional)"
      onAccepted: openChip.picked()
    }

    Item {
      width: parent.width
      height: Style.space(26)

      Chip {
        id: openChip
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        label: "Open"
        primary: true
        busy: mg.shareBusy === "open" && mg.openInput === getField.text.trim()
        active: mg.shareBusy === ""
        onPicked: mg.openShare(getField.text, getPathField.text, "")
      }
    }

    // ---- the preview ----
    Rectangle {
      visible: mg.opened !== null
      width: parent.width
      height: pv.implicitHeight + Style.space(16)
      radius: Style.cornerRadius
      color: Util.alpha(Color.foreground, 0.04)
      border.width: 1
      border.color: Util.alpha(Color.accent, 0.35)

      Column {
        id: pv
        x: Style.space(8)
        y: Style.space(8)
        width: parent.width - Style.space(16)
        spacing: Style.space(4)

        Line {
          title: mg.opened ? String(mg.opened.name) : ""
          caption: {
            var o = mg.opened
            if (!o) return ""
            if (o.kind === "code") return "a deck code"
            if (o.kind === "file") return "a file"
            var where = String(o.target) + (o.path ? "/" + o.path : "")
            return o.following ? where + "  ·  following" : where
          }
          actions: [
            Chip {
              label: "Close"
              onPicked: mg.closeShare()
            }
          ]
        }

        // Which deck, when the link offers several.
        Flow {
          visible: mg.opened !== null && mg.opened.decks.length > 1
          width: parent.width
          spacing: Style.space(6)

          Repeater {
            model: mg.opened ? mg.opened.decks : []

            delegate: Rectangle {
              id: deckChip
              required property var modelData
              required property int index
              readonly property bool current: mg.deckIndex === index
              width: deckRow.implicitWidth + Style.space(16)
              height: Style.space(22)
              radius: Style.cornerRadius
              color: current ? Util.alpha(Color.accent, 0.18)
                : deckMouse.containsMouse ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
              border.width: 1
              border.color: current ? Util.alpha(Color.accent, 0.7) : Util.alpha(Color.foreground, 0.3)

              Row {
                id: deckRow
                anchors.centerIn: parent
                spacing: Style.space(4)

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  text: String(deckChip.modelData.title)
                  color: deckChip.current ? Color.accent : Color.foreground
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }

                Pill {
                  visible: deckChip.modelData.changed === true
                  anchors.verticalCenter: parent.verticalCenter
                  label: "updated"
                }
              }

              MouseArea {
                id: deckMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mg.chooseDeck(deckChip.index)
              }
            }
          }
        }

        Note {
          visible: mg.deck !== null && String(mg.deck.description || "") !== ""
          text: mg.deck ? String(mg.deck.description || "") : ""
        }

        Note {
          visible: mg.deck !== null && mg.deck.changed === true
          text: "Changed since you applied it."
          color: Color.accent
        }

        // Their main page, small: a tile you would not get is faint.
        MiniGrid {
          visible: mg.deck !== null && mg.deck.hasLayout === true
          tiles: mg.deck && mg.deck.plan ? (mg.deck.plan.grid || []) : []
        }

        // Every section, ticked or not.
        Repeater {
          model: mg.deck ? mg.deck.sections : []

          delegate: Item {
            id: pick
            required property var modelData
            readonly property bool ticked: mg.takes[modelData.id] === true
            readonly property bool canTick: modelData.available || modelData.have
            width: pv.width
            height: Style.space(32)
            opacity: canTick ? 1 : 0.5

            Rectangle {
              id: box
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(14)
              height: width
              radius: 3
              color: pick.ticked ? Color.accent : "transparent"
              border.width: 1
              border.color: pick.ticked ? Color.accent : Util.alpha(Color.foreground, 0.4)

              Text {
                anchors.centerIn: parent
                visible: pick.ticked
                text: "✓"
                color: Color.background
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            Line {
              anchors.left: box.right
              anchors.leftMargin: Style.space(8)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              height: parent.height
              title: (pick.modelData.icon ? pick.modelData.icon + "  " : "") + String(pick.modelData.title)
              caption: {
                var e = pick.modelData
                var parts = []
                if (e.have) parts.push("you have it")
                else if (!e.available) parts.push("can't be installed: it names no repository")
                else parts.push("new · " + e.from)
                if (mg.deck.hasLayout) parts.push(e.placed ? "on their page" : "extra, starts hidden")
                return parts.join("  ·  ")
              }
              captionColor: !pick.modelData.have && pick.modelData.available && pick.ticked
                ? Color.accent : Util.alpha(Color.foreground, 0.5)
              badge: [
                Pill {
                  visible: pick.modelData.fresh === true
                  label: "new"
                }
              ]
            }

            MouseArea {
              anchors.fill: parent
              enabled: pick.canTick
              cursorShape: Qt.PointingHandCursor
              onClicked: mg.setTake(pick.modelData.id, !pick.ticked)
            }
          }
        }

        // Their layout, or only the sections.
        Column {
          visible: mg.deck !== null && mg.deck.hasLayout === true
          width: parent.width
          spacing: Style.space(2)

          Repeater {
            model: [
              { on: true, label: "Use their layout", sub: "Arrange your main page like theirs; Undo puts yours back" },
              { on: false, label: "Only add the sections", sub: "Your main page stays; new sections start hidden" }
            ]

            delegate: Item {
              id: opt
              required property var modelData
              readonly property bool current: mg.useLayout === modelData.on
              width: pv.width
              height: Style.space(30)

              Rectangle {
                id: dot
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(14)
                height: width
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: opt.current ? Color.accent : Util.alpha(Color.foreground, 0.4)

                Rectangle {
                  anchors.centerIn: parent
                  visible: opt.current
                  width: parent.width / 2
                  height: width
                  radius: width / 2
                  color: Color.accent
                }
              }

              Line {
                anchors.left: dot.right
                anchors.leftMargin: Style.space(8)
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                title: opt.modelData.label
                caption: opt.modelData.sub
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: mg.useLayout = opt.modelData.on
              }
            }
          }
        }

        // What applying changes on your page (with everything placed ticked).
        Change {
          visible: mg.willArrange && items.length > 0
          head: "Shows"
          items: mg.deck && mg.deck.plan ? (mg.deck.plan.shows || []) : []
        }
        Change {
          visible: mg.willArrange && items.length > 0
          head: "Moves or resizes"
          items: mg.deck && mg.deck.plan ? (mg.deck.plan.moves || []) : []
        }
        Change {
          visible: mg.willArrange && items.length > 0
          head: "Hides"
          items: mg.deck && mg.deck.plan ? (mg.deck.plan.hides || []) : []
        }
        Note {
          visible: mg.willArrange && mg.deck.plan && Number(mg.deck.plan.replaces || 0) > 0
          text: mg.deck && mg.deck.plan
            ? "This replaces your " + mg.deck.plan.replaces + (mg.deck.plan.replaces === 1 ? " change" : " changes")
              + " to " + mg.deck.plan.basedOn + ". Undo puts them back." : ""
          color: Color.urgent
        }

        Item {
          width: parent.width
          height: Style.space(30)

          Chip {
            id: getChip
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            label: mg.getLabel
            primary: true
            busy: mg.shareBusy === "get"
            active: mg.shareBusy === "" && (mg.toInstall > 0 || mg.willArrange)
            onPicked: mg.getShare()
          }

          Text {
            anchors.left: getChip.right
            anchors.leftMargin: Style.space(8)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            visible: mg.opened !== null && mg.opened.kind === "link" && !mg.opened.following
            text: "You'll follow this link: Reload shows what changes."
            color: Util.alpha(Color.foreground, 0.45)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }
    }

    Item { width: 1; height: Style.space(6) }
    Rule {}
    Item { width: 1; height: Style.space(4) }

    // ---- share: your deck ----
    Caps { text: "YOUR DECK" }

    Line {
      readonly property var ap: mg.layoutState.applied || null
      title: ap ? "Based on " + ap.title : "Your own arrangement"
      caption: {
        var n = Number(mg.layoutState.shown || 0)
        var parts = [n + (n === 1 ? " tile" : " tiles") + " on the main page"]
        if (ap) {
          var c = Number(mg.layoutState.changes || 0)
          parts.push(c === 0 ? "as applied" : c + (c === 1 ? " change" : " changes") + " since")
        }
        return parts.join("  ·  ")
      }

      actions: [
        Chip {
          visible: mg.layoutState.canUndo === true
          label: "Undo"
          busy: mg.shareBusy === "undo"
          active: mg.shareBusy === ""
          onPicked: {
            mg.shareBusy = "undo"
            mg.run(layoutProc, ["bash", mg.layoutHelper, "undo"])
          }
        },
        Chip {
          label: "Edit"
          onPicked: mg.editRequested()
        }
      ]
    }

    Item {
      width: parent.width
      height: Style.space(28)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(6)

        Chip {
          label: "Copy code"
          primary: true
          busy: mg.shareBusy === "code"
          active: mg.shareBusy === ""
          onPicked: {
            mg.shareBusy = "code"
            mg.run(linkProc, ["bash", mg.sectionsHelper, "code", "Shared deck"])
          }
        }

        Chip {
          label: "Save as file"
          busy: mg.shareBusy === "export"
          active: mg.shareBusy === ""
          onPicked: {
            mg.shareBusy = "export"
            mg.run(layoutProc, ["bash", mg.layoutHelper, "export", "--title", "Shared deck"])
          }
        }
      }
    }

    Text {
      visible: mg.code !== ""
      width: parent.width
      elide: Text.ElideMiddle
      text: mg.code
      color: Util.alpha(Color.foreground, 0.4)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Item { width: 1; height: Style.space(6) }
    Rule {}
    Item { width: 1; height: Style.space(4) }

    // ---- links you follow ----
    Caps { text: "FOLLOWING" }

    Note {
      text: "Links you got something from. Reload checks them for new sections and changed decks."
    }

    Repeater {
      model: mg.sources

      delegate: Line {
        id: link
        required property var modelData
        readonly property bool armed: mg.linkArmedId === modelData.id
        title: String(modelData.name)
        spinning: mg.shareBusy === modelData.id
        caption: {
          var m = modelData
          var parts = []
          var d = (m.decks || []).length
          if (d > 0) parts.push(d + (d === 1 ? " deck" : " decks"))
          parts.push(Number(m.imported || 0) + " of " + Number(m.count || 0) + " sections installed")
          var changed = (m.decks || []).filter(function(x) { return x.changed }).map(function(x) { return x.title })
          if (changed.length) parts.push(changed.join(", ") + " changed")
          if ((m.dropped || []).length > 0) parts.push(m.dropped.length + " no longer listed")
          if (m.error) parts.push(m.error)
          return parts.join("  ·  ")
        }
        captionColor: modelData.error ? Color.urgent
          : Number(modelData.changed || 0) > 0 ? Color.accent : Util.alpha(Color.foreground, 0.55)

        badge: [
          Pill {
            visible: Number(link.modelData.new || 0) > 0
            label: link.modelData.new + " new"
          }
        ]

        actions: [
          Chip {
            label: Number(link.modelData.new || 0) + Number(link.modelData.changed || 0) > 0 ? "Review" : "Open"
            primary: Number(link.modelData.new || 0) + Number(link.modelData.changed || 0) > 0
            busy: mg.shareBusy === "open" && mg.openInput === link.modelData.id
            active: mg.shareBusy === ""
            onPicked: mg.openShare(link.modelData.id, "", "")
          },
          Chip {
            visible: link.modelData.builtin !== true
            label: "Refresh"
            active: mg.shareBusy === ""
            onPicked: {
              mg.shareBusy = link.modelData.id
              mg.run(linkProc, ["bash", mg.sectionsHelper, "refresh", link.modelData.id])
            }
          },
          Chip {
            visible: link.modelData.builtin !== true
            label: link.armed ? "Confirm" : "Unfollow"
            warn: link.armed
            active: mg.shareBusy === ""
            onPicked: {
              if (link.armed) {
                mg.linkArmedId = ""
                mg.shareBusy = link.modelData.id
                mg.run(linkProc, ["bash", mg.sectionsHelper, "unfollow", link.modelData.id])
              } else {
                mg.linkArmedId = link.modelData.id
                disarm.restart()
              }
            }
          }
        ]
      }
    }
  }

  // A deck's main page, small. Tiles are a third of their real height so the
  // whole page fits; one you would not get is faint, one that is new is accent.
  component MiniGrid: Item {
    id: mini
    property var tiles: []
    readonly property real gap: Style.space(3)
    readonly property real unit: (width - 3 * gap) / 4
    readonly property real rowH: Style.space(22)
    readonly property int rowCount: {
      var n = 0
      for (var i = 0; i < tiles.length; i++) n = Math.max(n, tiles[i].row + tiles[i].rows)
      return n
    }
    width: parent ? parent.width : 0
    height: rowCount * rowH + Math.max(0, rowCount - 1) * gap

    Repeater {
      model: mini.tiles

      delegate: Rectangle {
        id: tile
        required property var modelData
        readonly property bool ticked: mg.takes[modelData.id] === true
        x: modelData.col * (mini.unit + mini.gap)
        y: modelData.row * (mini.rowH + mini.gap)
        width: modelData.span * mini.unit + (modelData.span - 1) * mini.gap
        height: modelData.rows * mini.rowH + (modelData.rows - 1) * mini.gap
        radius: Style.cornerRadius
        opacity: ticked ? 1 : 0.3
        color: Util.alpha(modelData.have ? Color.foreground : Color.accent, 0.08)
        border.width: 1
        border.color: modelData.have ? Util.alpha(Color.foreground, 0.35) : Util.alpha(Color.accent, 0.7)

        Text {
          anchors.fill: parent
          anchors.margins: Style.space(4)
          verticalAlignment: Text.AlignVCenter
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          text: String(tile.modelData.title)
          color: tile.modelData.have ? Color.foreground : Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
