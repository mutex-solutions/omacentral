import QtQuick
import QtQuick.Controls
import qs.Commons

// Tailscale page, rendered by Deck and by this plugin's own popup.
//
// All of the system work happens in Omarchy's Service.qml, loaded by State.qml.
// This file is a view: a status hero with the one switch, the exit-node list,
// the machines on the tailnet, and the accounts when more than one exists.
Item {
  id: page

  Translations { id: strings; directory: Qt.resolvedUrl("../i18n") }

  property var state: null
  property var host: null

  implicitHeight: col.implicitHeight

  readonly property bool onScreen: host && host.open !== undefined ? !!host.open : true
  readonly property bool ready: !!state && state.installed
  readonly property bool hasInfo: !!state && state.installed
  property string searchQuery: ""
  readonly property bool keyboardEditing: searchField.activeFocus

  function matches(peer) {
    if (searchQuery.trim() === "") return true
    var haystack = (state.displayName(peer) + " " + state.peerIp(peer) + " "
      + String(peer.DNSName || "") + " " + String(peer.HostName || "")).toLowerCase()
    return haystack.indexOf(searchQuery.trim().toLowerCase()) !== -1
  }
  readonly property var filteredPeers: {
    if (!state) return []
    var out = []
    for (var i = 0; i < state.peers.length; i++) if (matches(state.peers[i])) out.push(state.peers[i])
    return out
  }
  readonly property var filteredExitNodes: {
    if (!state) return []
    var out = []
    for (var i = 0; i < state.exitNodes.length; i++) if (matches(state.exitNodes[i])) out.push(state.exitNodes[i])
    return out
  }

  function syncPeerRequest() {
    if (!state) return
    state.pageDetailsWanted = onScreen
    state.refresh(true, onScreen)
  }
  onStateChanged: syncPeerRequest()
  onOnScreenChanged: syncPeerRequest()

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

  component Chip: Rectangle {
    id: chip
    property string label: ""
    property string hint: ""
    property bool urgent: false
    signal picked()

    width: chipText.implicitWidth + Style.space(16)
    height: Style.space(22)
    radius: Style.cornerRadius
    property bool hovered: false
    color: chip.hovered ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
    border.width: 1
    border.color: Util.alpha(chip.urgent ? Color.urgent : Color.foreground, 0.35)
    Accessible.name: hint !== "" ? hint : label
    Accessible.role: Accessible.Button
    Accessible.onPressAction: picked()
    ToolTip.visible: hovered && hint !== ""
    ToolTip.text: hint
    ToolTip.delay: 450

    Text {
      id: chipText
      anchors.centerIn: parent
      text: chip.label
      textFormat: Text.PlainText
      color: chip.urgent ? Color.urgent : Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: chip.hovered = true
      onExited: chip.hovered = false
      onClicked: chip.picked()
    }
  }

  // A pill switch, the same object the connectivity cluster's radios use.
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

        Behavior on x {
          NumberAnimation { duration: Style.duration(90) }
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: sw.toggled()
    }
  }

  Column {
    id: col
    width: parent.width
    spacing: Style.space(2)

    // ---- hero ----
    Item {
      width: parent.width
      height: Style.space(44)

      TailscaleIcon {
        id: heroMark
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        iconSize: Style.space(26)
        color: Color.foreground
        crossed: page.state ? !page.state.active : false
        warning: page.state ? page.state.needsLogin : false
      }

      Column {
        anchors.left: heroMark.right
        anchors.leftMargin: Style.space(10)
        anchors.right: heroSwitch.visible ? heroSwitch.left : parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
          width: parent.width
          text: strings.t("tailscale.tailscale")
          color: Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }

        Caps {
          width: parent.width
          text: page.state ? page.state.statusText : ""
          elide: Text.ElideRight
        }
      }

      Switch {
        id: heroSwitch
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: page.ready
        checked: page.state ? page.state.active : false
        onToggled: if (page.state) page.state.toggle()
      }
    }

    Rule { }

    Text {
      visible: page.state && !page.state.installed
      width: parent.width
      height: Style.space(28)
      verticalAlignment: Text.AlignVCenter
      leftPadding: Style.space(8)
      text: strings.t("tailscale.tailscaleIsNotInstalledOnThisMachine")
      color: Util.alpha(Color.foreground, 0.5)
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    Item {
      width: parent.width
      height: Style.space(30)
      visible: page.state ? page.state.needsLogin : false

      Text {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(8)
        anchors.right: loginChip.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("tailscale.thisDeviceNeedsToBeSignedIn")
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Chip {
        id: loginChip
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        label: strings.t("tailscale.signIn")
        onPicked: if (page.state) page.state.login()
      }
    }

    // This device, while the tailnet is up.
    Item {
      width: parent.width
      height: Style.space(34)
      visible: page.ready && page.state.active

      Column {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(8)
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        Text {
          width: parent.width
          text: page.state ? page.state.selfName : ""
          color: Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Caps {
          width: parent.width
          text: page.state ? page.state.selfIp : ""
        }
      }
    }

    Text {
      visible: page.state && page.state.lastError !== ""
      width: parent.width
      wrapMode: Text.Wrap
      leftPadding: Style.space(8)
      rightPadding: Style.space(8)
      topPadding: Style.space(3)
      bottomPadding: Style.space(3)
      text: page.state ? page.state.lastError : ""
      color: Color.urgent
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Caps {
      visible: page.state && page.state.actionStatus !== ""
      width: parent.width
      height: Style.space(18)
      leftPadding: Style.space(8)
      verticalAlignment: Text.AlignVCenter
      text: page.state ? page.state.actionStatus : ""
      elide: Text.ElideRight
    }

    TextField {
      id: searchField
      visible: page.ready && page.state.active
      width: parent.width
      height: Style.space(30)
      placeholderText: strings.t("tailscale.searchMachinesAndExitNodes")
      text: page.searchQuery
      onTextChanged: page.searchQuery = text
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          text = ""
          focus = false
          event.accepted = true
        }
      }
      color: Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      background: Rectangle {
        color: Util.alpha(Color.foreground, 0.05)
        border.width: 1
        border.color: Util.alpha(Color.foreground, 0.2)
      }
    }

    // ---- exit nodes ----
    Rule { visible: page.hasInfo && page.filteredExitNodes.length > 0 }

    Head {
      glyph: "⇥"
      title: "Exit nodes"
      visible: page.hasInfo && page.filteredExitNodes.length > 0
      value: page.state ? String(page.filteredExitNodes.length) : ""
      gap: Style.space(4)
    }

    ListView {
      width: parent.width
      height: Math.min(page.filteredExitNodes.length * Style.space(32), Style.space(160))
      visible: page.filteredExitNodes.length > 0
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: page.filteredExitNodes
      ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

      delegate: Item {
        required property var modelData
        readonly property bool current: page.state ? page.state.isExitNode(modelData) : false

        width: col.width
        height: Style.space(32)

        Rectangle {
          anchors.fill: parent
          color: parent.current ? Util.alpha(Color.accent, Style.selectedFillAlpha) : "transparent"
        }

        Column {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.right: checkMark.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1

          Text {
            width: parent.width
            text: page.state ? page.state.displayName(modelData) : ""
            color: parent.parent.current ? Color.accent : Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }

          Caps {
            width: parent.width
            text: modelData.Mullvad === true
              ? "Mullvad"
              : (page.state ? page.state.peerIp(modelData) : "")
          }
        }

        Text {
          id: checkMark
          anchors.right: parent.right
          anchors.rightMargin: Style.space(9)
          anchors.verticalCenter: parent.verticalCenter
          text: parent.current ? "✓" : ""
          color: Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: if (page.state) page.state.setExitNode(modelData)
        }
      }
    }

    Caps {
      visible: page.hasInfo && page.state.hasExitNode
      width: parent.width
      height: Style.space(18)
      leftPadding: Style.space(8)
      verticalAlignment: Text.AlignVCenter
      text: strings.t("tailscale.tapTheActiveExitNodeToDisconnect")
    }

    // ---- machines ----
    Rule { visible: page.hasInfo && page.state.active }

    Head {
      glyph: "▣"
      title: "Machines"
      visible: page.hasInfo && page.state.active
      value: page.state
        ? (page.searchQuery.trim() !== ""
          ? page.filteredPeers.length + " shown"
          : page.state.onlineCount + "/" + page.state.peers.length)
        : ""
      gap: Style.space(4)
    }

    Text {
      visible: page.hasInfo && page.state.active && page.filteredPeers.length === 0
      width: parent.width
      height: Style.space(24)
      verticalAlignment: Text.AlignVCenter
      leftPadding: Style.space(8)
      text: page.searchQuery.trim() !== "" ? "No matching machines"
        : (page.state.peersLoaded ? "No machines on this tailnet" : "Loading machines…")
      color: Util.alpha(Color.foreground, 0.4)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    ListView {
      width: parent.width
      height: Math.min(page.filteredPeers.length * Style.space(34), Style.space(220))
      visible: page.filteredPeers.length > 0
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: page.filteredPeers
      ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

      delegate: Item {
        required property var modelData
        readonly property bool online: page.state ? page.state.isOnline(modelData) : false
        readonly property bool exit: page.state ? page.state.isExitNode(modelData) : false

        width: col.width
        height: Style.space(34)

        Text {
          id: osGlyph
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(16)
          text: page.state ? page.state.osIcon(modelData.OS) : ""
          color: Util.alpha(Color.foreground, 0.65)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Column {
          anchors.left: osGlyph.right
          anchors.leftMargin: Style.space(6)
          anchors.right: rightMark.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1

          Text {
            width: parent.width
            text: page.state ? page.state.displayName(modelData) : ""
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }

          Caps {
            width: parent.width
            text: {
              var ip = page.state ? page.state.peerIp(modelData) : ""
              var tag = parent.parent.exit ? " · exit node" : ""
              return ip + tag
            }
          }
        }

        Row {
          id: rightMark
          anchors.right: parent.right
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          height: Style.space(22)
          spacing: Style.space(4)

          Chip { label: "󰆏"; hint: "Copy IPv4 address"; onPicked: if (page.state) page.state.copyPeerIp(modelData) }
          Chip {
            visible: page.state && page.state.canSendFiles(modelData)
            label: "󰁦"
            hint: "Send files with Taildrop"
            onPicked: if (page.state) page.state.sendFile(modelData)
          }
          Item {
            width: Style.space(10)
            height: Style.space(10)
            Rectangle {
              anchors.centerIn: parent
              width: parent.width
              height: width
              radius: width / 2
              color: parent.parent.parent.online ? Color.accent : Util.alpha(Color.foreground, 0.18)
            }
          }
        }

        MouseArea {
          anchors.fill: parent
          anchors.rightMargin: rightMark.width + Style.space(12)
          cursorShape: Qt.PointingHandCursor
          onClicked: if (page.state) page.state.copyPeerIp(modelData)
        }
      }
    }

    Caps {
      visible: page.hasInfo && page.state.active && page.filteredPeers.length > 0
      width: parent.width
      height: Style.space(18)
      leftPadding: Style.space(8)
      verticalAlignment: Text.AlignVCenter
      text: strings.t("tailscale.copyIpv4SendFilesWithTaildrop")
    }

    // ---- accounts ----
    Rule {
      visible: page.ready && (page.state.accounts.length > 1
        || page.state.accountsAccessDenied)
    }

    Head {
      glyph: "◍"
      title: "Accounts"
      visible: page.ready && (page.state.accounts.length > 1
        || page.state.accountsAccessDenied)
      value: page.state ? String(page.state.accounts.length) : ""
      gap: Style.space(4)
    }

    Repeater {
      model: page.state ? page.state.accounts : []

      delegate: Item {
        required property var modelData
        readonly property bool current: page.state ? page.state.isCurrentAccount(modelData) : false

        width: col.width
        height: Style.space(28)

        Rectangle {
          anchors.fill: parent
          color: parent.current ? Util.alpha(Color.accent, Style.selectedFillAlpha) : "transparent"
        }

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.right: accountMark.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: page.state ? page.state.accountLabel(modelData) : ""
          color: parent.current ? Color.accent : Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          id: accountMark
          anchors.right: parent.right
          anchors.rightMargin: Style.space(9)
          anchors.verticalCenter: parent.verticalCenter
          text: parent.current ? "✓" : ""
          color: Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: if (page.state) page.state.switchAccount(page.state.accountId(modelData))
        }
      }
    }

    Item {
      width: parent.width
      height: Style.space(30)
      visible: page.ready && page.state.accountsAccessDenied

      Text {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(8)
        anchors.right: authChip.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("tailscale.accountSwitchingNeedsAuthorization")
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Chip {
        id: authChip
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        label: strings.t("tailscale.authorize")
        onPicked: if (page.state) page.state.authorizeOperator()
      }
    }
  }
}
