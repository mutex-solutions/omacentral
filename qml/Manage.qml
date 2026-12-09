import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// The Sections page, in three tabs:
//   Installed  every section on its own: version, where it came from, whether
//              it is the latest; Update and Remove; install from a GitHub link
//   Sources    lists of sections to import from: what each lists, how much of
//              it is imported, what is new; Import one, Import all
//   Layouts    the current arrangement and the presets sources publish; Apply
//              arranges the main page and never downloads (missing sections are
//              installed first, or skipped)
// It owns no logic: scripts/deck-sections and scripts/deck-layout do, and print
// one JSON object per call. `status` (local, quick) feeds every tab; `poll`
// (Reload) fetches first. Both also write ~/.cache/deck/status.json.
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

  // Installed tab
  property string armedId: ""
  property string busyId: ""
  property bool installing: false

  // Sources tab
  property var expanded: ({})
  // Entries that were new when a source was opened stay marked while it is
  // open, though opening it told the script they are seen.
  property var shownNew: ({})
  property string sourceBusy: ""      // "<source>" or "<source>/<entry>"
  property string sourceArmedId: ""
  property bool sourceAdding: false

  // Layouts tab
  property string planRef: ""
  property var plan: null
  property int planStep: 0            // 1: missing sections, 2: preview
  property var skipped: ({})
  property string planBusy: ""        // "plan", "apply", "all", or a section id
  property string layoutBusy: ""      // "export", "undo"

  readonly property string sectionsHelper: pluginDir + "/scripts/deck-sections"
  readonly property string layoutHelper: pluginDir + "/scripts/deck-layout"
  readonly property string statusPath: Quickshell.env("HOME") + "/.cache/deck/status.json"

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

  function sourceRun(args, busy) {
    if (sourceProc.running) return
    sourceBusy = busy
    message = ""
    run(sourceProc, ["bash", sectionsHelper].concat(args))
  }

  function toggleSource(s) {
    var e = ({})
    for (var k in expanded) e[k] = expanded[k]
    e[s.id] = !e[s.id]
    expanded = e
    if (e[s.id] && Number(s.new || 0) > 0) {
      var n = ({})
      for (var j in shownNew) n[j] = shownNew[j]
      var list = s.entries || []
      for (var i = 0; i < list.length; i++) if (list[i].new) n[list[i].key] = true
      shownNew = n
      run(seenProc, ["bash", sectionsHelper, "source-seen", s.id])
    }
  }

  function openPlan(ref) {
    if (planBusy !== "") return
    planRef = String(ref)
    plan = null
    planStep = 0
    skipped = ({})
    planBusy = "plan"
    message = ""
    run(planProc, ["bash", layoutHelper, "plan", planRef])
  }

  function closePlan() {
    planRef = ""
    plan = null
    planStep = 0
    skipped = ({})
  }

  function skip(id, on) {
    var s = ({})
    for (var k in skipped) s[k] = skipped[k]
    s[id] = on
    skipped = s
  }

  // Missing sections still to decide on: not installed and not skipped.
  readonly property int undecided: {
    if (!plan || !plan.missing) return 0
    var n = 0
    for (var i = 0; i < plan.missing.length; i++)
      if (!skipped[plan.missing[i].id]) n++
    return n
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
            mg.say(res.error || "that did not work", true)
          } else {
            if (res.updated) { mg.needsRestart = true; mg.say("Updated " + id) }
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
    id: sourceProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var busy = mg.sourceBusy
        mg.sourceBusy = ""
        var res = null
        try { res = JSON.parse(String(text || "{}")) } catch (e) {}
        if (!res) { mg.say("that did not work", true); mg.refresh(); return }
        if (res.added !== undefined) {
          mg.sourceAdding = false
          if (res.ok) {
            sourceField.text = ""
            sourcePathField.text = ""
            var e = ({})
            for (var k in mg.expanded) e[k] = mg.expanded[k]
            e[res.added] = true
            mg.expanded = e
            mg.say("Added " + res.name + ": " + res.count + " sections, " + res.presets
              + " presets. Nothing is imported until you pick it.")
          }
        } else if (res.installed !== undefined) {
          var n = res.installed.length
          if (n > 0) {
            mg.registryChanged()
            mg.say("Imported " + res.installed.map(function(x) { return x.title }).join(", ")
              + ". Hidden until you place " + (n === 1 ? "it" : "them") + " from Edit → + Add.")
          }
        } else if (res.removed !== undefined && res.ok) {
          mg.say("Removed the source. Sections imported from it stay installed.")
        } else if (res.refreshed !== undefined && res.ok) {
          mg.say("Refreshed")
        }
        if (res.ok === false) {
          mg.sourceAdding = false
          mg.say(res.error || "that did not work", true)
        }
        mg.refresh()
      }
    }
  }

  Process {
    id: seenProc
    command: []
    onExited: mg.refresh()
  }

  Process {
    id: planProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var step = mg.planBusy
        mg.planBusy = ""
        var res = null
        try { res = JSON.parse(String(text || "{}")) } catch (e) {}
        if (!res || res.ok === false) {
          mg.say(res && res.error ? res.error : "that did not work", true)
          if (step === "plan") mg.closePlan()
          return
        }
        if (step === "plan") {
          mg.plan = res
          mg.planStep = res.missing && res.missing.length > 0 ? 1 : 2
        } else if (step === "apply") {
          var skippedList = res.skipped || []
          mg.say("Applied " + res.title + (skippedList.length ? "; skipped " + skippedList.join(", ") : ""))
          mg.closePlan()
          mg.refresh()
        } else {
          // Installs: plan again, so what is still missing is what is left.
          if (res.installed && res.installed.length) mg.registryChanged()
          mg.refresh()
          mg.planBusy = "plan"
          mg.run(planProc, ["bash", mg.layoutHelper, "plan", mg.planRef])
        }
      }
    }
  }

  Process {
    id: layoutProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var what = mg.layoutBusy
        mg.layoutBusy = ""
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
    onTriggered: { mg.armedId = ""; mg.sourceArmedId = "" }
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
    width: parent ? parent.width : 0
    height: Style.space(40)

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

  // ---- header: ← Deck › Sections ------------------------------- Reload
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
      text: "Deck"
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
      anchors.left: crumb.right
      anchors.leftMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      text: "Sections"
      color: Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.title
      font.bold: true
    }

    Text {
      anchors.right: reloadChip.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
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
          { id: "sources", label: "Sources", count: Number(mg.badges.sources || 0) },
          { id: "layouts", label: "Layouts", count: Number(mg.badges.layouts || 0) }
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
    visible: mg.needsRestart
    width: parent.width
    height: Style.space(26)

    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: "Updated. Restart the shell to use it."
      color: Color.accent
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Chip {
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
            label: "Update"
            primary: true
            busy: mg.busyId === row.modelData.id
            onPicked: mg.act(["update", row.modelData.id], row.modelData.id)
          },
          Chip {
            visible: row.modelData.removable === true
            label: row.armed ? "Confirm" : "Remove"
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
  // Sources
  // ======================================================================
  Column {
    width: parent.width
    spacing: Style.space(2)
    visible: mg.tab === "sources"

    Note {
      text: "Lists of sections to import from. Open one to pick what to import; nothing is imported until you do."
    }

    Item { width: 1; height: Style.space(4) }

    Repeater {
      model: mg.sources

      delegate: Column {
        id: src
        required property var modelData
        readonly property bool open: mg.expanded[modelData.id] === true
        readonly property bool armed: mg.sourceArmedId === modelData.id
        readonly property int notImported: Number(modelData.count || 0) - Number(modelData.imported || 0)
        width: mg.width
        spacing: Style.space(2)

        Item {
          width: parent.width
          height: Style.space(42)

          Rectangle {
            anchors.fill: parent
            anchors.margins: -Style.space(2)
            radius: Style.cornerRadius
            color: headMouse.containsMouse ? Util.alpha(Color.foreground, 0.04) : "transparent"
          }

          MouseArea {
            id: headMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mg.toggleSource(src.modelData)
          }

          Text {
            id: chevron
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(14)
            text: src.open ? "▾" : "▸"
            color: Util.alpha(Color.foreground, 0.55)
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Line {
            anchors.left: chevron.right
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            title: String(src.modelData.name)
            spinning: mg.sourceBusy === src.modelData.id
            caption: {
              var m = src.modelData
              var parts = [Number(m.imported || 0) + " of " + Number(m.count || 0) + " imported"]
              if (Number(m.presets || 0) > 0) parts.push(m.presets + (m.presets === 1 ? " preset" : " presets"))
              if (Number(m.updates || 0) > 0) parts.push(m.updates + " with updates")
              if ((m.dropped || []).length > 0) parts.push(m.dropped.length + " no longer listed")
              if (m.error) parts.push(m.error)
              return parts.join("  ·  ")
            }
            captionColor: src.modelData.error ? Color.urgent : Util.alpha(Color.foreground, 0.55)

            badge: [
              Pill {
                visible: Number(src.modelData.new || 0) > 0
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                label: src.modelData.new + " new"
              }
            ]

            actions: [
              Chip {
                visible: src.notImported > 0
                label: "Import all " + src.notImported
                primary: true
                busy: mg.sourceBusy === src.modelData.id + "/*"
                active: mg.sourceBusy === ""
                onPicked: mg.sourceRun(["source-import", src.modelData.id, "--all"], src.modelData.id + "/*")
              },
              Chip {
                visible: src.modelData.builtin !== true
                label: "Refresh"
                busy: mg.sourceBusy === src.modelData.id
                active: mg.sourceBusy === ""
                onPicked: mg.sourceRun(["source-refresh", src.modelData.id], src.modelData.id)
              },
              Chip {
                visible: src.modelData.builtin !== true
                label: src.armed ? "Confirm" : "Remove"
                warn: src.armed
                active: mg.sourceBusy === ""
                onPicked: {
                  if (src.armed) {
                    mg.sourceArmedId = ""
                    mg.sourceRun(["source-remove", src.modelData.id], src.modelData.id)
                  } else {
                    mg.sourceArmedId = src.modelData.id
                    disarm.restart()
                  }
                }
              }
            ]
          }
        }

        // What the source lists.
        Column {
          visible: src.open
          x: Style.space(14)
          width: parent.width - Style.space(14)
          spacing: 0

          Note {
            visible: (src.modelData.target || "") !== ""
            text: String(src.modelData.target) + (src.modelData.path ? "/" + src.modelData.path : "")
              + (src.modelData.fetched ? "  ·  read " + mg.ago(src.modelData.fetched) : "")
            color: Util.alpha(Color.foreground, 0.35)
          }

          Repeater {
            model: src.modelData.entries || []

            delegate: Line {
              id: ent
              required property var modelData
              readonly property bool isNew: modelData.new === true || mg.shownNew[modelData.key] === true
              readonly property bool imported: modelData.installedId !== null && modelData.installedId !== undefined
              height: Style.space(36)
              title: (modelData.icon ? modelData.icon + "  " : "") + String(modelData.title)
              caption: imported
                ? (modelData.update ? "Imported · update available in Installed" : "Imported")
                : String(modelData.description || "Not imported")
              captionColor: imported && modelData.update ? Color.accent : Util.alpha(Color.foreground, 0.5)

              badge: [
                Pill {
                  visible: ent.isNew && !ent.imported
                  label: "new"
                }
              ]

              actions: [
                Text {
                  visible: ent.imported
                  anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                  text: "✓"
                  color: Util.alpha(Color.foreground, 0.5)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                },
                Chip {
                  visible: !ent.imported
                  label: "Import"
                  busy: mg.sourceBusy === src.modelData.id + "/" + ent.modelData.id
                    || mg.sourceBusy === src.modelData.id + "/*"
                  active: mg.sourceBusy === ""
                  onPicked: mg.sourceRun(["source-import", src.modelData.id, ent.modelData.id],
                    src.modelData.id + "/" + ent.modelData.id)
                }
              ]
            }
          }

          Note {
            visible: (src.modelData.entries || []).length === 0
            text: "It lists no sections."
          }

          // Imported from here once, no longer in its list: still installed,
          // still updated from its own repository.
          Note {
            visible: (src.modelData.dropped || []).length > 0
            text: "No longer listed, still installed: "
              + (src.modelData.dropped || []).map(function(d) { return d.title }).join(", ")
          }

          Item { width: 1; height: Style.space(6) }
        }
      }
    }

    Item { width: 1; height: Style.space(6) }
    Rule {}
    Item { width: 1; height: Style.space(4) }

    Caps { text: "ADD A SOURCE" }

    Note {
      text: "A repository with a catalog.json: owner/repo, a …/tree/main/folder link, or the https address of the file."
    }

    Entry {
      id: sourceField
      placeholder: "owner/repo"
      onAccepted: addSource.picked()
    }

    Entry {
      id: sourcePathField
      placeholder: "Folder with catalog.json (optional), e.g. catalogs"
      onAccepted: addSource.picked()
    }

    Item {
      width: parent.width
      height: Style.space(26)

      Chip {
        id: addSource
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        label: "Add source"
        busy: mg.sourceAdding
        active: mg.sourceBusy === ""
        onPicked: {
          if (sourceField.text.trim() === "") { mg.say("Enter a repository or an address first", true); return }
          var args = ["source-add", sourceField.text.trim()]
          if (sourcePathField.text.trim() !== "") args = args.concat(["--path", sourcePathField.text.trim()])
          mg.sourceAdding = true
          mg.sourceRun(args, "add")
        }
      }
    }
  }

  // ======================================================================
  // Layouts
  // ======================================================================
  Column {
    width: parent.width
    spacing: Style.space(2)
    visible: mg.tab === "layouts"

    Caps { text: "YOUR LAYOUT" }

    Line {
      readonly property var ap: mg.layoutState.applied || null
      title: ap ? "Based on " + ap.title : "Your own arrangement"
      caption: {
        var n = Number(mg.layoutState.shown || 0)
        var parts = [n + (n === 1 ? " tile" : " tiles") + " on the main page"]
        if (ap) {
          var c = Number(mg.layoutState.changes || 0)
          parts.push(c === 0 ? "unchanged since applied" : c + (c === 1 ? " change" : " changes") + " here since applied")
        }
        return parts.join("  ·  ")
      }

      actions: [
        Chip {
          visible: mg.layoutState.canUndo === true
          label: "Undo apply"
          busy: mg.layoutBusy === "undo"
          onPicked: {
            mg.layoutBusy = "undo"
            mg.run(layoutProc, ["bash", mg.layoutHelper, "undo"])
          }
        },
        Chip {
          label: "Export"
          busy: mg.layoutBusy === "export"
          onPicked: {
            mg.layoutBusy = "export"
            mg.run(layoutProc, ["bash", mg.layoutHelper, "export"])
          }
        },
        Chip {
          label: "Edit"
          primary: true
          onPicked: mg.editRequested()
        }
      ]
    }

    Item { width: 1; height: Style.space(6) }
    Rule {}
    Item { width: 1; height: Style.space(4) }

    Caps { text: "PRESETS" }

    Note {
      text: "Arrangements from your sources. Apply only arranges the main page; you see what changes first."
    }

    Repeater {
      model: mg.presets

      delegate: Column {
        id: pre
        required property var modelData
        readonly property bool open: mg.planRef === modelData.ref
        width: mg.width
        spacing: Style.space(2)

        Line {
          title: String(pre.modelData.title)
          spinning: pre.open && mg.planBusy === "plan"
          caption: {
            var m = pre.modelData
            var parts = [m.sourceName, m.count + " sections"]
            if (m.updated) parts.push("changed since you applied it")
            else if (m.applied) parts.push("applied")
            if (m.missing > 0) parts.push(m.missing + " not installed")
            return parts.join("  ·  ")
          }
          captionColor: pre.modelData.updated ? Color.accent : Util.alpha(Color.foreground, 0.55)

          badge: [
            Pill {
              visible: pre.modelData.updated === true
              label: "updated"
            }
          ]

          actions: [
            Chip {
              visible: !pre.open
              label: pre.modelData.updated ? "Review" : pre.modelData.applied ? "Apply again" : "Apply…"
              primary: !pre.modelData.applied || pre.modelData.updated
              active: mg.planBusy === ""
              onPicked: mg.openPlan(pre.modelData.ref)
            },
            Chip {
              visible: pre.open
              label: "Cancel"
              onPicked: mg.closePlan()
            }
          ]
        }

        Note {
          visible: !pre.open && (pre.modelData.description || "") !== ""
          text: String(pre.modelData.description || "")
          color: Util.alpha(Color.foreground, 0.35)
        }

        PlanPanel {
          visible: pre.open && mg.plan !== null
        }

        Item { width: 1; height: Style.space(4) }
      }
    }

    Item { width: 1; height: Style.space(6) }
    Rule {}
    Item { width: 1; height: Style.space(4) }

    Caps { text: "APPLY A FILE" }

    Note {
      text: "A layout someone shared, or one you exported."
    }

    Entry {
      id: fileField
      text: Quickshell.env("HOME") + "/.config/deck/deck-layout.json"
      placeholder: "Path to a layout file"
      onAccepted: fileChip.picked()
    }

    Item {
      width: parent.width
      height: Style.space(26)

      Chip {
        id: fileChip
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        label: mg.planRef === fileField.text.trim() && mg.planRef !== "" ? "Cancel" : "Preview…"
        busy: mg.planRef === fileField.text.trim() && mg.planBusy === "plan"
        onPicked: {
          if (mg.planRef === fileField.text.trim() && mg.planRef !== "") { mg.closePlan(); return }
          if (fileField.text.trim() === "") { mg.say("Enter the path of a layout file", true); return }
          mg.openPlan(fileField.text.trim())
        }
      }
    }

    PlanPanel {
      visible: mg.plan !== null && mg.planRef === fileField.text.trim()
    }
  }

  // The two steps of applying a preset, under the preset.
  //   1. Missing: each section it names that is not installed, with Install
  //      and Skip; Continue once each is installed or skipped.
  //   2. Preview: what shows, hides, moves and is skipped; Apply.
  component PlanPanel: Rectangle {
    id: pp
    width: parent ? parent.width : 0
    height: ppCol.implicitHeight + Style.space(16)
    radius: Style.cornerRadius
    color: Util.alpha(Color.foreground, 0.04)
    border.width: 1
    border.color: Util.alpha(Color.foreground, 0.12)

    readonly property var p: mg.plan || ({})
    readonly property var missing: p.missing || []
    readonly property var skippedTitles: {
      var out = []
      for (var i = 0; i < missing.length; i++) if (mg.skipped[missing[i].id]) out.push(missing[i].title)
      return out
    }

    Column {
      id: ppCol
      x: Style.space(8)
      y: Style.space(8)
      width: parent.width - Style.space(16)
      spacing: Style.space(4)

      // ---- step 1: missing sections
      Column {
        width: parent.width
        spacing: Style.space(2)
        visible: mg.planStep === 1

        Caps { text: "STEP 1 OF 2 · MISSING SECTIONS" }

        Note {
          text: pp.missing.length === 1
            ? "This preset uses a section you don't have. Install it, or skip it."
            : "This preset uses " + pp.missing.length + " sections you don't have. Install them, or skip any."
          color: Util.alpha(Color.foreground, 0.7)
        }

        Repeater {
          model: pp.missing

          delegate: Line {
            id: miss
            required property var modelData
            readonly property bool isSkipped: mg.skipped[modelData.id] === true
            height: Style.space(36)
            title: String(modelData.title)
            caption: !modelData.installable ? "Not available: the preset names no repository"
              : isSkipped ? "Skipped: its place stays empty"
              : "From " + (modelData.from || "its repository")
            captionColor: isSkipped ? Util.alpha(Color.foreground, 0.4)
              : modelData.installable ? Util.alpha(Color.foreground, 0.55) : Color.urgent

            actions: [
              Chip {
                visible: miss.modelData.installable && !miss.isSkipped
                label: "Install"
                primary: true
                busy: mg.planBusy === miss.modelData.id || mg.planBusy === "all"
                active: mg.planBusy === ""
                onPicked: {
                  mg.planBusy = miss.modelData.id
                  mg.run(planProc, ["bash", mg.layoutHelper, "install-missing", mg.planRef, miss.modelData.id])
                }
              },
              Chip {
                label: miss.isSkipped ? "Undo skip" : "Skip"
                active: mg.planBusy === ""
                onPicked: mg.skip(miss.modelData.id, !miss.isSkipped)
              }
            ]
          }
        }

        Item {
          width: parent.width
          height: Style.space(28)

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Chip {
              readonly property int installable: {
                var n = 0
                for (var i = 0; i < pp.missing.length; i++)
                  if (pp.missing[i].installable && !mg.skipped[pp.missing[i].id]) n++
                return n
              }
              visible: installable > 1
              label: "Install all " + installable
              primary: true
              busy: mg.planBusy === "all"
              active: mg.planBusy === ""
              onPicked: {
                mg.planBusy = "all"
                var ids = []
                for (var i = 0; i < pp.missing.length; i++)
                  if (pp.missing[i].installable && !mg.skipped[pp.missing[i].id]) ids.push(pp.missing[i].id)
                mg.run(planProc, ["bash", mg.layoutHelper, "install-missing", mg.planRef].concat(ids))
              }
            }

            Chip {
              label: "Continue"
              active: mg.undecided === 0 && mg.planBusy === ""
              onPicked: mg.planStep = 2
            }
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: mg.undecided > 0
            text: mg.undecided + " to decide"
            color: Util.alpha(Color.foreground, 0.45)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }

      // ---- step 2: preview
      Column {
        width: parent.width
        spacing: Style.space(3)
        visible: mg.planStep === 2

        Caps {
          text: pp.missing.length > 0 ? "STEP 2 OF 2 · WHAT CHANGES" : "WHAT CHANGES"
        }

        Change { head: "Shows"; items: pp.p.shows || [] }
        Change { head: "Moves or resizes"; items: pp.p.moves || [] }
        Change { head: "Hides"; items: pp.p.hides || [] }
        Change { head: "Skips"; items: pp.skippedTitles }

        Note {
          visible: (pp.p.shows || []).length + (pp.p.moves || []).length + (pp.p.hides || []).length === 0
          text: "The main page already looks like this."
        }

        Note {
          visible: Number(pp.p.unchanged || 0) > 0
          text: pp.p.unchanged + " tiles stay as they are. Hidden sections stay installed."
        }

        Note {
          visible: Number(pp.p.replaces || 0) > 0
          text: "This replaces your " + pp.p.replaces + (pp.p.replaces === 1 ? " change" : " changes")
            + " to " + pp.p.basedOn + ". Undo apply puts them back."
          color: Color.urgent
        }

        Item {
          width: parent.width
          height: Style.space(28)

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Chip {
              label: "Apply"
              primary: true
              busy: mg.planBusy === "apply"
              onPicked: {
                mg.planBusy = "apply"
                mg.run(planProc, ["bash", mg.layoutHelper, "apply", mg.planRef])
              }
            }

            Chip {
              visible: pp.missing.length > 0
              label: "Back"
              active: mg.planBusy === ""
              onPicked: mg.planStep = 1
            }
          }
        }
      }
    }
  }
}
