.pragma library

// Pure battery logic, tested under node (tests/model.test.js). The input is
// what Omarchy's own `omarchy-battery-status --shell` prints (key TAB value),
// the same reading Omarchy's power panel uses; nothing here touches the system.

var ICONS = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
var CHARGING = "󰂄"

function parse(raw) {
  var out = {}
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var t = lines[i].indexOf("\t")
    if (t > 0) out[lines[i].substring(0, t)] = lines[i].substring(t + 1).trim()
  }
  return out
}

function num(v) {
  var n = Number(v)
  return isFinite(n) && String(v).trim() !== "" ? n : -1
}

// "43%" -> 43, "" -> -1
function pct(v) { return num(String(v === undefined ? "" : v).replace("%", "")) }

// omarchy-battery-status prints nothing at all without a battery.
function present(info) { return !!info && info.percentage !== undefined }

function icon(capacity, charging) {
  if (charging) return CHARGING
  var c = Math.max(0, Math.min(100, capacity))
  return ICONS[Math.round(c / 10)]
}

// Omarchy's limit_state: on | off | once | mixed, or "unsupported" here when
// the machine has no charge limit at all.
function limitState(info) {
  if (!info || info.limit_supported !== "1") return "unsupported"
  return info.limit_state || "off"
}

function limitOn(info) {
  var s = limitState(info)
  return s === "on" || s === "mixed"
}

// "firmware": the limit is a switch with no number (UPower settings mask 4).
function firmwareLimit(info) { return !!info && info.limit_mode === "firmware" }

// The cap Omarchy applies when the limit is on (80 by default), or -1.
function cap(info) {
  if (!info || firmwareLimit(info)) return -1
  var n = num(info.limit_end)
  return n > 0 && n < 100 ? n : -1
}

// The value Omarchy's panel prints next to "Charge limit".
function limitText(info) {
  switch (limitState(info)) {
    case "unsupported": return "—"
    case "once": return "Off until full"
    case "off": return "None"
  }
  if (info.threshold) return info.threshold
  return cap(info) > 0 ? cap(info) + "%" : "On"
}

// One word for what the battery is doing, Omarchy-style.
function stateText(info) {
  switch (String((info && info.state) || "")) {
    case "holding": return "Holding"
    case "charging": return "Charging"
    case "discharging": return "Discharging"
    case "fully-charged": return "Full"
    case "pending-charge": return "Not charging"
    case "pending-discharge": return "Not discharging"
    case "empty": return "Empty"
  }
  return "—"
}

function charging(info) { return !!info && info.state === "charging" }

// The tile's line: "89% · limit 80%".
function detail(info) {
  if (!present(info)) return "No battery"
  var head = pct(info.percentage) + "%"
  switch (limitState(info)) {
    case "unsupported": return head
    case "once": return head + " · to 100% once"
    case "off": return head + " · no limit"
  }
  return head + (cap(info) > 0 ? " · limit " + cap(info) + "%" : " · limit on")
}

// What `omarchy-battery-limit` is asked to do. A tap turns the limit on or
// off; "once" while topping up means cancel, back to on (as Omarchy's panel).
function tapAction(info) { return limitOn(info) || limitState(info) === "once" ? "off" : "on" }
function onceAction(info) { return limitState(info) === "once" ? "on" : "once" }
