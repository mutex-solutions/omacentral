import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import "/usr/share/omarchy/shell/plugins/panels/bluetooth/Model.js" as BtModel
import qs.Commons

// Bluetooth state shared by the standalone widget and OmaCentral. Power and device
// operations deliberately stay on Omarchy's helpers; BlueZ persistence and the
// pair → trust → connect sequence are not reimplemented here.
Item {
  id: s

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property bool active: !!adapter && adapter.enabled
  readonly property string label: strings.t("bluetooth.bluetooth")
  readonly property string icon: "󰂯"

  readonly property var devices: Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property var lists: BtModel.deviceLists(devices)
  readonly property var mine: lists.connected.concat(lists.known)
  readonly property var nearby: lists.discovered
  readonly property var connected: lists.connected.length > 0 ? lists.connected[0] : null
  function deviceRow(d) {
    var row = BtModel.deviceRow(d)
    if (!row) return null
    row.icon = String(d.icon || "")
    row.known = known(d)
    return row
  }
  // Nearby devices as Omarchy 4.6's panel lists them (BtModel.discoveryRows):
  // a name is a display group, not an identity, so several devices sharing a
  // name collapse into one expandable group row ({groupKey, groupCount,
  // expanded}), and an expanded group lists every address so each stays
  // selectable. Rows from discoveryRows are plain deviceRow()s; ours also
  // carry icon and known, so members are completed from the live device.
  property var expandedGroups: ({})
  function toggleGroup(key) {
    if (!key) return
    var next = BtModel.cloneMap(expandedGroups)
    if (next[key]) delete next[key]
    else next[key] = true
    expandedGroups = next
  }
  readonly property var rows: {
    var out = []
    for (var i = 0; i < mine.length; i++) out.push({ device: deviceRow(mine[i]), group: "devices" })
    var found = BtModel.discoveryRows(nearby, expandedGroups, "")
    for (var j = 0; j < found.length; j++) {
      var r = found[j]
      if (!r.groupKey) {
        var d = deviceFor(r.address)
        r.icon = d ? String(d.icon || "") : ""
        r.known = d ? known(d) : false
      }
      out.push({ device: r, group: "nearby" })
    }
    return out
  }

  readonly property string detail: {
    if (!active) return "off"
    return connected ? deviceLabel(connected) : "on"
  }

  function toggle() {
    Quickshell.execDetached(["omarchy-bluetooth-power", active ? "off" : "on"])
  }

  property bool scanWanted: false
  function setScanning(on) {
    scanWanted = !!on
    if (!adapter || !adapter.enabled) return
    // Avoid a redundant BlueZ start, which logs "Operation already in progress".
    if (scanWanted && !adapter.discovering) adapter.discovering = true
    else if (!scanWanted && adapter.discovering) adapter.discovering = false
  }
  onAdapterChanged: if (scanWanted && active) setScanning(true)
  onActiveChanged: if (scanWanted) setScanning(active)
  Component.onDestruction: setScanning(false)
  // Stock collapses discovery groups when its panel closes; ours when the
  // scan stops (the page closing or Bluetooth turning off).
  onScanWantedChanged: if (!scanWanted) expandedGroups = ({})

  function known(d) {
    if (!d) return false
    if (d.known !== undefined) return d.known === true
    return !!(d.paired || d.bonded || d.trusted)
  }
  function deviceFor(address) {
    for (var i = 0; i < devices.length; i++)
      if (devices[i] && devices[i].address === address) return devices[i]
    return null
  }
  function deviceLabel(d) { return d ? BtModel.deviceLabel(d) : "" }
  function deviceIcon(d) {
    var icon = d ? String(d.icon || "") : ""
    if (icon.indexOf("audio") === 0) return "󰋋"
    if (icon.indexOf("input-keyboard") === 0) return "󰌌"
    if (icon.indexOf("input-mouse") === 0) return "󰍽"
    if (icon.indexOf("phone") === 0) return "󰄜"
    if (icon.indexOf("video") === 0 || icon.indexOf("display") === 0) return "󰍹"
    return "󰂯"
  }
  function batteryText(d) {
    return d && d.batteryAvailable ? Math.round(Number(d.battery || 0) * 100) + "%" : ""
  }

  // Pending state is resolved from actual BlueZ state, never from the helper's
  // exit status (the shared helper intentionally suppresses detailed errors).
  property var pendingActions: ({})
  property var actionErrors: ({})

  function pending(d) { return d ? BtModel.pendingAction(pendingActions, d.address) : "" }
  function error(d) { return d && actionErrors[d.address] ? actionErrors[d.address] : "" }
  function command(d) {
    if (!d) return ""
    if (d.connected) return "disconnect"
    return known(d) ? "connect" : "pair"
  }

  function setPending(address, action) {
    pendingActions = BtModel.withPendingAction(pendingActions, address, action)
    if (action) pendingTimeout.restart()
    else if (Object.keys(pendingActions).length === 0) pendingTimeout.stop()
  }
  function clearError(address) {
    if (!address || !actionErrors[address]) return
    var next = BtModel.cloneMap(actionErrors)
    delete next[address]
    actionErrors = next
  }
  function runDeviceAction(d, action, pendingState) {
    d = d ? deviceFor(d.address) : null
    if (!d || !d.address || pending(d)) return
    clearError(d.address)
    setPending(d.address, pendingState)
    Quickshell.execDetached(["omarchy-bluetooth-device", action, String(d.address)])
  }
  function activate(d) {
    var action = command(d)
    if (!action) return
    var pendingState = action === "pair" ? "pairing" : (action === "connect" ? "connecting" : "disconnecting")
    runDeviceAction(d, action, pendingState)
  }
  function forget(d) { runDeviceAction(d, "forget", "forgetting") }

  function syncPendingActions() {
    var next = BtModel.cloneMap(pendingActions)
    var changed = false
    for (var address in next) {
      var action = next[address]
      var found = null
      for (var i = 0; i < devices.length; i++) {
        if (devices[i] && devices[i].address === address) { found = devices[i]; break }
      }
      var connectedNow = (action === "connecting" || action === "pairing") && found && found.connected
      var disconnectedNow = action === "disconnecting" && found && !found.connected
      var forgotten = action === "forgetting" && (!found || !known(found))
      if (connectedNow || disconnectedNow || forgotten) {
        if (connectedNow) scheduleAudioOutputSwitch(found)
        delete next[address]
        changed = true
      }
    }
    if (changed) pendingActions = next
    if (Object.keys(pendingActions).length === 0) pendingTimeout.stop()
  }
  onDevicesChanged: syncPendingActions()
  onListsChanged: syncPendingActions()

  Timer {
    id: pendingTimeout
    interval: 45000 // pair and connect each have a 20 s budget in the helper
    onTriggered: {
      var nextErrors = BtModel.cloneMap(s.actionErrors)
      for (var address in s.pendingActions) {
        var action = s.pendingActions[address]
        nextErrors[address] = action === "pairing"
          ? "Pairing failed. Put the device in pairing mode and try again."
          : (action === "forgetting" ? "Could not forget device" : "Connection timed out")
      }
      s.actionErrors = nextErrors
      s.pendingActions = ({})
    }
  }

  // Audio routing starts only once BlueZ reports connected, matching stock.
  property var pendingAudioDevice: null
  property int audioAttempts: 0
  function bluetoothAudioSink(d) {
    var nodes = Pipewire.nodes ? Pipewire.nodes.values : []
    for (var i = 0; i < nodes.length; i++)
      if (BtModel.bluetoothSinkMatchesDevice(nodes[i], d)) return nodes[i]
    return null
  }
  function scheduleAudioOutputSwitch(d) {
    pendingAudioDevice = d ? { address: d.address || "", name: d.name || "", deviceName: d.deviceName || "" } : null
    audioAttempts = 0
    if (pendingAudioDevice) audioSwitchTimer.restart()
  }
  function switchPendingAudioOutput() {
    if (!pendingAudioDevice) return
    var sink = bluetoothAudioSink(pendingAudioDevice)
    if (sink) {
      Pipewire.preferredDefaultAudioSink = sink
      Quickshell.execDetached(["omarchy-audio-output-set-default", String(sink.id), String(sink.name)])
      pendingAudioDevice = null
      audioSwitchTimer.stop()
      return
    }
    audioAttempts += 1
    if (audioAttempts >= 8) { pendingAudioDevice = null; return }
    audioSwitchTimer.restart()
  }
  Timer {
    id: audioSwitchTimer
    interval: 500
    onTriggered: s.switchPendingAudioOutput()
  }
}
