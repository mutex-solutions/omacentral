import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as M

// Power state, shared by the tile and the page. Everything is read without
// root and shown only where this machine has it:
//
//   - battery and charge limit: Omarchy's `omarchy-battery-status --shell`
//     (empty on a desktop) and `omarchy-battery-limit on|off|once` (UPower)
//   - power profile: Omarchy's own per-source choice, set with
//     `omarchy-powerprofiles-set ac|battery <profile>`, which saves it and
//     applies it when that source is in use; Omarchy re-applies it at login
//   - GPUs, temperatures, fans: scripts/power-read (JSON). The tile asks with
//     --quick (no GPU queried) every 20 s; an open page reads fully every 3 s.
//   - GPU modes: the root helper /usr/local/libexec/omarchy-power-gpu through
//     pkexec, when installed (scripts/install-helper.sh)
Item {
  id: s

  // ---- battery (Battery 0.2.0, unchanged) ----
  property var info: ({})
  property bool busy: false
  property string error: ""

  readonly property bool present: M.present(info)
  readonly property string limitState: M.limitState(info)
  readonly property bool supported: limitState !== "unsupported"
  readonly property bool limitOn: M.limitOn(info)
  readonly property bool toppingUp: limitState === "once"
  readonly property int capacity: M.pct(info.percentage)

  // ---- power ----
  property var power: null
  property bool pageOpen: false
  property bool powerBusy: false
  property string powerError: ""
  property string gpuBusy: ""          // the PCI address being changed
  property bool loginApplied: false
  property bool installing: false

  readonly property var profiles: M.profiles(power)
  readonly property string profile: power ? String(power.active || "") : ""
  readonly property string source: M.source(power)
  readonly property bool hasBattery: present || (!!power && power.battery)
  readonly property var gpus: power ? (power.gpus || []).filter(M.gpuShown) : []
  readonly property bool helper: !!power && power.helper

  // OmaCentral's five
  readonly property bool active: profile === "power-saver"
  readonly property string label: "Power"
  readonly property string icon: M.tileIcon(power, info)
  readonly property string detail: M.tileDetail(power, info)

  function refresh() {
    if (!readProc.running) readProc.running = true
    readPower()
  }

  function readPower() {
    if (powerProc.running) return
    powerProc.command = ["bash", powerRead, pageOpen ? "" : "--quick"].filter(function(a) { return a !== "" })
    powerProc.running = true
  }

  readonly property string powerRead: {
    var u = String(Qt.resolvedUrl("scripts/power-read"))
    return u.indexOf("file://") === 0 ? decodeURIComponent(u.substring(7)) : u
  }

  // Tap: the next profile, for the source in use, saved the way Omarchy's
  // own panel saves it.
  function toggle() {
    var next = M.nextProfile(power)
    if (next) setProfile(source, next)
  }

  function setProfile(src, name) {
    if (profileProc.running || (src !== "ac" && src !== "battery")) return
    if (profiles.indexOf(name) < 0) return
    powerError = ""
    powerBusy = true
    profileProc.command = ["omarchy-powerprofiles-set", src, name]
    profileProc.running = true
  }

  readonly property string installScript: {
    var u = String(Qt.resolvedUrl("scripts/install-helper.sh"))
    return u.indexOf("file://") === 0 ? decodeURIComponent(u.substring(7)) : u
  }

  // The GPU helper, installed from the page: pkexec has Omarchy's polkit agent
  // ask for the password, then the script runs as root (no sudo inside).
  function installHelper() {
    if (installProc.running) return
    powerError = ""
    installing = true
    installProc.command = ["pkexec", "bash", installScript]
    installProc.running = true
  }

  property string fanBusy: ""          // the channel being changed

  // A fan preset, through the root helper, which writes lm_sensors'
  // /etc/fancontrol and starts or stops fancontrol.service.
  function setFan(channel, preset) {
    if (fanProc.running || !power || !power.fanControl || !power.fanControl.helper) return
    powerError = ""
    fanBusy = channel
    fanProc.command = ["pkexec", "/usr/local/libexec/omarchy-power-fan", "set", channel, preset]
    fanProc.running = true
  }

  function setGpu(addr, mode) {
    if (gpuProc.running || !helper) return
    powerError = ""
    gpuBusy = addr
    gpuProc.command = ["pkexec", "/usr/local/libexec/omarchy-power-gpu", "set", addr, mode]
    gpuProc.running = true
  }

  // Tap on the battery page: limit on <-> off. "100% once", or cancel it.
  function toggleLimit() { if (supported) run(M.tapAction(info)) }
  function chargeFullOnce() { if (supported) run(M.onceAction(info)) }

  function run(mode) {
    if (writeProc.running) return
    error = ""
    busy = true
    writeProc.command = ["omarchy-battery-limit", mode]
    writeProc.running = true
  }

  // The boot service re-applies GPU modes; a laptop dGPU can lose its mode
  // while asleep, so once per shell start, re-apply what was chosen.
  function applyAtLogin() {
    if (loginApplied || !helper || !power) return
    loginApplied = true
    var any = (power.gpus || []).some(function(g) { return g.mode !== "balanced" && !g.asleep })
    if (any && !gpuProc.running) {
      gpuProc.command = ["pkexec", "/usr/local/libexec/omarchy-power-gpu", "apply"]
      gpuProc.running = true
    }
  }

  onPageOpenChanged: readPower()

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
    id: powerProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var p = M.parsePower(text)
        if (!p) return
        // A quick read leaves the GPUs' last full readings in place.
        if (p.quick && s.power && s.power.gpus) {
          var old = {}
          s.power.gpus.forEach(function(g) { old[g.addr] = g })
          p.gpus = p.gpus.map(function(g) {
            var o = old[g.addr]
            return o && !g.asleep ? Object.assign({}, o, { mode: g.mode, level: g.level }) : g
          })
        }
        s.power = p
        s.applyAtLogin()
      }
    }
  }

  Process {
    id: profileProc
    stderr: StdioCollector { id: profileErr; waitForEnd: true }
    onExited: function(code) {
      s.powerBusy = false
      if (code !== 0) s.powerError = String(profileErr.text || "").trim() || ("could not set the power profile (" + code + ")")
      s.readPower()
    }
  }

  Process {
    id: gpuProc
    stderr: StdioCollector { id: gpuErr; waitForEnd: true }
    onExited: function(code) {
      s.gpuBusy = ""
      // 126/127: pkexec was dismissed or not allowed.
      if (code !== 0) s.powerError = String(gpuErr.text || "").trim() || ("could not set the GPU mode (" + code + ")")
      s.readPower()
    }
  }

  Process {
    id: fanProc
    stderr: StdioCollector { id: fanErr; waitForEnd: true }
    onExited: function(code) {
      s.fanBusy = ""
      if (code !== 0) s.powerError = String(fanErr.text || "").trim() || ("could not set the fan preset (" + code + ")")
      s.readPower()
    }
  }

  Process {
    id: installProc
    stderr: StdioCollector { id: installErr; waitForEnd: true }
    onExited: function(code) {
      s.installing = false
      // 126: the password prompt was dismissed; 127: not authorised.
      if (code === 126 || code === 127) s.powerError = "Not installed: the password was not given."
      else if (code !== 0) s.powerError = String(installErr.text || "").trim() || ("the helper could not be installed (" + code + ")")
      s.readPower()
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
  Timer { interval: 20000; running: !s.pageOpen; repeat: true; onTriggered: s.refresh() }
  Timer { interval: 3000; running: s.pageOpen; repeat: true; onTriggered: s.refresh() }

  Component.onCompleted: refresh()
}
