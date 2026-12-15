import QtQuick
import Quickshell
import qs.Commons

// Audio page, rendered by OmaCentral and by this plugin's own popup.
//
// Structure borrowed from the strongest audio panels on the Omarchy
// marketplace: a hero that names the device and its role, caps section labels
// with a trailing value, sliders whose value sits on the right, and compact
// rows whose trailing mark says which device is current.
Item {
  id: page

  Translations { id: strings; directory: Qt.resolvedUrl("../i18n") }

  property var state: null
  property var host: null

  implicitHeight: view === "main" ? mainView.implicitHeight
    : view === "eq" ? eqView.implicitHeight : sourcesView.implicitHeight
  readonly property real level: state ? Math.max(0, Math.min(1, state.volume / 100)) : 0
  // Which view of the page is showing. The equalizer is large enough to be a
  // page of its own: reached from a row on the main view, with a way back.
  property string view: "main"
  readonly property bool keyboardEditing: newProfileField.focused || eqSearchField.focused
    || addTargetField.focused || addNameField.focused || importPathField.focused

  // The host draws the back button and the crumbs from these.
  readonly property var trail: view === "eq" ? ["Equalizer"]
    : view === "sources" ? ["Equalizer", "Sources"] : []
  readonly property bool canGoBack: view !== "main"
  function goBack() { view = view === "sources" ? "eq" : "main" }
  function goTo(i) { view = i < 0 ? "main" : i === 0 ? "eq" : "sources" }
  property bool outPickOpen: false
  property bool inPickOpen: false
  property bool appsOpen: true
  property bool advOpen: false

  readonly property var sinkRows: page.state ? page.state.sinkChoices : []
  readonly property var profileRows: {
    var out = []
    var list = page.state ? page.state.eqProfiles : []
    for (var i = 0; i < list.length; i++)
      out.push({ text: String(list[i].name), current: page.state.eqProfile === String(list[i].name) })
    return out
  }
  readonly property var sourceRows: page.state ? page.state.sourceChoices : []

  property bool ratePickOpen: false
  property bool codecPickOpen: false
  property bool prefPickOpen: false
  property bool qualPickOpen: false
  property bool bitPickOpen: false
  property bool removeArmed: false
  property bool newProfileOpen: false
  property bool deleteArmed: false

  Timer {
    id: deleteDisarm
    interval: 3500
    onTriggered: page.deleteArmed = false
  }

  // The new profile starts from what is on screen, so "New" doubles as
  // "save as". With nothing loaded it is a single flat band.
  function createProfile(raw) {
    var name = String(raw || "").trim()
    if (!state || name === "") return
    for (var i = 0; i < state.eqProfiles.length; i++)
      if (String(state.eqProfiles[i].name).toLowerCase() === name.toLowerCase()) {
        state.eqError = "A profile called " + name + " exists"
        return
      }
    state.eqSaveProfile(name, eqPreampLocal, bandsArray())
    newProfileOpen = false
    pendingSelect = name
  }

  property string pendingSelect: ""

  Timer {
    id: removeDisarm
    interval: 3500
    onTriggered: page.removeArmed = false
  }

  readonly property var rateRows: {
    var out = [{ text: strings.t("audio.autoFollowsWhatIsPlaying"), rate: 0, registered: true,
                 current: !!page.state && page.state.forcedRate === 0 }]
    if (!page.state) return out
    var list = page.state.rateChoices
    for (var i = 0; i < list.length; i++) {
      var reg = page.state.liveAllowed.indexOf(list[i]) !== -1
      out.push({ text: page.state.fmtHz(list[i]) + (reg ? "" : "  · not registered"),
                 rate: list[i], registered: reg, current: page.state.forcedRate === list[i] })
    }
    return out
  }
  readonly property var codecRows: {
    var out = []
    var list = page.state ? (page.state.bt.known || []) : []
    for (var i = 0; i < list.length; i++)
      out.push({ text: String(list[i]).toUpperCase(), value: list[i],
                 current: page.state.bt.current === list[i] })
    return out
  }
  readonly property var prefRows: {
    var out = [{ text: strings.t("audio.noPreference"), value: "", current: !!page.state && (page.state.bt.preferred || []).length === 0 }]
    var list = page.state ? (page.state.bt.known || []) : []
    for (var i = 0; i < list.length; i++)
      out.push({ text: String(list[i]).toUpperCase(), value: list[i],
                 current: (page.state.bt.preferred || [])[0] === list[i] })
    return out
  }
  readonly property var qualRows: {
    var q = page.state ? page.state.bt.ldacQuality : null
    return [["auto", "Auto"], ["hq", "High quality"], ["sq", "Standard"], ["mq", "Connection first"]]
      .map(function(r) { return { text: r[1], value: r[0], current: q === r[0] } })
  }
  readonly property var bitRows: {
    var b = page.state ? page.state.bt.aacBitrateMode : null
    var out = []
    for (var i = 0; i <= 5; i++)
      out.push({ text: strings.t("audio.mode") + i + (i === 0 ? " (lowest)" : i === 5 ? " (highest)" : ""), value: i, current: b === i })
    return out
  }

  // ------------------------------------------------------------- equalizer
  property bool eqProfilesOpen: false
  property bool eqSearchOpen: false
  property bool eqTargetOpen: false
  property bool eqIoOpen: false

  // "AutoEq", "AutoEq · 3 catalogs", "No catalogs": what Find online searches.
  readonly property string catalogsLabel: {
    var on = page.state ? page.state.eqSources.filter(function(x) { return x.enabled }) : []
    if (!page.state || page.state.eqSources.length === 0) return ""
    if (on.length === 0) return "No catalogs"
    var first = String(on[0].name || on[0].id || "catalog")
    return on.length === 1 ? first : first + " · " + on.length + " catalogs"
  }
  readonly property var eqTargetRows: page.state ? page.state.eqTargets : []
  property string eqSearchText: ""
  property var expandedGroups: ({})
  property bool providersOpen: false
  property string addKind: "github"
  property bool addPending: false
  property int bandRevision: 0
  property real eqPreampLocal: 0
  property bool eqDirty: false

  // A ListModel, not a JS array: setProperty updates a slider's band without
  // recreating the delegate, so a gain/frequency/Q drag stays continuous.
  ListModel { id: bandModel }

  function fmtGain(v) {
    var n = Number(v)
    return (n > 0 ? "+" : "") + n.toFixed(1) + " dB"
  }

  function typeLabel(type) {
    return type === "LS" ? "LOW SHELF" : type === "HS" ? "HIGH SHELF" : "PEAK"
  }
  // Short form for the band rows, where the full name crowded the numbers.
  function typeShort(type) {
    return type === "LS" ? "Low shelf" : type === "HS" ? "High shelf" : "Peak"
  }

  function fmtFreq(v) {
    var n = Number(v)
    if (n >= 1000) return (Math.round(n / 100) / 10) + " kHz"
    return Math.round(n) + " Hz"
  }

  function fmtQ(v) { return Number(v).toFixed(2) }

  function syncEq() {
    if (!state) return
    // Shown low to high. The bands are independent linear filters, so their
    // order changes nothing you hear; profiles often list them in fit order.
    var src = (state.eqBands || []).slice().sort(function(a, b) {
      return Number(a.fc || 0) - Number(b.fc || 0)
    })
    bandModel.clear()
    for (var i = 0; i < src.length; i++)
      bandModel.append({
        bandType: String(src[i].type || "PK"),
        freq: Number(src[i].fc || 1000),
        gainDb: Number(src[i].gain || 0),
        qValue: Number(src[i].q || 0.707)
      })
    eqPreampLocal = Number(state.eqPreamp)
    eqDirty = false
    bandRevision++
  }

  function bandsArray() {
    var out = []
    for (var i = 0; i < bandModel.count; i++) {
      var b = bandModel.get(i)
      out.push({ type: b.bandType, fc: b.freq, gain: b.gainDb, q: b.qValue })
    }
    return out
  }

  function bandChanged() {
    eqDirty = true
    bandRevision++
  }

  function setBandField(index, field, value) {
    if (index < 0 || index >= bandModel.count) return
    bandModel.setProperty(index, field, value)
    bandChanged()
  }

  function cycleBandType(index) {
    if (index < 0 || index >= bandModel.count) return
    var order = ["PK", "LS", "HS"]
    var at = order.indexOf(String(bandModel.get(index).bandType || "PK"))
    setBandField(index, "bandType", order[(at + 1) % order.length])
  }

  function addBand() {
    var at = 0
    while (at < bandModel.count && Number(bandModel.get(at).freq) < 1000) at++
    bandModel.insert(at, { bandType: "PK", freq: 1000, gainDb: 0, qValue: 1.0 })
    bandChanged()
  }

  function removeBand(index) {
    if (index < 0 || index >= bandModel.count) return
    bandModel.remove(index)
    bandChanged()
  }

  function applyEqChanges() {
    if (!state || state.eqProfile === "") return
    state.eqApplyBands(state.eqProfile, eqPreampLocal, bandsArray())
    eqDirty = false
  }

  function isAddress(q) {
    return q.indexOf("http://") === 0 || q.indexOf("https://") === 0
  }

  // Typing searches by itself once the text has been still for a second. A
  // pasted address is the exception: it downloads a file, so it waits for Enter.
  function runSearch() {
    if (!state) return
    var q = String(eqSearchText || "").trim()
    if (isAddress(q)) return
    state.eqSearch(q)
  }

  function importAddress() {
    var q = String(eqSearchText || "").trim()
    if (state && isAddress(q)) state.eqApply(q, null, [])
  }

  readonly property var searchGroups: {
    var list = page.state ? page.state.eqSearchResults : []
    var order = [], seen = {}
    for (var i = 0; i < list.length; i++) {
      var r = list[i]
      var k = String(r.provider)
      if (seen[k] === undefined) {
        seen[k] = order.length
        order.push({ provider: k, source: String(r.sourceName), items: [] })
      }
      order[seen[k]].items.push(r)
    }
    return order
  }

  function toggleGroup(provider) {
    var next = {}
    for (var k in expandedGroups) next[k] = expandedGroups[k]
    next[provider] = !(expandedGroups[provider] === true)
    expandedGroups = next
  }

  function kindLabel(kind) {
    return kind === "github" ? "GitHub" : kind === "json" ? "List" : "Folder"
  }

  function ago(t) {
    var n = Number(t)
    if (!(n > 0)) return "not fetched"
    var d = Math.floor((Date.now() / 1000 - n) / 86400)
    return d <= 0 ? "today" : d === 1 ? "yesterday" : d + " days ago"
  }

  Timer {
    id: searchDebounce
    interval: 400
    onTriggered: page.runSearch()
  }

  onEqSearchTextChanged: {
    if (page.isAddress(String(eqSearchText).trim())) {
      searchDebounce.stop()
      if (state) state.eqSearch("")
    } else {
      searchDebounce.restart()
    }
  }

  onViewChanged: {
    if (!state) return
    if (view !== "eq") state.eqBypass(false)
    if (view === "sources") { state.eqLoadSources(); state.eqLoadProviders() }
    else if (view === "eq") {
      state.eqLoadAssignments()
      if (state.eqSources.length === 0) state.eqLoadSources()
      if (String(eqSearchText).trim() !== "") runSearch()
    }
  }

  Connections {
    target: page.state
    function onEqProfilesChanged() {
      if (page.pendingSelect === "") return
      for (var i = 0; i < page.state.eqProfiles.length; i++)
        if (String(page.state.eqProfiles[i].name) === page.pendingSelect) {
          var n = page.pendingSelect
          page.pendingSelect = ""
          page.state.eqApply(n, null, [])
          return
        }
    }

    function onEqSourcesBusyChanged() {
      if (!page.state.eqSourcesBusy && page.addPending) {
        page.addPending = false
        if (page.state.eqSourcesError === "") {
          addTargetField.text = ""
          addNameField.text = ""
        }
      }
    }
  }

  // The input meter is a capture stream. Run it only while this page is on
  // screen: `host.open` is OmaCentral's (or the standalone popup's) visibility, and a
  // page with no host is a page that is only built when it is about to be shown.
  readonly property bool pageVisible: host && host.open !== undefined ? !!host.open : true
  onStateChanged: {
    if (state) {
      state.meterActive = pageVisible
      syncEq()
    }
  }

  Connections {
    target: page.state
    function onEqProfileChanged() { page.syncEq() }
  }
  onPageVisibleChanged: {
    if (!state) return
    state.meterActive = pageVisible
    if (!pageVisible) state.eqBypass(false)
  }
  Component.onDestruction: {
    if (!state) return
    state.meterActive = false
    state.eqBypass(false)
  }

  component Caps: Text {
    color: Util.alpha(Color.foreground, 0.45)
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.letterSpacing: 1.5
  }

  component Rule: Rectangle {
    width: parent ? parent.width : 0
    height: 1
    color: Util.alpha(Color.foreground, 0.1)
  }

  // A label row: glyph, caps title, trailing value.
  component Head: Item {
    id: head
    property string glyph: ""
    property string title: ""
    property string value: ""
    property int gap: 0
    width: parent ? parent.width : 0
    height: Style.space(22) + gap

    Item {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: Style.space(22)

      Text {
        id: headGlyph
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14)
        text: head.glyph
        color: Color.accent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        anchors.left: headGlyph.right
        anchors.leftMargin: Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
        text: head.title.toUpperCase()
        color: Util.alpha(Color.foreground, 0.45)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1.5
      }

      Text {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: head.value
        color: Util.alpha(Color.foreground, 0.45)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }


  component Switch: Item {
    id: sw
    property bool checked: false
    signal toggled()
    width: Style.space(34)
    height: Style.space(18)

    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: sw.checked
        ? Util.alpha(Color.accent, 0.85)
        : Util.alpha(Color.foreground, 0.2)

      Rectangle {
        width: Style.space(14)
        height: width
        radius: width / 2
        y: (parent.height - height) / 2
        x: sw.checked ? parent.width - width - Style.space(2) : Style.space(2)
        color: "#ffffff"
        Behavior on x { NumberAnimation { duration: Style.duration(90) } }
      }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: sw.toggled()
    }
  }

  // A horizontal gain slider with a zero mark, for a -12..+12 dB band.
  component GainSlider: Item {
    id: gain
    property real value: 0
    property real minValue: -12
    property real maxValue: 12
    property bool logarithmic: false
    property bool bipolar: true
    signal moved(real v)

    height: Style.space(18)

    readonly property real span: maxValue - minValue
    readonly property real clamped: Math.max(minValue, Math.min(maxValue, value))
    readonly property real pos: {
      if (logarithmic && minValue > 0)
        return Math.log(clamped / minValue) / Math.log(maxValue / minValue)
      return (clamped - minValue) / span
    }
    readonly property real zeroPos: {
      if (!bipolar || minValue > 0 || maxValue < 0) return 0
      return (0 - minValue) / span
    }

    function valueAt(p) {
      var q = Math.max(0, Math.min(1, p))
      if (logarithmic && minValue > 0)
        return minValue * Math.pow(maxValue / minValue, q)
      return minValue + q * span
    }

    Rectangle {
      id: track
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: 3
      radius: 2
      color: Util.alpha(Color.foreground, 0.18)

      Rectangle {
        x: (gain.bipolar ? Math.min(gain.pos, gain.zeroPos) : 0) * track.width
        width: (gain.bipolar
          ? Math.abs(gain.pos - gain.zeroPos)
          : gain.pos) * track.width
        height: parent.height
        radius: 2
        color: Color.accent
      }

      Rectangle {
        visible: gain.bipolar && gain.minValue <= 0 && gain.maxValue >= 0
        x: gain.zeroPos * track.width - 0.5
        width: 1
        height: 7
        y: -2
        color: Util.alpha(Color.foreground, 0.4)
      }
    }

    Rectangle {
      width: 9
      height: 9
      radius: 5
      color: Color.accent
      x: Math.max(0, Math.min(parent.width, gain.pos * parent.width)) - width / 2
      anchors.verticalCenter: parent.verticalCenter
    }

    // preventStealing: the page sits in a ScrollView, whose Flickable takes the
    // grab as soon as a drag wanders vertically, and the slider then stops
    // mid-gesture. The value follows the press, not the release.
    MouseArea {
      anchors.fill: parent
      preventStealing: true
      cursorShape: Qt.PointingHandCursor
      function setFrom(x) {
        gain.moved(gain.valueAt(x / width))
      }
      onPressed: function(mouse) { setFrom(mouse.x) }
      onPositionChanged: function(mouse) { if (pressed) setFrom(mouse.x) }
    }
  }

  // One band parameter on one line: name, slider, value. Three stacked
  // label-then-slider pairs made a ten-band profile over a thousand pixels
  // tall.
  component BandSlider: Item {
    id: bs
    property string label: ""
    property string valueText: ""
    property real value: 0
    property real minValue: 0
    property real maxValue: 1
    property bool logarithmic: false
    property bool bipolar: true
    signal moved(real v)

    height: Style.space(22)

    Text {
      id: bsLabel
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(66)
      text: bs.label
      color: Util.alpha(Color.foreground, 0.6)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Text {
      id: bsValue
      anchors.right: parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(62)
      horizontalAlignment: Text.AlignRight
      text: bs.valueText
      color: Util.alpha(Color.foreground, 0.7)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    GainSlider {
      anchors.left: bsLabel.right
      anchors.right: bsValue.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      value: bs.value
      minValue: bs.minValue
      maxValue: bs.maxValue
      logarithmic: bs.logarithmic
      bipolar: bs.bipolar
      onMoved: function(v) { bs.moved(v) }
    }
  }

  // Space between sections: a hairline with room on both sides. The bare
  // rule left sections one pixel and a spacing unit apart, which read as one
  // continuous list.
  component Gap: Item {
    width: parent ? parent.width : 0
    height: Style.space(18)

    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: 1
      color: Util.alpha(Color.foreground, 0.1)
    }
  }

  // A section header that opens and closes: glyph, caps title, trailing value
  // and a chevron. With `mark` set it is a row that goes somewhere instead
  // (the chevron is replaced by the mark).
  component Fold: Item {
    id: fold
    property string glyph: ""
    property string title: ""
    property string value: ""
    property string mark: ""
    property bool open: false
    signal toggled()

    width: parent ? parent.width : 0
    height: Style.space(30)

    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: foldMouse.containsMouse ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent"
    }

    Text {
      id: foldGlyph
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      text: fold.glyph
      color: Color.accent
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Text {
      anchors.left: foldGlyph.right
      anchors.leftMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      text: fold.title.toUpperCase()
      color: Util.alpha(Color.foreground, 0.6)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.letterSpacing: 1.5
    }

    Text {
      id: foldMark
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(10)
      horizontalAlignment: Text.AlignRight
      text: fold.mark !== "" ? fold.mark : (fold.open ? "▾" : "▸")
      color: Util.alpha(Color.foreground, 0.6)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Text {
      anchors.right: foldMark.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, parent.width * 0.5)
      horizontalAlignment: Text.AlignRight
      elide: Text.ElideRight
      text: fold.value
      color: Util.alpha(Color.foreground, 0.5)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    MouseArea {
      id: foldMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: fold.toggled()
    }
  }

  // A drop-down: one row showing the current choice; opening it lists the
  // others beneath, in the page, so it needs no second window and cannot be
  // clipped by the scroll area. `rows` is [{text, current}].
  component Pick: Column {
    id: pick
    property string glyph: ""
    property string text: ""
    property var rows: []
    property bool open: false
    signal toggled()
    signal chosen(int index)

    width: parent ? parent.width : 0
    spacing: Style.space(3)

    Rectangle {
      width: parent.width
      height: Style.space(32)
      radius: Style.cornerRadius
      color: pickMouse.containsMouse || pick.open
        ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : Util.alpha(Color.foreground, 0.04)
      border.width: 1
      border.color: pick.open ? Util.alpha(Color.accent, 0.5) : Util.alpha(Color.foreground, 0.2)

      Text {
        id: pickGlyph
        anchors.left: parent.left
        anchors.leftMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14)
        text: pick.glyph
        color: Color.accent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        anchors.left: pickGlyph.right
        anchors.leftMargin: Style.space(8)
        anchors.right: pickChevron.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: pick.text !== "" ? pick.text : "None"
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Text {
        id: pickChevron
        anchors.right: parent.right
        anchors.rightMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        text: pick.open ? "▴" : "▾"
        color: Util.alpha(Color.foreground, 0.6)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      MouseArea {
        id: pickMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pick.toggled()
      }
    }

    Rectangle {
      visible: pick.open
      width: parent.width
      height: pickList.implicitHeight + Style.space(8)
      radius: Style.cornerRadius
      color: Util.alpha(Color.foreground, 0.04)
      border.width: 1
      border.color: Util.alpha(Color.foreground, 0.2)

      Column {
        id: pickList
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(4)

        Repeater {
          model: pick.rows

          delegate: Item {
            required property var modelData
            required property int index
            width: pickList.width
            height: Style.space(28)

            Rectangle {
              anchors.fill: parent
              radius: Style.cornerRadius
              color: modelData.current
                ? Util.alpha(Color.accent, Style.selectedFillAlpha)
                : (rowMouse.containsMouse ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent")
            }

            Text {
              anchors.left: parent.left
              anchors.leftMargin: Style.space(8)
              anchors.right: rowCheck.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              text: modelData.text
              color: Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.bold: modelData.current
              elide: Text.ElideRight
            }

            Text {
              id: rowCheck
              anchors.right: parent.right
              anchors.rightMargin: Style.space(9)
              anchors.verticalCenter: parent.verticalCenter
              text: modelData.current ? "✓" : ""
              color: Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            MouseArea {
              id: rowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: pick.chosen(index)
            }
          }
        }
      }
    }
  }

  component Level: Item {
    id: lvl
    property real value: 0
    signal moved(real pct)

    height: Style.space(18)

    Rectangle {
      id: lvlTrack
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: 3
      radius: 2
      color: Util.alpha(Color.foreground, 0.18)

      Rectangle {
        width: lvlTrack.width * Math.max(0, Math.min(1, lvl.value))
        height: parent.height
        radius: 2
        color: Color.accent
      }
    }

    Rectangle {
      width: 9
      height: 9
      radius: 5
      color: Color.accent
      x: Math.max(0, Math.min(lvlTrack.width, lvlTrack.width * Math.max(0, Math.min(1, lvl.value)))) - width / 2
      anchors.verticalCenter: parent.verticalCenter
    }

    MouseArea {
      anchors.fill: parent
      preventStealing: true
      cursorShape: Qt.PointingHandCursor
      function setFrom(x) { lvl.moved(Math.max(0, Math.min(100, Math.round(x / width * 100)))) }
      onPressed: function(mouse) { setFrom(mouse.x) }
      onPositionChanged: function(mouse) { if (pressed) setFrom(mouse.x) }
    }
  }

  // A single-line text box with the page's side margin built in.
  component Field: Item {
    id: field
    property alias text: input.text
    readonly property bool focused: input.activeFocus
    property string placeholder: ""
    signal accepted()

    width: parent ? parent.width : 0
    height: Style.space(26)

    // Box edges sit on the page's outer edge, text on the 8 px inner line,
    // the same as Pick: inset boxes made the right edge zig-zag.
    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: Util.alpha(Color.foreground, 0.05)
      border.width: 1
      border.color: input.activeFocus
        ? Util.alpha(Color.accent, 0.7)
        : Util.alpha(Color.foreground, 0.22)
    }

    Text {
      anchors.fill: parent
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      verticalAlignment: Text.AlignVCenter
      visible: input.text === ""
      text: field.placeholder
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
      Keys.onEscapePressed: input.focus = false
      onAccepted: field.accepted()
    }
  }

  component Chip: Rectangle {
    id: chip
    property string label: ""
    property bool selected: false
    property bool disabled: false
    signal picked()

    width: chipText.implicitWidth + Style.space(16)
    height: Style.space(22)
    radius: Style.cornerRadius
    opacity: disabled ? 0.45 : 1
    property bool hovered: false
    color: chip.selected
      ? Util.alpha(Color.accent, Style.selectedFillAlpha)
      : chip.hovered && !chip.disabled ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
    border.width: 1
    border.color: chip.selected
      ? Util.alpha(Color.accent, 0.55)
      : Util.alpha(Color.foreground, Style.normalBorderAlpha)
    Accessible.name: label
    Accessible.role: Accessible.Button
    Accessible.onPressAction: if (!disabled) picked()

    Text {
      id: chipText
      anchors.centerIn: parent
      text: chip.label
      color: Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    MouseArea {
      anchors.fill: parent
      enabled: !chip.disabled
      hoverEnabled: true
      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onEntered: chip.hovered = true
      onExited: chip.hovered = false
      onClicked: chip.picked()
    }
  }

  Column {
    id: col
    width: parent.width
    spacing: Style.space(2)

    // ---- main view ----
    Column {
      id: mainView
      width: parent.width
      spacing: Style.space(2)
      visible: page.view === "main"

      // ---- output level ----
      // The percentage lives on the slider row; repeating it here would say the
      // same thing twice on adjacent lines.
      Head {
        glyph: "󰕾"
        title: "Output"
        value: ""
        gap: Style.space(4)
      }

      Pick {
        glyph: "󰓃"
        text: page.state ? page.state.deviceName : ""
        open: page.outPickOpen
        rows: page.sinkRows
        onToggled: page.outPickOpen = !page.outPickOpen
        onChosen: function(i) {
          page.outPickOpen = false
          var row = page.sinkRows[i]
          if (page.state && row) page.state.setDefaultChoice(row.id, row.name)
        }
      }

      // With the EQ on, say so where the output is chosen: what plays here is
      // corrected, and by which profile. A click opens the equalizer.
      Item {
        visible: page.state && page.state.eqOn
        width: parent.width
        height: Style.space(22)

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: "EQ · " + (page.state ? page.state.eqProfile : "") + "  ›"
          color: eqLineMouse.containsMouse ? Color.accent : Util.alpha(Color.accent, 0.8)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        MouseArea {
          id: eqLineMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.view = "eq"
        }
      }

      Item {
        width: parent.width
        height: Style.space(24)

        Text {
          id: volGlyph
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          text: page.state && page.state.muted ? "󰝟" : "󰕾"
          color: Util.alpha(Color.foreground, 0.55)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption

          MouseArea {
            anchors.fill: parent
            anchors.margins: -Style.space(4)
            cursorShape: Qt.PointingHandCursor
            onClicked: if (page.state) page.state.toggle()
          }
        }

        Text {
          id: volValue
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(34)
          horizontalAlignment: Text.AlignRight
          text: page.state ? page.state.volume + "%" : ""
          color: Util.alpha(Color.foreground, 0.7)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Item {
          anchors.left: volGlyph.right
          anchors.leftMargin: Style.space(8)
          anchors.right: volValue.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          height: Style.space(18)

          Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 3
            radius: 2
            color: Util.alpha(Color.foreground, 0.18)

            Rectangle {
              width: track.width * page.level
              height: parent.height
              radius: 2
              color: Color.accent
            }
          }

          Rectangle {
            width: 9
            height: 9
            radius: 5
            color: Color.accent
            x: Math.max(0, Math.min(track.width, track.width * page.level)) - width / 2
            anchors.verticalCenter: parent.verticalCenter
          }

          MouseArea {
            anchors.fill: parent
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function setFrom(x) {
              if (page.state) page.state.setVolume(Math.max(0, Math.min(100, Math.round(x / width * 100))))
            }
            onPressed: function(mouse) { setFrom(mouse.x) }
            onPositionChanged: function(mouse) { if (pressed) setFrom(mouse.x) }
          }
        }
      }

      Gap { }

      // ---- input ----
      Head {
        glyph: "󰍬"
        title: "Input"
        value: ""
        gap: Style.space(4)
      }

      Pick {
        glyph: "󰍬"
        text: page.state ? page.state.sourceName : ""
        open: page.inPickOpen
        rows: page.sourceRows
        onToggled: page.inPickOpen = !page.inPickOpen
        onChosen: function(i) {
          page.inPickOpen = false
          var row = page.sourceRows[i]
          if (page.state && row) page.state.setDefaultSourceChoice(row.id, row.name)
        }
      }

      Item {
        width: parent.width
        height: Style.space(24)

        Text {
          id: inGlyph
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          text: page.state && page.state.inputMuted ? "󰍭" : "󰍬"
          color: Util.alpha(Color.foreground, 0.55)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: if (page.state) page.state.toggleInputMute()
          }
        }

        Text {
          id: inValue
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(34)
          horizontalAlignment: Text.AlignRight
          text: page.state ? page.state.inputVolume + "%" : ""
          color: Util.alpha(Color.foreground, 0.7)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Level {
          anchors.left: inGlyph.right
          anchors.leftMargin: Style.space(8)
          anchors.right: inValue.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          value: page.state ? page.state.inputVolume / 100 : 0
          onMoved: function(pct) { if (page.state) page.state.setInputVolume(pct) }
        }
      }

      // The input's own level, not its volume: this is what the microphone is
      // actually picking up. Stock audio panel draws the same line under its
      // input slider, and it is the only way to see a dead or clipping source.
      Item {
        width: parent.width
        height: Math.max(4, Style.space(4))

        // Aligned to the slider above, not to the row: the glyph column and the
        // percentage column are outside the track, so the meter matches them.
        Rectangle {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(30)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(42)
          height: parent.height
          color: Util.alpha(Color.foreground, 0.18)
          opacity: page.state && page.state.inputMuted ? 0.35 : 1.0

          Rectangle {
            height: parent.height
            width: parent.width * Math.max(0, Math.min(1, page.state ? page.state.inputPeak : 0))
            color: Color.accent

            Behavior on width {
              NumberAnimation { duration: Style.duration(70) }
            }
          }
        }
      }


      Gap { }

      // ---- per-app streams ----
      Fold {
        glyph: "󰓃"
        title: "Apps"
        value: page.state ? String(page.state.streams.length) : "0"
        open: page.appsOpen
        onToggled: page.appsOpen = !page.appsOpen
      }

      Column {
        width: parent.width
        spacing: Style.space(2)
        visible: page.appsOpen


        Text {
          visible: page.state && page.state.streams.length === 0
          width: parent.width
          height: Style.space(22)
          verticalAlignment: Text.AlignVCenter
          leftPadding: Style.space(8)
          text: strings.t("audio.nothingPlaying")
          color: Util.alpha(Color.foreground, 0.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Repeater {
          model: page.state ? page.state.streamRows : []

          delegate: Column {
            required property var modelData
            width: col.width
            spacing: 1

            Item {
              width: parent.width
              height: Style.space(22)

              Text {
                id: streamGlyph
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(14)
                text: modelData.muted ? "󰝟" : "󰕾"
                color: Util.alpha(Color.foreground, 0.55)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (page.state) page.state.toggleStreamMuteById(modelData.id, modelData.name)
                }
              }

              Text {
                id: streamValue
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(34)
                horizontalAlignment: Text.AlignRight
                text: modelData.volume + "%"
                color: Util.alpha(Color.foreground, 0.6)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }

              Text {
                anchors.left: streamGlyph.right
                anchors.leftMargin: Style.space(8)
                anchors.right: streamValue.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                elide: Text.ElideRight
              }
            }

            Level {
              width: parent.width
              value: modelData.volume / 100
              onMoved: function(pct) { if (page.state) page.state.setStreamVolumeById(modelData.id, modelData.name, pct) }
            }
          }
        }

      }

      Gap { }

      // ---- sample rate and Bluetooth codec ----
      Fold {
        glyph: "󰒓"
        title: "Rate & codec"
        value: page.state && page.state.reportLoaded
          ? (page.state.isBluetooth ? page.state.codecLabel : page.state.fmtHz(page.state.inUseRate))
          : ""
        open: page.advOpen
        onToggled: {
          page.advOpen = !page.advOpen
          if (page.advOpen && page.state) page.state.refreshStatus()
        }
      }

      Column {
        width: parent.width
        spacing: Style.space(4)
        visible: page.advOpen

        // The codec and clock come from the bundled audio-capability helper. If it fails,
        // say so once rather than drawing controls that cannot act.
        Text {
          visible: page.state && !page.state.reportLoaded
          width: parent.width
          height: Style.space(24)
          verticalAlignment: Text.AlignVCenter
          leftPadding: Style.space(8)
          text: strings.t("audio.sampleRateAndCodecControlsAreUnavailable")
          color: Util.alpha(Color.foreground, 0.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Caps {
          visible: page.state && page.state.reportLoaded
          leftPadding: Style.space(8)
          text: strings.t("audio.sampleRate")
        }

        // `clock.force-rate` is the lever that acts now: 0 is Auto. A rate the
        // device offers but the clock may not reach is listed too, marked, and
        // choosing it registers it first.
        Pick {
          visible: page.state && page.state.reportLoaded
          glyph: "󰒓"
          text: page.state ? page.state.rateLabel : ""
          open: page.ratePickOpen
          rows: page.rateRows
          onToggled: page.ratePickOpen = !page.ratePickOpen
          onChosen: function(i) {
            page.ratePickOpen = false
            var r = page.rateRows[i]
            if (!page.state) return
            if (r.rate === 0) page.state.setRate("auto")
            else if (r.registered) page.state.setRate(r.rate)
            else page.state.registerAndPin(r.rate)
          }
        }

        // ---- registry: what PipeWire has been told it may use ----
        Caps {
          visible: page.state && page.state.reportLoaded
          topPadding: Style.space(6)
          leftPadding: Style.space(8)
          text: strings.t("audio.registeredRates")
        }

        Text {
          visible: page.state && page.state.reportLoaded
          width: parent.width
          wrapMode: Text.WordWrap
          leftPadding: Style.space(10)
          rightPadding: Style.space(10)
          text: page.state && page.state.liveAllowed.length > 0
            ? page.state.liveAllowed.map(function(r) { return Math.round(r / 100) / 10 }).join(", ") + " kHz"
            : "None"
          color: Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          visible: page.state && page.state.reportLoaded
          width: parent.width
          wrapMode: Text.WordWrap
          leftPadding: Style.space(10)
          rightPadding: Style.space(10)
          text: {
            if (!page.state) return ""
            if (page.state.capBusy) return "Working…"
            if (page.state.unregisteredRates.length > 0)
              return page.state.unregisteredRates.length + " not registered"
            if (page.state.needsLive) return "Written, not live yet"
            if (page.state.filesOurs) return "Registered"
            return "Not registered"
          }
          color: Util.alpha(Color.foreground, 0.5)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Flow {
          visible: page.state && page.state.reportLoaded
          width: parent.width - Style.space(16)
          x: Style.space(8)
          spacing: Style.space(6)

          Chip {
            label: strings.t("audio.discover")
            onPicked: if (page.state) { page.state.refreshReport(); page.state.refreshStatus() }
          }

          Chip {
            visible: page.state && (page.state.unregisteredRates.length > 0 || !page.state.filesOurs)
            label: strings.t("audio.register")
            onPicked: if (page.state) page.state.registerRates()
          }

          Chip {
            visible: page.state && page.state.needsLive
            label: strings.t("audio.makeLive")
            onPicked: if (page.state) page.state.makeLive()
          }

          Chip {
            visible: page.state && page.state.filesOurs
            label: page.removeArmed ? "Confirm remove" : "Remove"
            onPicked: {
              if (!page.state) return
              if (page.removeArmed) {
                page.removeArmed = false
                page.state.removeRegistration()
              } else {
                page.removeArmed = true
                removeDisarm.restart()
              }
            }
          }
        }

        Text {
          visible: page.state && page.state.capMessage !== ""
          width: parent.width
          wrapMode: Text.WordWrap
          leftPadding: Style.space(10)
          rightPadding: Style.space(10)
          text: page.state ? page.state.capMessage : ""
          color: Color.urgent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        // ---- Bluetooth codec: switch now, and prefer at the next connect ----
        Caps {
          visible: page.state && page.state.isBluetooth
          topPadding: Style.space(6)
          leftPadding: Style.space(8)
          text: strings.t("audio.codecSwitchNow")
        }

        Pick {
          visible: page.state ? page.state.isBluetooth : false
          glyph: "󰂯"
          text: page.state ? page.state.codecLabel : ""
          open: page.codecPickOpen
          rows: page.codecRows
          onToggled: page.codecPickOpen = !page.codecPickOpen
          onChosen: function(i) {
            page.codecPickOpen = false
            if (page.state) page.state.setCodec(page.codecRows[i].value)
          }
        }

        Caps {
          visible: page.state && page.state.isBluetooth
          topPadding: Style.space(6)
          leftPadding: Style.space(8)
          text: strings.t("audio.preferAtConnect")
        }

        Pick {
          visible: page.state ? page.state.isBluetooth : false
          glyph: "󰂯"
          text: page.state && (page.state.bt.preferred || []).length > 0
            ? String(page.state.bt.preferred[0]).toUpperCase() : "No preference"
          open: page.prefPickOpen
          rows: page.prefRows
          onToggled: page.prefPickOpen = !page.prefPickOpen
          onChosen: function(i) {
            page.prefPickOpen = false
            if (!page.state) return
            var v = page.prefRows[i].value
            page.state.setCodecPref(v === "" ? "none" : "codec=" + v)
          }
        }

        Caps {
          visible: page.state && page.state.isBluetooth
          topPadding: Style.space(6)
          leftPadding: Style.space(8)
          text: strings.t("audio.ldacQuality")
        }

        Pick {
          visible: page.state ? page.state.isBluetooth : false
          glyph: "󰂯"
          text: page.state && page.state.qualityLabel !== "" ? page.state.qualityLabel : "Next connect"
          open: page.qualPickOpen
          rows: page.qualRows
          onToggled: page.qualPickOpen = !page.qualPickOpen
          onChosen: function(i) {
            page.qualPickOpen = false
            if (page.state) page.state.setCodecPref("quality=" + page.qualRows[i].value)
          }
        }

        Caps {
          visible: page.state && page.state.isBluetooth
          topPadding: Style.space(6)
          leftPadding: Style.space(8)
          text: strings.t("audio.aacBitrateMode")
        }

        Pick {
          visible: page.state ? page.state.isBluetooth : false
          glyph: "󰂯"
          text: page.state && page.state.bitrateLabel !== "" ? page.state.bitrateLabel : "Next connect"
          open: page.bitPickOpen
          rows: page.bitRows
          onToggled: page.bitPickOpen = !page.bitPickOpen
          onChosen: function(i) {
            page.bitPickOpen = false
            if (page.state) page.state.setCodecPref("bitrate=" + page.bitRows[i].value)
          }
        }

        Text {
          visible: page.state && page.state.reportLoaded && !page.state.isBluetooth
          width: parent.width
          wrapMode: Text.WordWrap
          topPadding: Style.space(3)
          bottomPadding: Style.space(3)
          leftPadding: Style.space(8)
          text: strings.t("audio.codecOptionsAppearWithABluetoothOutput")
          color: Util.alpha(Color.foreground, 0.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Repeater {
          model: page.state ? page.state.warnings : []

          delegate: Text {
            required property var modelData
            width: col.width
            text: String(modelData)
            wrapMode: Text.Wrap
            leftPadding: Style.space(8)
            rightPadding: Style.space(8)
            topPadding: Style.space(3)
            color: Util.alpha(Color.foreground, 0.5)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

      }

      Gap { }

      Fold {
        glyph: "󰒓"
        title: "Equalizer"
        mark: "›"
        value: page.state && page.state.eqOn ? (page.state.eqProfile || "on") : "off"
        onToggled: page.view = "eq"
      }
    }

    // ---- headphone EQ ----
    // ---- equalizer view ----
    Column {
      id: eqView
      width: parent.width
      spacing: Style.space(2)
      visible: page.view === "eq"

      Item {
        width: parent.width
        height: Style.space(32)

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: page.state && page.state.eqOn ? "Equalizer on" : "Equalizer off"
          color: Util.alpha(Color.foreground, page.state && page.state.eqOn ? 0.85 : 0.55)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Switch {
          id: eqMaster
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          checked: page.state ? page.state.eqOn : false
          onToggled: {
            if (!page.state) return
            if (!page.state.eqOn && page.eqDirty) page.applyEqChanges()
            else page.state.eqToggle()
          }
        }

        Chip {
          visible: page.eqDirty
          anchors.right: eqMaster.left
          anchors.rightMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          label: strings.t("audio.apply")
          onPicked: page.applyEqChanges()
        }
      }

      Text {
        width: parent.width
        wrapMode: Text.Wrap
        leftPadding: Style.space(8)
        rightPadding: Style.space(8)
        text: "Corrects your headphones' frequency response, so they sound closer to neutral. Profiles come from measurements (AutoEq) or your own."
        color: Util.alpha(Color.foreground, 0.5)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Gap { }


      Text {
        visible: page.state && !page.state.eqLoaded
        width: parent.width
        height: Style.space(24)
        verticalAlignment: Text.AlignVCenter
        leftPadding: Style.space(8)
        text: strings.t("audio.installAudioEqToEnableHeadphoneEq")
        color: Util.alpha(Color.foreground, 0.4)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }


      Pick {
        glyph: "󰒓"
        text: page.state && page.state.eqProfile !== "" ? page.state.eqProfile : "Choose a profile"
        open: page.eqProfilesOpen
        rows: page.profileRows
        onToggled: page.eqProfilesOpen = !page.eqProfilesOpen
        onChosen: function(i) {
          page.eqProfilesOpen = false
          if (page.state) page.state.eqApply(page.state.eqProfiles[i].name, null, [])
        }
      }


      // New on the left, Delete alone on the right: the two used to sit
      // side by side, one slip apart.
      Item {
        visible: page.state && page.state.eqLoaded
        width: parent.width
        height: Style.space(26)

        Chip {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          label: page.newProfileOpen ? "Cancel" : "New profile"
          selected: page.newProfileOpen
          onPicked: {
            page.newProfileOpen = !page.newProfileOpen
            newProfileField.text = ""
          }
        }

        Chip {
          visible: page.state && page.state.eqProfile !== ""
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          label: page.deleteArmed ? "Confirm delete" : "Delete"
          onPicked: {
            if (!page.state) return
            if (page.deleteArmed) {
              page.deleteArmed = false
              page.state.eqDeleteProfile(page.state.eqProfile)
            } else {
              page.deleteArmed = true
              deleteDisarm.restart()
            }
          }
        }
      }

      Field {
        id: newProfileField
        visible: page.newProfileOpen
        placeholder: strings.t("audio.nameForTheNewProfile")
        onAccepted: page.createProfile(text)
      }

      Item {
        visible: page.newProfileOpen
        width: parent.width
        height: Style.space(26)

        Chip {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          label: strings.t("audio.saveCurrentAsNew")
          onPicked: page.createProfile(newProfileField.text)
        }
      }

      // ---- where the EQ plays ----
      Item {
        visible: page.state && page.state.eqLoaded
        width: parent.width
        height: Style.space(26)

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: "Applies to"
          color: Util.alpha(Color.foreground, 0.6)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Pick {
        visible: page.state && page.state.eqLoaded
        glyph: "󰓃"
        text: page.state && page.state.eqHardwareLabel !== "" ? page.state.eqHardwareLabel : "Choose an output"
        open: page.eqTargetOpen
        rows: page.eqTargetRows
        onToggled: page.eqTargetOpen = !page.eqTargetOpen
        onChosen: function(i) {
          page.eqTargetOpen = false
          var row = page.eqTargetRows[i]
          if (page.state && row) page.state.eqTarget(row.name)
        }
      }

      // Remember per output: this profile on this device, or no EQ on it.
      // Picking that device in Output later applies the choice by itself.
      Item {
        visible: page.state && page.state.eqLoaded && page.state.eqHardware !== ""
        width: parent.width
        height: Style.space(28)
        readonly property string hw: page.state ? page.state.eqHardware : ""
        readonly property string assigned: page.state ? page.state.eqAssignmentFor(hw) : ""

        Chip {
          id: useHereChip
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          visible: page.state && page.state.eqProfile !== ""
          label: "Always on this output"
          selected: parent.assigned !== "" && parent.assigned === (page.state ? page.state.eqProfile : "")
          onPicked: {
            if (!page.state) return
            page.state.eqAssign(parent.hw, selected ? "none" : page.state.eqProfile)
          }
        }

        Chip {
          anchors.left: useHereChip.visible ? useHereChip.right : parent.left
          anchors.leftMargin: useHereChip.visible ? Style.space(6) : 0
          anchors.verticalCenter: parent.verticalCenter
          label: "Never on this output"
          selected: parent.assigned === "off"
          onPicked: {
            if (!page.state) return
            page.state.eqAssign(parent.hw, selected ? "none" : "off")
          }
        }
      }

      // Hold to hear the same music without the EQ, release to get it back.
      Rectangle {
        visible: page.state && page.state.eqOn
        width: parent.width
        height: Style.space(28)
        radius: Style.cornerRadius
        color: holdMouse.pressed ? Util.alpha(Color.accent, Style.selectedFillAlpha)
          : holdMouse.containsMouse ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent"
        border.width: 1
        border.color: holdMouse.pressed ? Util.alpha(Color.accent, 0.6) : Util.alpha(Color.foreground, 0.2)

        Text {
          anchors.centerIn: parent
          text: holdMouse.pressed ? "Without EQ · release to compare" : "Hold to hear without EQ"
          color: holdMouse.pressed ? Color.foreground : Util.alpha(Color.foreground, 0.75)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        MouseArea {
          id: holdMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onPressed: if (page.state) page.state.eqBypass(true)
          onReleased: if (page.state) page.state.eqBypass(false)
          onCanceled: if (page.state) page.state.eqBypass(false)
        }
      }

      Text {
        visible: page.state && page.state.eqError !== "" && !page.eqSearchOpen
        width: parent.width
        wrapMode: Text.Wrap
        leftPadding: Style.space(8)
        rightPadding: Style.space(8)
        text: page.state ? page.state.eqError : ""
        color: Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      // ---- online profiles ----
      Fold {
        glyph: "󰖟"
        title: "Find online"
        value: page.catalogsLabel
        open: page.eqSearchOpen
        onToggled: {
          page.eqSearchOpen = !page.eqSearchOpen
          if (page.eqSearchOpen && page.state) page.state.eqLoadSources()
        }
      }

      Column {
        width: parent.width
        spacing: Style.space(4)
        visible: page.eqSearchOpen

        Field {
          id: eqSearchField
          placeholder: strings.t("audio.typeAHeadphoneModel")
          onTextChanged: page.eqSearchText = text
          onAccepted: {
            searchDebounce.stop()
            if (page.isAddress(String(page.eqSearchText).trim())) page.importAddress()
            else page.runSearch()
          }
        }

        Text {
          width: parent.width
          leftPadding: Style.space(10)
          rightPadding: Style.space(10)
          wrapMode: Text.WordWrap
          visible: text !== ""
          text: {
            var q = String(page.eqSearchText).trim()
            if (page.isAddress(q)) return "Enter to import"
            if (page.state && page.state.eqSearching) return "Searching…"
            if (q === "") return ""
            if (page.state && page.state.eqSearchResults.length === 0 && !searchDebounce.running)
              return "No profiles found"
            if (page.state && page.state.eqSearchResults.length > 0)
              return page.state.eqSearchResults.length + " results"
            return ""
          }
          color: Util.alpha(Color.foreground, 0.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          width: parent.width
          leftPadding: Style.space(10)
          rightPadding: Style.space(10)
          wrapMode: Text.WordWrap
          visible: page.state && page.state.eqSearchFailed.length > 0
          text: page.state ? "Could not read: " + page.state.eqSearchFailed.join(", ") : ""
          color: Color.urgent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Repeater {
          model: page.searchGroups

          delegate: Column {
            id: group
            required property var modelData
            readonly property bool expanded: page.expandedGroups[modelData.provider] === true
              || page.searchGroups.length === 1
            readonly property var shown: expanded ? modelData.items : modelData.items.slice(0, 3)
            width: col.width
            spacing: 0

            Item {
              width: parent.width
              height: Style.space(24)

              Rectangle {
                anchors.fill: parent
                radius: Style.cornerRadius
                color: groupMouse.containsMouse ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent"
              }

              Text {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                text: group.modelData.provider.toUpperCase()
                color: Util.alpha(Color.foreground, 0.6)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: 1.2
              }

              Text {
                anchors.right: parent.right
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                text: group.modelData.items.length + (group.modelData.items.length > 3 ? (group.expanded ? "  ▾" : "  ▸") : "")
                color: Util.alpha(Color.foreground, 0.45)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }

              MouseArea {
                id: groupMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.toggleGroup(group.modelData.provider)
              }
            }

            Repeater {
              model: group.shown

              delegate: Item {
                id: hit
                required property var modelData
                readonly property string fullName: String(modelData.name) + " (" + String(modelData.provider) + ")"
                width: group.width
                height: Style.space(26)

                Rectangle {
                  anchors.fill: parent
                  radius: Style.cornerRadius
                  color: hitMouse.containsMouse ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent"
                }

                Text {
                  id: hitCat
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  width: Math.min(implicitWidth, parent.width * 0.38)
                  horizontalAlignment: Text.AlignRight
                  elide: Text.ElideRight
                  text: String(hit.modelData.category)
                  color: Util.alpha(Color.foreground, 0.4)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }

                Text {
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(16)
                  anchors.right: hitCat.left
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  elide: Text.ElideRight
                  text: String(hit.modelData.name)
                  color: page.state && page.state.eqProfile === hit.fullName ? Color.accent : Color.foreground
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  id: hitMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (page.state) page.state.eqApplyResult(hit.modelData)
                }
              }
            }

            Item {
              visible: !group.expanded && group.modelData.items.length > 3
              width: parent.width
              height: Style.space(22)

              Text {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(16)
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("audio.show") + (group.modelData.items.length - 3) + " more"
                color: moreMouse.containsMouse ? Color.accent : Util.alpha(Color.foreground, 0.5)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }

              MouseArea {
                id: moreMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.toggleGroup(group.modelData.provider)
              }
            }
          }
        }

        Text {
          visible: page.state && page.state.eqError !== ""
          width: parent.width
          wrapMode: Text.Wrap
          leftPadding: Style.space(8)
          rightPadding: Style.space(8)
          text: page.state ? page.state.eqError : ""
          color: Color.urgent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Fold {
          glyph: "󰒓"
          title: "Manage sources"
          mark: "›"
          onToggled: page.view = "sources"
        }
      }

      // ---- import / export ----
      Fold {
        glyph: "󰈔"
        title: "Import / export"
        value: page.state && page.state.eqIoBusy ? "working…" : ""
        open: page.eqIoOpen
        onToggled: page.eqIoOpen = !page.eqIoOpen
      }

      Column {
        width: parent.width
        spacing: Style.space(5)
        visible: page.eqIoOpen

        Text {
          width: parent.width
          wrapMode: Text.Wrap
          leftPadding: Style.space(8)
          rightPadding: Style.space(8)
          text: "Reads AutoEq ParametricEQ.txt, Equalizer APO / Peace, squig.link exports and OmaCentral share codes."
          color: Util.alpha(Color.foreground, 0.45)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Field {
          id: importPathField
          placeholder: "~/Downloads/ParametricEQ.txt"
          Component.onCompleted: text = Quickshell.env("HOME") + "/Downloads/"
          onAccepted: if (page.state) page.state.eqImportFile(String(text).replace(/^~/, Quickshell.env("HOME")), "")
        }

        Item {
          width: parent.width
          height: Style.space(26)

          Chip {
            id: importChip
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            label: "Import file"
            onPicked: if (page.state) page.state.eqImportFile(String(importPathField.text).replace(/^~/, Quickshell.env("HOME")), "")
          }
          Chip {
            anchors.left: importChip.right
            anchors.leftMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            label: "Paste"
            onPicked: if (page.state) page.state.eqPaste()
          }
        }

        Caps {
          visible: page.state && page.state.eqProfile !== ""
          leftPadding: Style.space(8)
          text: "SHARE " + (page.state ? page.state.eqProfile.toUpperCase() : "")
          width: parent.width
          elide: Text.ElideRight
        }

        Flow {
          visible: page.state && page.state.eqProfile !== ""
          width: parent.width
          spacing: Style.space(6)

          Chip {
            label: "Copy for squig.link / APO"
            onPicked: if (page.state) page.state.eqExportCopy(page.state.eqProfile, "apo")
          }
          Chip {
            label: "Save .txt"
            onPicked: if (page.state) page.state.eqExportSave(page.state.eqProfile)
          }
          Chip {
            label: "Wavelet (GraphicEQ)"
            onPicked: if (page.state) page.state.eqExportCopy(page.state.eqProfile, "graphiceq")
          }
          Chip {
            label: "Copy share code"
            onPicked: if (page.state) page.state.eqShareCode(page.state.eqProfile)
          }
        }

        Text {
          visible: page.state && page.state.eqIoMessage !== ""
          width: parent.width
          wrapMode: Text.Wrap
          leftPadding: Style.space(8)
          rightPadding: Style.space(8)
          text: page.state ? page.state.eqIoMessage : ""
          color: page.state && page.state.eqIoError ? Color.urgent : Util.alpha(Color.foreground, 0.7)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Column {
        width: parent.width
        spacing: Style.space(3)
        visible: page.state && page.state.eqLoaded && bandModel.count > 0

        BandSlider {
          width: parent.width
          label: strings.t("audio.preamp")
          valueText: page.fmtGain(page.eqPreampLocal)
          value: page.eqPreampLocal
          minValue: -15
          maxValue: 5
          onMoved: function(v) {
            page.eqPreampLocal = Math.round(v * 10) / 10
            page.eqDirty = true
          }
        }

        Text {
          width: parent.width
          leftPadding: Style.space(8)
          text: "Lowers the level so boosted bands don't clip"
          color: Util.alpha(Color.foreground, 0.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Canvas {
          id: eqCurve
          width: parent.width
          height: Style.space(124)
          property real preamp: page.eqPreampLocal
          property int revision: page.bandRevision
          onRevisionChanged: requestPaint()
          onPreampChanged: requestPaint()

          // The real response of the biquad PipeWire runs (RBJ cookbook, the
          // form its bq_* nodes use), at 48 kHz. Q and shelf slope therefore
          // move the curve the way they move the sound; a hand-drawn bump did
          // not.
          function bandResponse(f, band) {
            var fs = 48000
            var f0 = Math.max(1, Math.min(fs / 2 - 1, Number(band.freq) || 1000))
            var q = Math.max(0.05, Number(band.qValue) || 0.707)
            var g = Number(band.gainDb) || 0
            var A = Math.pow(10, g / 40)
            var w0 = 2 * Math.PI * f0 / fs
            var cs = Math.cos(w0), sn = Math.sin(w0)
            var alpha = sn / (2 * q)
            var b0, b1, b2, a0, a1, a2
            if (band.bandType === "LS" || band.bandType === "HS") {
              var beta = 2 * Math.sqrt(A) * alpha
              if (band.bandType === "LS") {
                b0 = A * ((A + 1) - (A - 1) * cs + beta)
                b1 = 2 * A * ((A - 1) - (A + 1) * cs)
                b2 = A * ((A + 1) - (A - 1) * cs - beta)
                a0 = (A + 1) + (A - 1) * cs + beta
                a1 = -2 * ((A - 1) + (A + 1) * cs)
                a2 = (A + 1) + (A - 1) * cs - beta
              } else {
                b0 = A * ((A + 1) + (A - 1) * cs + beta)
                b1 = -2 * A * ((A - 1) + (A + 1) * cs)
                b2 = A * ((A + 1) + (A - 1) * cs - beta)
                a0 = (A + 1) - (A - 1) * cs + beta
                a1 = 2 * ((A - 1) - (A + 1) * cs)
                a2 = (A + 1) - (A - 1) * cs - beta
              }
            } else {
              b0 = 1 + alpha * A
              b1 = -2 * cs
              b2 = 1 - alpha * A
              a0 = 1 + alpha / A
              a1 = -2 * cs
              a2 = 1 - alpha / A
            }
            var w = 2 * Math.PI * Math.min(f, fs / 2 - 1) / fs
            var c1 = Math.cos(w), s1 = Math.sin(w), c2 = Math.cos(2 * w), s2 = Math.sin(2 * w)
            var nr = b0 + b1 * c1 + b2 * c2, ni = -(b1 * s1 + b2 * s2)
            var dr = a0 + a1 * c1 + a2 * c2, di = -(a1 * s1 + a2 * s2)
            var mag2 = (nr * nr + ni * ni) / Math.max(1e-12, dr * dr + di * di)
            return 10 * Math.log(Math.max(1e-12, mag2)) / Math.LN10
          }

          onPaint: {
            var ctx = getContext("2d")
            var w = width, h = height, mid = h / 2, range = 18
            ctx.clearRect(0, 0, w, h)
            ctx.lineWidth = 1
            ctx.strokeStyle = Qt.rgba(Color.foreground.r, Color.foreground.g,
              Color.foreground.b, 0.12)
            for (var d = -12; d <= 12; d += 6) {
              var y = mid - d / range * mid
              ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke()
            }
            for (var fq = 20; fq <= 20000; fq *= 10) {
              var x = Math.log(fq / 20) / Math.log(1000) * w
              ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke()
            }

            var pts = []
            for (var x2 = 0; x2 <= w; x2 += 2) {
              var f = 20 * Math.pow(1000, x2 / w)
              var db = preamp
              for (var i = 0; i < bandModel.count; i++)
                db += bandResponse(f, bandModel.get(i))
              var yy = mid - Math.max(-range, Math.min(range, db)) / range * mid
              pts.push([x2, yy])
            }

            ctx.beginPath()
            ctx.moveTo(0, mid)
            for (var p = 0; p < pts.length; p++) ctx.lineTo(pts[p][0], pts[p][1])
            ctx.lineTo(w, mid)
            ctx.closePath()
            ctx.fillStyle = Qt.rgba(Color.accent.r, Color.accent.g, Color.accent.b, 0.12)
            ctx.fill()

            ctx.beginPath()
            for (var q = 0; q < pts.length; q++) {
              if (q === 0) ctx.moveTo(pts[q][0], pts[q][1])
              else ctx.lineTo(pts[q][0], pts[q][1])
            }
            ctx.strokeStyle = Qt.rgba(Color.accent.r, Color.accent.g, Color.accent.b, 0.9)
            ctx.lineWidth = 1.5
            ctx.stroke()

            ctx.beginPath(); ctx.moveTo(0, mid); ctx.lineTo(w, mid)
            ctx.strokeStyle = Qt.rgba(Color.foreground.r, Color.foreground.g,
              Color.foreground.b, 0.25)
            ctx.lineWidth = 1
            ctx.stroke()

            // Axis labels: decades along the bottom, dB at the left.
            ctx.fillStyle = Qt.rgba(Color.foreground.r, Color.foreground.g,
              Color.foreground.b, 0.45)
            ctx.font = "9px sans-serif"
            var marks = [[20, "20"], [200, "200"], [2000, "2k"], [20000, "20k"]]
            for (var m = 0; m < marks.length; m++) {
              var mx = Math.log(marks[m][0] / 20) / Math.log(1000) * w
              ctx.textAlign = m === 0 ? "left" : (m === marks.length - 1 ? "right" : "center")
              ctx.fillText(marks[m][1], mx + (m === 0 ? 2 : (m === marks.length - 1 ? -2 : 0)), h - 2)
            }
            // dB on the right edge, just above each guide, clear of the curve
            // that usually starts at the left.
            ctx.textAlign = "right"
            var dbs = [12, 0, -12]
            for (var k = 0; k < dbs.length; k++) {
              var lbl = (dbs[k] > 0 ? "+" : "") + dbs[k]
              var ly = mid - dbs[k] / range * mid
              var lw = ctx.measureText(lbl).width + 6
              // A patch of the page colour behind the label, so the curve
              // passing under it cannot make it unreadable.
              ctx.fillStyle = Qt.rgba(Color.background.r, Color.background.g, Color.background.b, 0.85)
              ctx.fillRect(w - lw - 1, ly - 11, lw, 11)
              ctx.fillStyle = Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.5)
              ctx.fillText(lbl, w - 4, ly - 2)
            }

            // A dot where each band sits on the curve.
            ctx.fillStyle = Qt.rgba(Color.accent.r, Color.accent.g, Color.accent.b, 1)
            for (var bi = 0; bi < bandModel.count; bi++) {
              var bf = Number(bandModel.get(bi).freq) || 1000
              var bx = Math.log(Math.max(20, Math.min(20000, bf)) / 20) / Math.log(1000) * w
              var bdb = preamp
              for (var bj = 0; bj < bandModel.count; bj++) bdb += bandResponse(bf, bandModel.get(bj))
              var by = mid - Math.max(-range, Math.min(range, bdb)) / range * mid
              ctx.beginPath(); ctx.arc(bx, by, 2.5, 0, 2 * Math.PI); ctx.fill()
            }
          }
        }

        // The axis labels sit on the canvas's last pixels; keep the first band's
        // chip off them.
        Item { width: parent.width; height: Style.space(4) }

        Repeater {
          model: bandModel

          delegate: Column {
            id: band
            // Collapsed to a one-line summary; the three sliders open on demand.
            property bool expanded: false
            width: col.width
            spacing: 1

            Item {
              width: parent.width
              height: Style.space(28)

              // First, so the chip and the remove button above it keep their own clicks.
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: band.expanded = !band.expanded
              }

              // Fixed columns so the numbers line up down the list:
              // frequency, gain, Q, then the type (click to cycle) and remove.
              Row {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(10)

                Text {
                  width: Style.space(64)
                  horizontalAlignment: Text.AlignRight
                  text: page.fmtFreq(freq)
                  color: Color.foreground
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
                Text {
                  width: Style.space(62)
                  horizontalAlignment: Text.AlignRight
                  text: page.fmtGain(gainDb)
                  color: Number(gainDb) === 0 ? Util.alpha(Color.foreground, 0.45) : Color.foreground
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
                Text {
                  width: Style.space(52)
                  horizontalAlignment: Text.AlignRight
                  text: "Q " + page.fmtQ(qValue)
                  color: Util.alpha(Color.foreground, 0.55)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
              }

              // The type is its own left-aligned column after Q, so it no
              // longer floats in the space the hidden remove button leaves.
              Text {
                id: typeText
                x: Style.space(8) + Style.space(64 + 62 + 52) + Style.space(10) * 3 + Style.space(14)
                anchors.verticalCenter: parent.verticalCenter
                text: page.typeShort(bandType)
                color: typeMouse.containsMouse ? Color.accent : Util.alpha(Color.foreground, 0.55)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption

                MouseArea {
                  id: typeMouse
                  anchors.fill: parent
                  anchors.margins: -Style.space(5)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: page.cycleBandType(index)
                }
              }

              // Remove: shown while the row is hovered or open, with a 24 px target.
              Item {
                id: bandRemove
                width: Style.space(24)
                height: width
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                opacity: rowHover.hovered || band.expanded ? 1 : 0

                Text {
                  anchors.centerIn: parent
                  text: band.expanded ? "▾" : "×"
                  color: removeBandMouse.containsMouse && !band.expanded
                    ? Color.urgent : Util.alpha(Color.foreground, 0.6)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  id: removeBandMouse
                  anchors.fill: parent
                  enabled: parent.opacity > 0 && !band.expanded
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: page.removeBand(index)
                }
              }

              HoverHandler { id: rowHover }
            }

            Column {
              width: parent.width
              spacing: 1
              visible: band.expanded

              BandSlider {
                width: parent.width
                label: strings.t("audio.frequency")
                valueText: page.fmtFreq(freq)
                value: freq
                minValue: 20
                maxValue: 20000
                logarithmic: true
                bipolar: false
                onMoved: function(v) { page.setBandField(index, "freq", Math.round(v)) }
              }

              BandSlider {
                width: parent.width
                label: strings.t("audio.gain")
                valueText: page.fmtGain(gainDb)
                value: gainDb
                minValue: -15
                maxValue: 15
                onMoved: function(v) {
                  page.setBandField(index, "gainDb", Math.round(v * 10) / 10)
                }
              }

              BandSlider {
                width: parent.width
                label: strings.t("audio.q")
                valueText: page.fmtQ(qValue)
                value: qValue
                minValue: 0.1
                maxValue: 10
                // Useful Q lives between about 0.5 and 3; a linear track puts all
                // of it in the first fifth.
                logarithmic: true
                bipolar: false
                onMoved: function(v) {
                  page.setBandField(index, "qValue", Math.round(v * 100) / 100)
                }
              }

            }

            Rule { }
          }
        }

        Item {
          width: parent.width
          height: Style.space(26)

          Chip {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            label: strings.t("audio.addBand")
            onPicked: page.addBand()
          }

          Text {
            anchors.right: parent.right
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            text: bandModel.count + " bands"
            color: Util.alpha(Color.foreground, 0.45)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }

    }

    // ---- sources view (a sibling of eqView, not a child hidden by it) ----
    Column {
      id: sourcesView
      width: parent.width
      spacing: Style.space(2)
      visible: page.view === "sources"

      Gap { }

      Repeater {
        model: page.state ? page.state.eqSources : []

        delegate: Item {
          id: srcRow
          required property var modelData
          width: col.width
          height: Style.space(42)

          Switch {
            id: srcSwitch
            anchors.left: parent.left
            anchors.leftMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            checked: srcRow.modelData.enabled === true
            onToggled: if (page.state) page.state.eqSourceEnable(srcRow.modelData.id, !srcRow.modelData.enabled)
          }

          Item {
            id: srcTrail
            anchors.right: parent.right
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(40)
            height: Style.space(22)

            Text {
              visible: srcRow.modelData.builtin === true
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("audio.builtIn")
              color: Util.alpha(Color.foreground, 0.4)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            Text {
              visible: srcRow.modelData.builtin !== true
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: "×"
              color: srcDel.containsMouse ? Color.urgent : Util.alpha(Color.foreground, 0.6)
              font.family: Style.font.family
              font.pixelSize: Style.font.title

              MouseArea {
                id: srcDel
                anchors.fill: parent
                anchors.margins: -Style.space(8)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (page.state) page.state.eqSourceRemove(srcRow.modelData.id)
              }
            }
          }

          Column {
            anchors.left: srcSwitch.right
            anchors.leftMargin: Style.space(10)
            anchors.right: srcTrail.left
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Text {
              width: parent.width
              elide: Text.ElideRight
              text: String(srcRow.modelData.name)
              color: srcRow.modelData.enabled ? Color.foreground : Util.alpha(Color.foreground, 0.5)
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            Text {
              width: parent.width
              elide: Text.ElideRight
              text: page.kindLabel(srcRow.modelData.kind) + " · " + srcRow.modelData.count
                + " profiles · " + page.ago(srcRow.modelData.updated)
              color: Util.alpha(Color.foreground, 0.45)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            Text {
              width: parent.width
              elide: Text.ElideMiddle
              text: String(srcRow.modelData.target)
              color: Util.alpha(Color.foreground, 0.35)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }
        }
      }

      Item {
        width: parent.width
        height: Style.space(26)

        Chip {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          label: strings.t("audio.refreshAll")
          onPicked: if (page.state) page.state.eqSourceRefresh("")
        }

        Text {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          visible: page.state && page.state.eqSourcesBusy
          text: strings.t("audio.working")
          color: Util.alpha(Color.foreground, 0.5)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Gap { }

      Fold {
        glyph: "󰖟"
        title: "Providers"
        value: page.state && page.state.eqProviders.length > 0
          ? page.state.eqProviders.filter(function(x) { return x.enabled }).length + " of " + page.state.eqProviders.length
          : ""
        open: page.providersOpen
        onToggled: {
          page.providersOpen = !page.providersOpen
          if (page.providersOpen && page.state) page.state.eqLoadProviders()
        }
      }

      Repeater {
        model: page.providersOpen && page.state ? page.state.eqProviders : []

        delegate: Item {
          id: provRow
          required property var modelData
          width: col.width
          height: Style.space(28)

          Switch {
            id: provSwitch
            anchors.left: parent.left
            anchors.leftMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            checked: provRow.modelData.enabled === true
            onToggled: if (page.state) page.state.eqProviderEnable(provRow.modelData.provider, !provRow.modelData.enabled)
          }

          Text {
            anchors.left: provSwitch.right
            anchors.leftMargin: Style.space(10)
            anchors.right: provCount.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: String(provRow.modelData.provider)
            color: provRow.modelData.enabled ? Color.foreground : Util.alpha(Color.foreground, 0.5)
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Text {
            id: provCount
            anchors.right: parent.right
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            text: provRow.modelData.count
            color: Util.alpha(Color.foreground, 0.45)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }

      Head {
        glyph: "󰐕"
        title: "Add a source"
      }

      Item {
        width: parent.width
        height: Style.space(28)

        Row {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)

          Chip {
            label: strings.t("audio.githubRepo")
            selected: page.addKind === "github"
            onPicked: page.addKind = "github"
          }

          Chip {
            label: strings.t("audio.listAddress")
            selected: page.addKind === "json"
            onPicked: page.addKind = "json"
          }

          Chip {
            label: strings.t("audio.folder")
            selected: page.addKind === "folder"
            onPicked: page.addKind = "folder"
          }
        }
      }

      Field {
        id: addTargetField
        placeholder: page.addKind === "github" ? "owner/repo or owner/repo@branch"
          : page.addKind === "json" ? "https://example.com/profiles.json"
          : "/path/to/folder of ParametricEQ.txt files"
        onAccepted: addButton.picked()
      }

      Field {
        id: addNameField
        placeholder: strings.t("audio.nameOptional")
        onAccepted: addButton.picked()
      }

      Item {
        width: parent.width
        height: Style.space(28)

        Chip {
          id: addButton
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          label: page.state && page.state.eqSourcesBusy && page.addPending ? "Checking…" : "Add source"
          disabled: !page.state || page.state.eqSourcesBusy || String(addTargetField.text).trim() === ""
          onPicked: {
            if (!page.state || page.state.eqSourcesBusy) return
            if (String(addTargetField.text).trim() === "") return
            page.addPending = true
            page.state.eqSourceAdd(page.addKind, String(addTargetField.text).trim(), String(addNameField.text).trim())
          }
        }
      }

      Text {
        visible: page.state && page.state.eqSourcesError !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        leftPadding: Style.space(10)
        rightPadding: Style.space(10)
        text: page.state ? page.state.eqSourcesError : ""
        color: Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }
}
