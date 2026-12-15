import QtQuick
import qs.Commons

// OmaCentral adapter. Full-width adds the connected device and battery/paired count;
// half and compact retain OmaCentral's standard body.
Item {
  id: s

  readonly property var state: stateLoader.item
  readonly property bool active: state ? state.active : false
  readonly property string label: state ? state.label : ""
  readonly property string detail: state ? state.detail : ""
  readonly property string icon: state ? state.icon : ""

  function toggle() { if (state) state.toggle() }

  readonly property Component tileFull: fullTile

  Component {
    id: fullTile
    Item {
      id: full
      signal holdStarted()
      signal holdEnded()
      signal pageRequested(string sectionId)
      readonly property var st: s.state
      readonly property bool connected: st && st.connected
      readonly property string battery: st && st.connected ? st.batteryText(st.connected) : ""
      readonly property string title: connected ? st.deviceLabel(st.connected) : st ? st.label : ""
      readonly property string subtitle: !st ? "" : !st.active ? "off"
        : connected ? "Connected" : "Ready to pair"
      readonly property string metric: !st || !st.active ? ""
        : battery !== "" ? battery : String(st.mine.length)
      readonly property string metricLabel: battery !== "" ? "BATTERY" : "PAIRED"

      MouseArea {
        anchors.fill: parent
        property bool held: false
        cursorShape: Qt.PointingHandCursor
        onPressed: { held = false; pageHold.restart(); full.holdStarted() }
        onReleased: {
          pageHold.stop(); full.holdEnded()
          if (!held) full.pageRequested("")
        }
        onCanceled: { pageHold.stop(); full.holdEnded() }
        Timer {
          id: pageHold
          interval: 450
          onTriggered: { parent.held = true; full.holdEnded(); full.pageRequested("") }
        }
      }

      Item {
        id: glyph
        anchors.left: parent.left
        anchors.leftMargin: Style.space(12)
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Style.space(28)
        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: full.st ? full.st.icon : ""
          color: full.st && full.st.active ? Color.accent : Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.display
        }
      }
      Column {
        anchors.left: glyph.right
        anchors.leftMargin: Style.space(8)
        anchors.right: metricColumn.visible ? metricColumn.left : parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)
        Text {
          width: parent.width; textFormat: Text.PlainText; text: full.title
          color: Color.foreground; font.family: Style.font.family
          font.pixelSize: Style.font.body; font.bold: true; elide: Text.ElideRight
        }
        Text {
          width: parent.width; textFormat: Text.PlainText; text: full.subtitle
          color: Util.alpha(Color.foreground, 0.6); font.family: Style.font.family
          font.pixelSize: Style.font.caption; elide: Text.ElideRight
        }
      }
      Column {
        id: metricColumn
        visible: full.metric !== ""
        anchors.right: parent.right
        anchors.rightMargin: Style.space(12)
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(64)
        spacing: Style.space(2)
        Text {
          width: parent.width; horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText; text: full.metric; color: Color.foreground
          font.family: Style.font.family; font.pixelSize: Style.font.body; font.bold: true
        }
        Text {
          width: parent.width; horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText; text: full.metricLabel
          color: Util.alpha(Color.foreground, 0.5); font.family: Style.font.family
          font.pixelSize: Style.font.caption; font.letterSpacing: 1.2
        }
      }
    }
  }

  Loader { id: stateLoader; source: "../State.qml" }
}
