import QtQuick
import qs.Commons

// OmaCentral adapter. Full-width adds peer count and exit-node/IP state; half and
// compact retain OmaCentral's standard body.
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
      property bool peersAcquired: false
      function acquirePeers() {
        if (peersAcquired || !st) return
        peersAcquired = true
        st.setFullTilePeers(true)
      }
      Component.onCompleted: acquirePeers()
      onStChanged: acquirePeers()
      Component.onDestruction: if (peersAcquired && st) st.setFullTilePeers(false)
      readonly property string title: st && st.selfName !== "" ? st.selfName : st ? st.label : ""
      readonly property string subtitle: !st ? "" : !st.active ? st.detail
        : st.onlineCount + (st.onlineCount === 1 ? " online" : " online")
      readonly property string metric: st && st.active
        ? (st.activeExitName !== "" ? st.activeExitName : "Direct") : ""
      readonly property string metricLabel: st && st.active ? st.selfIp : ""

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
        width: Math.min(Style.space(116), Math.max(metricText.implicitWidth, ipText.implicitWidth))
        spacing: Style.space(2)
        Text {
          id: metricText
          width: parent.width; horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText; text: full.metric; color: Color.foreground
          font.family: Style.font.family; font.pixelSize: Style.font.body
          font.bold: true; elide: Text.ElideRight
        }
        Text {
          id: ipText
          width: parent.width; horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText; text: full.metricLabel
          color: Util.alpha(Color.foreground, 0.5); font.family: Style.font.family
          font.pixelSize: Style.font.caption; elide: Text.ElideRight
        }
      }
    }
  }

  Loader { id: stateLoader; source: "../State.qml" }
}
