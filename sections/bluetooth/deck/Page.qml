import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons

// Bluetooth page for OmaCentral and the standalone popup. Device operations use
// Omarchy's helper; this view makes pair/connect/forget state explicit.
Item {
  id: page
  Translations { id: strings; directory: Qt.resolvedUrl("../i18n") }

  property var state: null
  property var host: null
  property string forgetAddress: ""
  readonly property bool uiOpen: !host || host.open
  implicitHeight: col.implicitHeight

  function syncScanner() { if (state) state.setScanning(uiOpen) }
  onStateChanged: syncScanner()
  onUiOpenChanged: syncScanner()
  Component.onDestruction: if (state) state.setScanning(false)

  component Caps: Text {
    color: Util.alpha(Color.foreground, 0.45)
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.letterSpacing: 1.5
    textFormat: Text.PlainText
  }
  component Rule: Rectangle {
    width: parent ? parent.width : 0
    height: 1
    color: Util.alpha(Color.foreground, 0.1)
  }
  component Head: Item {
    property string title: ""
    property string value: ""
    width: parent ? parent.width : 0
    height: Style.space(24)
    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: title.toUpperCase()
      color: Util.alpha(Color.foreground, 0.45)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.letterSpacing: 1.5
      textFormat: Text.PlainText
    }
    Text {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: value
      color: Util.alpha(Color.foreground, 0.45)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      textFormat: Text.PlainText
    }
  }
  component ActionButton: Rectangle {
    id: button
    property string text: ""
    property bool primary: false
    signal clicked()
    implicitWidth: label.implicitWidth + Style.space(12)
    width: implicitWidth
    height: Style.space(26)
    radius: Style.cornerRadius
    color: primary ? Util.alpha(Color.accent, Style.selectedFillAlpha)
      : (area.containsMouse ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent")
    border.width: 1
    border.color: primary ? Util.alpha(Color.accent, 0.6) : Util.alpha(Color.foreground, 0.25)
    Accessible.name: text
    Accessible.role: Accessible.Button
    Accessible.onPressAction: clicked()
    Text {
      id: label
      anchors.centerIn: parent
      text: button.text
      color: Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      textFormat: Text.PlainText
    }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: button.clicked()
    }
  }
  component Switch: Rectangle {
    id: sw
    property bool on: false
    signal toggled()
    width: Style.space(34)
    height: Style.space(18)
    radius: height / 2
    color: on ? Util.alpha(Color.accent, 0.85) : Util.alpha(Color.foreground, 0.2)
    border.width: activeFocus ? 2 : 0
    border.color: Color.foreground
    activeFocusOnTab: true
    Accessible.name: strings.t("bluetooth.bluetooth")
    Accessible.role: Accessible.Switch
    Accessible.checked: on
    Accessible.onPressAction: toggled()
    Keys.onSpacePressed: toggled()
    Keys.onReturnPressed: toggled()
    Rectangle {
      width: Style.space(14)
      height: width
      radius: width / 2
      y: (parent.height - height) / 2
      x: sw.on ? parent.width - width - Style.space(2) : Style.space(2)
      color: "#ffffff"
    }
    MouseArea {
      anchors.fill: parent
      anchors.margins: -Style.space(8)
      cursorShape: Qt.PointingHandCursor
      onClicked: { sw.forceActiveFocus(); sw.toggled() }
    }
  }

  component DeviceRow: Item {
    id: row
    property var dev: null
    readonly property string address: dev ? String(dev.address || "") : ""
    // A group of nearby devices sharing one name (State.rows, discoveryRows).
    readonly property bool isGroup: !!(dev && dev.groupKey)
    readonly property bool isConnected: dev && dev.connected
    readonly property bool known: page.state && page.state.known(dev)
    readonly property string pending: page.state ? page.state.pending(dev) : ""
    readonly property string error: page.state ? page.state.error(dev) : ""
    readonly property bool confirming: page.forgetAddress !== "" && page.forgetAddress === address
    readonly property string actionText: pending === "pairing" ? "Pairing…"
      : pending === "connecting" ? "Connecting…" : pending === "disconnecting" ? "Disconnecting…"
      : pending === "forgetting" ? "Forgetting…" : ""
    readonly property string status: {
      if (isGroup) return dev.groupCount + " devices with this name"
      if (confirming) return "Forget this device?"
      if (error !== "") return error
      if (pending === "pairing") return "Confirm any code on both devices"
      if (pending !== "") return actionText
      if (dev && dev.showAddress && !isConnected) return (known ? "Paired" : "Not paired") + " · " + address
      if (isConnected) {
        var battery = page.state.batteryText(dev)
        return "Connected" + (battery ? " · " + battery : "")
      }
      return known ? "Paired" : "Not paired"
    }
    width: parent ? parent.width : 0
    height: Style.space(48)

    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: row.isConnected ? Util.alpha(Color.accent, Style.selectedFillAlpha)
        : (hover.containsMouse ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent")
      border.width: row.isConnected || row.confirming ? 1 : 0
      border.color: row.confirming ? Util.alpha(Color.urgent, 0.6) : Util.alpha(Color.accent, 0.5)
    }
    Text {
      id: glyph
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(18)
      text: row.isGroup ? (row.dev.expanded ? "⌄" : "›") : page.state ? page.state.deviceIcon(row.dev) : "󰂯"
      color: row.isConnected ? Color.accent : Util.alpha(Color.foreground, 0.5)
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
    }
    Column {
      anchors.left: glyph.right
      anchors.leftMargin: Style.space(8)
      anchors.right: actions.left
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2
      Text {
        width: parent.width
        text: page.state ? page.state.deviceLabel(row.dev) : ""
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.bold: row.isConnected
        elide: Text.ElideRight
        textFormat: Text.PlainText
      }
      Text {
        width: parent.width
        text: row.status
        color: row.error !== "" || row.confirming ? Color.urgent : Util.alpha(Color.foreground, 0.48)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
        textFormat: Text.PlainText
      }
    }
    Row {
      id: actions
      visible: !row.isGroup
      anchors.right: parent.right
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(4)
      ActionButton {
        visible: row.pending !== ""
        enabled: false
        text: row.actionText
      }
      ActionButton {
        visible: row.pending === "" && !row.isConnected && !row.confirming
        primary: !row.known
        text: row.known ? "Connect" : "Pair"
        onClicked: { page.forgetAddress = ""; page.state.activate(row.dev) }
      }
      ActionButton {
        visible: row.pending === "" && row.isConnected && !row.confirming
        text: strings.t("bluetooth.disconnect")
        onClicked: page.state.activate(row.dev)
      }
      ActionButton {
        visible: row.pending === "" && row.known && !row.isConnected
        text: row.confirming ? "Confirm" : "Forget"
        onClicked: {
          if (row.confirming) { page.state.forget(row.dev); page.forgetAddress = "" }
          else page.forgetAddress = row.address
        }
      }
      ActionButton {
        visible: row.confirming
        text: strings.t("bluetooth.cancel")
        onClicked: page.forgetAddress = ""
      }
    }
    MouseArea {
      id: hover
      anchors.fill: parent
      anchors.rightMargin: row.isGroup ? 0 : actions.width + Style.space(12)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        if (row.isGroup) { page.state.toggleGroup(row.dev.groupKey); return }
        if (row.confirming) { page.forgetAddress = ""; return }
        if (row.pending === "") page.state.activate(row.dev)
      }
    }
  }

  Column {
    id: col
    width: parent.width
    spacing: Style.space(3)
    Item {
      width: parent.width
      height: Style.space(48)
      Text {
        id: heroGlyph
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(30)
        text: page.state && page.state.connected ? page.state.deviceIcon(page.state.connected) : "󰂯"
        color: page.state && page.state.active ? Color.accent : Util.alpha(Color.foreground, 0.4)
        font.family: Style.font.family
        font.pixelSize: Style.font.display
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
      }
      Column {
        anchors.left: heroGlyph.right
        anchors.leftMargin: Style.space(10)
        anchors.right: heroSwitch.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
          width: parent.width
          text: page.state && page.state.connected ? page.state.deviceLabel(page.state.connected)
            : (page.state && page.state.active ? "No device connected" : "Bluetooth off")
          color: Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
          elide: Text.ElideRight
          textFormat: Text.PlainText
        }
        Caps {
          width: parent.width
          text: !page.state || !page.state.active ? "DISABLED"
            : page.state.connected
              ? ("CONNECTED" + (page.state.batteryText(page.state.connected) ? " · " + page.state.batteryText(page.state.connected) : ""))
              : "READY TO PAIR"
        }
      }
      Switch {
        id: heroSwitch
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        on: page.state && page.state.active
        onToggled: if (page.state) page.state.toggle()
      }
    }
    Rule { }
    Item {
      width: parent.width
      // As tall as the list, up to a cap: a fixed 340 left one nearby device
      // floating over a large empty gap. The floor keeps the empty state's text.
      height: page.state && page.state.active
        ? Math.min(Style.space(340), Math.max(Style.space(96), deviceList.contentHeight)) : 0
      visible: page.state && page.state.active
      ListView {
        id: deviceList
        anchors.fill: parent
        clip: true
        model: page.state ? page.state.rows : []
        spacing: Style.space(2)
        boundsBehavior: Flickable.StopAtBounds
        section.property: "group"
        section.criteria: ViewSection.FullString
        section.delegate: Head {
          width: deviceList.width
          title: section === "devices" ? "My devices" : "Nearby devices"
          value: {
            if (!page.state) return ""
            return section === "devices" ? String(page.state.mine.length) : String(page.state.nearby.length)
          }
        }
        delegate: DeviceRow { width: deviceList.width; dev: modelData.device }
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
      }
      Column {
        anchors.centerIn: parent
        spacing: Style.space(8)
        visible: page.state && page.state.rows.length === 0
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: page.state && page.state.adapter && page.state.adapter.discovering
            ? "Looking for devices…" : "No devices found"
          color: Util.alpha(Color.foreground, 0.5)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          textFormat: Text.PlainText
        }
        ActionButton {
          anchors.horizontalCenter: parent.horizontalCenter
          text: strings.t("bluetooth.scanAgain")
          onClicked: { page.state.setScanning(false); page.state.setScanning(true) }
        }
      }
    }
    Rule { }
    Item {
      width: parent.width
      height: Style.space(28)
      // While discovering this is status, not a button: it used to be a
      // bordered chip that read as clickable.
      readonly property bool discovering: page.state && page.state.adapter && page.state.adapter.discovering
      Text {
        visible: parent.discovering
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: "◌  Scanning…"
        color: Util.alpha(Color.foreground, 0.5)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        textFormat: Text.PlainText
      }
      ActionButton {
        visible: !parent.discovering
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("bluetooth.scanAgain")
        onClicked: { page.state.setScanning(false); page.state.setScanning(true) }
      }
      ActionButton {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("bluetooth.omarchySettings")
        onClicked: Quickshell.execDetached(["omarchy-shell", "shell", "summon", "omarchy.bluetooth", "{}"])
      }
    }
  }
}
