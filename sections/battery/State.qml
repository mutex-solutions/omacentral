import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as M

// Battery state, shared by the tile and the page.
//
// Since 0.2.0 this is a thin client of Omarchy 4.6's own charge limit:
// reading is `omarchy-battery-status --shell` (what Omarchy's power panel
// reads), and changing is `omarchy-battery-limit on|off|once`, which asks
// UPower (EnableChargeThreshold) — no root helper of our own any more.
// "100% once" is re-armed by Omarchy's battery service once the battery is
// full or unplugged, so nothing here watches for it.
Item {
  id: s

  property var info: ({})
  property bool busy: false
  property string error: ""

  readonly property bool present: M.present(info)
  readonly property string limitState: M.limitState(info)
  readonly property bool supported: limitState !== "unsupported"
  readonly property bool limitOn: M.limitOn(info)
  readonly property bool toppingUp: limitState === "once"
  readonly property int capacity: M.pct(info.percentage)

  // Deck's five
  readonly property bool active: limitOn
  readonly property string label: "Battery"
  readonly property string icon: M.icon(capacity, M.charging(info))
  readonly property string detail: present ? M.detail(info) : "No battery"

  function refresh() { if (!readProc.running) readProc.running = true }

  // Tap: limit on <-> off.
  function toggle() { if (supported) run(M.tapAction(info)) }

  // "100% once", or cancel it (back to the limit).
  function chargeFullOnce() { if (supported) run(M.onceAction(info)) }

  function run(mode) {
    if (writeProc.running) return
    error = ""
    busy = true
    writeProc.command = ["omarchy-battery-limit", mode]
    writeProc.running = true
  }

  Process {
    id: readProc
    command: ["omarchy-battery-status", "--shell"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var next = M.parse(String(text || ""))
        // Omarchy's panel keeps the last good reading when a refresh comes back
        // empty around plug/unplug; an empty first read means no battery.
        if (Object.keys(next).length > 0 || !s.present) s.info = next
      }
    }
  }

  Process {
    id: writeProc
    stderr: StdioCollector { id: writeErr; waitForEnd: true }
    onExited: function(code) {
      s.busy = false
      if (code !== 0) s.error = String(writeErr.text || "").trim() || ("could not change the charge limit (" + code + ")")
      settle.restart()
    }
  }

  // UPower reflects the change at once, but give the firmware a beat.
  Timer { id: settle; interval: 300; onTriggered: s.refresh() }
  Timer { interval: 15000; running: true; repeat: true; onTriggered: s.refresh() }

  Component.onCompleted: refresh()
}
