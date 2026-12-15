import QtQuick

// OmaCentral adapter: the five members OmaCentral reads, forwarded to the shared State.
// Tap moves to the next power profile for the source in use (saved the way
// Omarchy's own panel saves it); hold opens the page. OmaCentral hands the page
// `state`, so tile and page read one object.
Item {
  id: s

  readonly property var state: stateLoader.item

  readonly property bool active: state ? state.active : false
  readonly property string label: state ? state.label : "Power"
  readonly property string detail: state ? state.detail : ""
  readonly property string icon: state ? state.icon : "󰚥"

  function toggle() {
    if (state) state.toggle()
  }

  Loader {
    id: stateLoader
    source: "../State.qml"
  }
}
