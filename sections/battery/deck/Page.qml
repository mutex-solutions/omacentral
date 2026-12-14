import QtQuick
import qs.Commons
import qs.Ui
import "../Model.js" as M

// Battery page, laid out like Omarchy's own battery panel (panels/power):
// hero (icon · title/state · percentage), the charge bar, a two-column facts
// grid, a separator, then bordered buttons under a section header — the same
// components (qs.Ui Button / PanelSectionHeader / PanelSeparator), so it reads
// as part of Omarchy. Since 0.2.0 the limit is Omarchy's own
// (omarchy-battery-limit): on, off, or 100% once. Battery history and sleep
// drain stay in Omarchy's power panel, one button away.
Item {
  id: page

  property var state: null
  property var host: null

  readonly property var st: state
  readonly property color fg: Color.foreground
  readonly property string family: Style.font.family
  readonly property bool ready: !!st && st.present
  readonly property var info: st ? st.info : ({})

  implicitHeight: column.implicitHeight

  component InfoPair: Row {
    property string label: ""
    property string value: ""
    width: parent.width
    spacing: Style.space(8)
    InfoLabel { text: label }
    Item { width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth - parent.spacing * 2); height: 1 }
    InfoValue { text: value }
  }
  component InfoLabel: Text {
    textFormat: Text.PlainText
    color: page.fg
    opacity: 0.6
    font.family: page.family
    font.pixelSize: Style.font.bodySmall
  }
  component InfoValue: Text {
    textFormat: Text.PlainText
    color: page.fg
    font.family: page.family
    font.pixelSize: Style.font.bodySmall
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(14)

    // ---------- Hero ----------
    Item {
      width: parent.width
      implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroPercent.implicitHeight)

      Text {
        id: heroIcon
        textFormat: Text.PlainText
        text: page.st ? page.st.icon : "󰁹"
        color: page.fg
        font.family: page.family
        font.pixelSize: Style.font.display
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }

      Column {
        id: heroLabels
        anchors.left: heroIcon.right
        anchors.leftMargin: Style.space(14)
        anchors.right: heroPercent.left
        anchors.rightMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        Text {
          text: "Battery"
          textFormat: Text.PlainText
          color: page.fg
          font.family: page.family
          font.pixelSize: Style.font.title
          font.bold: true
          elide: Text.ElideRight
          width: parent.width
        }

        Text {
          textFormat: Text.PlainText
          text: (page.ready ? (page.st.toppingUp ? "Charging to 100% once" : M.stateText(page.info)) : "No battery").toUpperCase()
          color: Qt.darker(page.fg, 1.4)
          font.family: page.family
          font.pixelSize: Style.font.caption
          font.bold: true
          font.letterSpacing: 1.2
          elide: Text.ElideRight
          width: parent.width
        }
      }

      Text {
        id: heroPercent
        textFormat: Text.PlainText
        text: page.st && page.st.capacity >= 0 ? page.st.capacity + "%" : "—"
        color: page.fg
        font.family: page.family
        font.pixelSize: Style.font.displayLarge
        font.bold: true
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    // ---------- Charge bar, with a tick at the limit ----------
    Item {
      width: parent.width
      implicitHeight: Style.space(8)

      Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(page.fg.r, page.fg.g, page.fg.b, 0.12)
      }

      Rectangle {
        anchors.left: track.left
        anchors.verticalCenter: track.verticalCenter
        height: track.height
        radius: track.radius
        color: page.fg
        width: Math.max(track.height, track.width * Math.max(0, Math.min(1, (page.st ? page.st.capacity : 0) / 100)))
        Behavior on width { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic } }
      }

      // Where charging stops.
      Rectangle {
        visible: page.ready && page.st.limitOn && M.cap(page.info) > 0
        x: Math.round(track.width * M.cap(page.info) / 100) - width / 2
        anchors.verticalCenter: track.verticalCenter
        width: Math.max(2, Style.space(2))
        height: track.height + Style.space(6)
        radius: width / 2
        color: Color.accent
      }
    }

    // ---------- Facts ----------
    Row {
      visible: page.ready
      width: parent.width
      spacing: Style.space(20)

      Column {
        width: (parent.width - parent.spacing) / 2
        spacing: Style.spacing.labelGap
        InfoPair { label: "Battery size"; value: page.info.size || "—" }
        InfoPair { label: "Charge cycles"; value: page.info.cycles || "—" }
        InfoPair { label: "Health"; value: page.info.health || "—" }
      }

      Column {
        width: (parent.width - parent.spacing) / 2
        spacing: Style.spacing.labelGap
        InfoPair { label: "Charge limit"; value: M.limitText(page.info) }
        InfoPair { label: "Battery state"; value: page.ready ? M.stateText(page.info) : "—" }
        InfoPair { label: page.info.state === "charging" ? "Time to full" : "Time left"; value: page.info.time || "—" }
      }
    }

    PanelSeparator { foreground: page.fg }

    // ---------- Charge limit (Omarchy's) ----------
    Column {
      width: parent.width
      spacing: Style.space(10)
      visible: page.ready && page.st.supported

      PanelSectionHeader {
        text: "Charge limit"
        foreground: page.fg
        fontFamily: page.family
      }

      Row {
        id: actionRow
        width: parent.width
        spacing: Style.space(6)
        readonly property int count: page.st && (page.st.limitOn || page.st.toppingUp) ? 2 : 1
        readonly property real cellWidth: (width - spacing * (count - 1)) / count

        Button {
          width: actionRow.cellWidth
          iconText: page.st && page.st.limitOn ? "󰚥" : "󰂄"
          iconSize: Style.font.title
          text: page.st && page.st.limitOn ? "Limit off" : "Limit on"
          fontSize: Style.font.bodySmall
          foreground: page.fg
          fontFamily: page.family
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
          bordered: true
          active: !!page.st && page.st.limitOn
          opacity: page.st && page.st.busy ? 0.5 : 1
          onClicked: if (page.st && !page.st.busy) page.st.toggle()
        }

        Button {
          width: actionRow.cellWidth
          visible: !!page.st && (page.st.limitOn || page.st.toppingUp)
          iconText: "󰂅"
          iconSize: Style.font.title
          text: page.st && page.st.toppingUp ? "Cancel 100%" : "100% once"
          fontSize: Style.font.bodySmall
          foreground: page.fg
          fontFamily: page.family
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
          bordered: true
          active: !!page.st && page.st.toppingUp
          opacity: page.st && page.st.busy ? 0.5 : 1
          onClicked: if (page.st && !page.st.busy) page.st.chargeFullOnce()
        }
      }

      Text {
        width: parent.width
        text: !page.st ? "" : page.st.toppingUp
          ? "Charging to 100% this once. Omarchy turns the limit back on when the battery is full or unplugged."
          : (M.cap(page.info) > 0
            ? "Omarchy's limit stops charging at " + M.cap(page.info) + "%."
            : "Omarchy's limit is set by the firmware.")
        textFormat: Text.PlainText
        color: page.fg
        opacity: 0.55
        font.family: page.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }

      Text {
        width: parent.width
        visible: !!page.st && page.st.error !== ""
        text: page.st ? page.st.error : ""
        textFormat: Text.PlainText
        color: Color.urgent
        font.family: page.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }
    }

    // History, sleep drain and power profiles live in Omarchy's power panel.
    Button {
      width: parent.width
      visible: !!page.host
      iconText: "󰄨"
      iconSize: Style.font.title
      text: "Battery history in Omarchy"
      fontSize: Style.font.bodySmall
      foreground: page.fg
      fontFamily: page.family
      horizontalPadding: Style.spacing.controlPaddingX
      verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
      bordered: true
      onClicked: if (page.host) page.host.openStock("omarchy.power")
    }

    Text {
      width: parent.width
      visible: !!page.st && (!page.st.present || !page.st.supported)
      text: page.st && !page.st.present ? "No battery here."
        : "This laptop exposes no charge limit to UPower, so Omarchy cannot cap charging."
      textFormat: Text.PlainText
      color: page.fg
      opacity: 0.6
      font.family: page.family
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.Wrap
    }
  }
}
