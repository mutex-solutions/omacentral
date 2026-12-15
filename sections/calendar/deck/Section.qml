import QtQuick
import qs.Commons
import "../Model.js" as M

// OmaCentral adapter. There is no toggle: a tap opens the page, which is what OmaCentral
// does for a section without toggle(). The half and 1x1 tiles use OmaCentral's own
// body, since label and detail already say what is next. The larger tiles list
// what is coming up.
Item {
  id: s

  readonly property var state: stateLoader.item

  readonly property bool active: state ? state.active : false
  readonly property string label: state ? state.label : "Calendar"
  readonly property string detail: state ? state.detail : ""
  readonly property string icon: state ? state.icon : "󰃭"
  readonly property var notice: state ? state.notice : null

  readonly property Component tileSquare: listTile
  readonly property Component tileFull: listTile

  Loader {
    id: stateLoader
    source: "../State.qml"
  }

  Component {
    id: listTile

    Item {
      id: body
      signal holdStarted()
      signal holdEnded()
      signal pageRequested(string sectionId)
      readonly property var st: s.state
      readonly property var list: st ? st.upcomingList : []
      readonly property double now: st ? st.now : Date.now()
      readonly property real rowH: Style.space(22)
      readonly property int capacity: Math.max(1, Math.floor((rows.height + Style.space(2)) / rowH))
      // Every size gets the heading (it says what the rows are); a short 4x1
      // tile keeps it tight so two events still fit under it.
      readonly property bool roomy: height > Style.space(100)

      MouseArea {
        id: pageArea
        anchors.fill: parent
        property bool held: false
        cursorShape: Qt.PointingHandCursor
        onPressed: {
          held = false
          pageHold.restart()
          body.holdStarted()
        }
        onReleased: {
          pageHold.stop()
          body.holdEnded()
          if (!held) body.pageRequested("")
        }
        onCanceled: {
          pageHold.stop()
          body.holdEnded()
        }

        // A custom body does not get the host's hold gesture. Match it here.
        Timer {
          id: pageHold
          interval: 450
          onTriggered: {
            pageArea.held = true
            body.holdEnded()
            body.pageRequested("")
          }
        }
      }

      // Small caps, like every other heading in OmaCentral. It used to be the date
      // ("Today, 14 Dec"), which the empty state then repeated in full.
      Text {
        id: heading
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Style.space(10)
        anchors.rightMargin: Style.space(10)
        anchors.topMargin: body.roomy ? Style.space(10) : Style.space(7)
        text: M.tileHeading(body.list, body.now).toUpperCase()
        color: s.active ? Color.accent : Util.alpha(Color.foreground, 0.45)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1.5
        elide: Text.ElideRight
      }

      Item {
        id: rows
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: heading.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: Style.space(10)
        anchors.rightMargin: Style.space(10)
        anchors.topMargin: body.roomy ? Style.space(4) : Style.space(2)
        anchors.bottomMargin: Style.space(6)
        clip: true

        Text {
          visible: body.list.length === 0
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: s.icon + "  " + s.detail
          color: Util.alpha(Color.foreground, 0.6)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        Repeater {
          model: body.list.slice(0, body.capacity)

          Item {
            required property var modelData
            required property int index
            y: index * body.rowH
            width: rows.width
            height: body.rowH

            Rectangle {
              id: dot
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(6)
              height: width
              radius: width / 2
              color: (body.st ? body.st.eventColor(modelData) : modelData.color) || Color.accent
            }

            Text {
              id: time
              anchors.left: dot.right
              anchors.leftMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(68)
              text: M.shortColumn(modelData, body.now)
              color: Util.alpha(Color.foreground, 0.6)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }

            Text {
              anchors.left: time.right
              anchors.leftMargin: Style.space(4)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: modelData.title
              color: Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }
        }
      }
    }
  }
}
