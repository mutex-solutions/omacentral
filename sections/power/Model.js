.pragma library

// Pure Power logic, tested under node (tests/model.test.js); nothing here
// touches the system. Two inputs:
//   - the battery: what Omarchy's `omarchy-battery-status --shell` prints (key
//     TAB value), the reading Omarchy's power panel uses; empty on a desktop
//   - everything else: scripts/power-read's JSON (profiles, CPU, GPUs,
//     temperatures, fans)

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

// ---- power-read ---------------------------------------------------------------

function parsePower(raw) {
  try {
    var p = JSON.parse(String(raw || ""))
    return p && typeof p === "object" && Array.isArray(p.profiles) ? p : null
  } catch (e) { return null }
}

var PROFILE_ORDER = ["power-saver", "balanced", "performance"]

function profileLabel(name) {
  if (name === "power-saver") return "Power saver"
  if (name === "balanced") return "Balanced"
  if (name === "performance") return "Performance"
  var v = String(name || "")
  return v ? v.charAt(0).toUpperCase() + v.slice(1) : "—"
}

// Short, for a row of three buttons.
function profileShort(name) { return name === "power-saver" ? "Saver" : profileLabel(name) }

// Omarchy's power panel glyphs.
function profileIcon(name) {
  if (name === "power-saver") return "󰌪"
  if (name === "balanced") return "󰊚"
  if (name === "performance") return "󰓅"
  return "󰚥"
}

// The profiles this machine offers, saver to performance.
function profiles(p) {
  if (!p) return []
  var have = p.profiles.map(function(x) { return x.name })
  var out = PROFILE_ORDER.filter(function(n) { return have.indexOf(n) >= 0 })
  return out.concat(have.filter(function(n) { return out.indexOf(n) < 0 }))
}

// "ac" or "battery": the power source the active profile belongs to.
function source(p) { return p && p.onBattery ? "battery" : "ac" }

// What Omarchy applies for a source when nothing is saved
// (omarchy-powerprofiles-set): performance on AC where offered, else balanced.
function omarchyDefault(p, src) {
  return src === "ac" && profiles(p).indexOf("performance") >= 0 ? "performance" : "balanced"
}

// The profile a source gets: the saved one, else Omarchy's default.
function chosen(p, src) {
  var saved = p && p.saved ? p.saved[src] : null
  return saved && profiles(p).indexOf(saved) >= 0 ? saved : omarchyDefault(p, src)
}

function saved(p, src) { return !!(p && p.saved && p.saved[src] && profiles(p).indexOf(p.saved[src]) >= 0) }

// The active profile differs from what Omarchy would apply for this source:
// someone ran powerprofilesctl, or another tool changed it.
function drifted(p) { return !!p && !!p.active && p.active !== chosen(p, source(p)) }

// A tap on the tile: the next profile, for the source in use, wrapping.
function nextProfile(p) {
  var list = profiles(p)
  if (list.length === 0) return ""
  var i = list.indexOf(p.active)
  return list[(i + 1) % list.length]
}

// ---- GPUs ------------------------------------------------------------------------

function gpuVendor(g) {
  if (!g) return ""
  if (g.driver === "nvidia") return "nvidia"
  if (g.driver === "amdgpu") return "amd"
  if (g.driver === "i915" || g.driver === "xe") return "intel"
  return ""
}

// The clock saver locks an NVIDIA GPU to: 60% of its maximum (the helper does
// the same sum), or -1 when the driver has not said.
function nvidiaSaverClock(g) {
  var m = Number(g && g.maxClockMHz)
  return isFinite(m) && m > 0 ? Math.floor(m * 60 / 100) : -1
}

// The modes worth offering for a GPU. An asleep or unread NVIDIA card offers
// none (reading it would wake it); Performance only where the card allows a
// power limit above its default; AMD has no Performance (its "high" pins the
// clock at idle); Intel has no mode to set.
function gpuModes(g) {
  switch (gpuVendor(g)) {
    case "nvidia":
      if (g.asleep || !(Number(g.maxClockMHz) > 0)) return []
      var out = ["saver", "balanced"]
      if (Number(g.maxLimitW) > Number(g.defaultLimitW)) out.push("performance")
      return out
    case "amd":
      return g.level ? ["saver", "balanced"] : []
  }
  return []
}

function modeLabel(m) {
  if (m === "saver") return "Saver"
  if (m === "balanced") return "Balanced"
  if (m === "performance") return "Performance"
  return "—"
}

function round(n) { return Math.round(Number(n)) }

// One line of readings: "13 W · 47° · fan 40% · 487 MHz".
function gpuReadings(g) {
  if (!g) return ""
  if (g.asleep) return "Asleep · not woken to read it"
  var parts = []
  if (isFinite(Number(g.powerW)) && g.powerW !== null) parts.push(round(g.powerW) + " W")
  if (isFinite(Number(g.tempC)) && g.tempC !== null) parts.push(round(g.tempC) + "°")
  if (isFinite(Number(g.fanPct)) && g.fanPct !== null) parts.push("fan " + round(g.fanPct) + "%")
  if (isFinite(Number(g.clockMHz)) && g.clockMHz !== null) parts.push(round(g.clockMHz) + " MHz")
  return parts.join(" · ")
}

// What the chosen mode does, honestly: GPU modes change nothing at idle.
function gpuNote(g) {
  var v = gpuVendor(g)
  var m = g ? g.mode : ""
  if (v === "nvidia") {
    if (m === "saver") {
      var c = nvidiaSaverClock(g)
      return "Graphics clock capped at " + (c > 0 ? c + " MHz" : "60%") +
        (g.minLimitW ? ", power at " + round(g.minLimitW) + " W" : "") +
        ". Cooler and quieter under load; idle is the same."
    }
    if (m === "performance")
      return "Power limit at the card's maximum" + (g.maxLimitW ? " (" + round(g.maxLimitW) + " W)" : "") + "."
    return "The driver's own clocks and power limit" + (g.defaultLimitW ? " (" + round(g.defaultLimitW) + " W)" : "") + "."
  }
  if (v === "amd") {
    if (m === "saver") return "Held at its lowest clock. Saves a few watts under graphics load; idle is the same."
    return "The driver picks the clock."
  }
  return ""
}

// Worth a row: something to set, or something to read.
function gpuShown(g) { return gpuModes(g).length > 0 || gpuReadings(g) !== "" }

function gpuTitle(g) {
  if (!g) return ""
  var n = String(g.name || "GPU")
  return g.integrated ? n + " (integrated)" : n
}

// ---- temperatures and fans ----------------------------------------------------------

// Rows for the readings grid: CPU first, then each GPU, then drives.
function tempRows(p) {
  if (!p) return []
  var rows = []
  if (p.cpu && p.cpu.tempC !== null && p.cpu.tempC !== undefined)
    rows.push({ label: "CPU", value: round(p.cpu.tempC) + "°" })
  var gs = p.gpus || []
  for (var i = 0; i < gs.length; i++) {
    if (gs[i].tempC === null || gs[i].tempC === undefined || gs[i].asleep) continue
    rows.push({ label: shortGpu(gs[i]), value: round(gs[i].tempC) + "°" })
  }
  var ts = p.temps || []
  var ssd = ts.filter(function(t) { return t.kind === "ssd" })
  for (var j = 0; j < ts.length; j++)
    rows.push({ label: ts[j].kind === "ssd" ? (ssd.length > 1 ? "SSD " + (ssd.indexOf(ts[j]) + 1) : "SSD") : ts[j].label,
                value: round(ts[j].c) + "°" })
  return rows
}

function shortGpu(g) {
  var v = gpuVendor(g)
  if (g.integrated) return "iGPU"
  return v === "nvidia" ? "NVIDIA" : v === "amd" ? "AMD GPU" : "GPU"
}

function fanRows(p) {
  if (!p) return []
  var rows = (p.fans || []).map(function(f) {
    return { label: f.label, value: f.rpm > 0 ? f.rpm + " rpm" : "stopped" }
  })
  var gs = p.gpus || []
  for (var i = 0; i < gs.length; i++)
    if (!gs[i].asleep && gs[i].fanPct !== null && gs[i].fanPct !== undefined)
      rows.push({ label: shortGpu(gs[i]) + " fan", value: round(gs[i].fanPct) + "%" })
  return rows
}

// Said under the fans when Linux can read none of the machine's own.
function fanNote(p) {
  if (!p) return ""
  if ((p.fans || []).length > 0) {
    var pwm = p.fans.some(function(f) { return f.pwm })
    if (p.coolercontrol) return ""
    return pwm ? "Linux can drive these fans. CoolerControl sets fan curves; Deck only shows them." : ""
  }
  return "The firmware runs the system fans here; Linux cannot read or set them."
}

// ---- the tile ---------------------------------------------------------------------

// "89% · Balanced" with a battery, "Balanced · 61°" without.
function tileDetail(p, info) {
  var prof = p && p.active ? profileLabel(p.active) : ""
  if (present(info)) return [pct(info.percentage) + "%", prof].filter(Boolean).join(" · ")
  var t = p && p.cpu && p.cpu.tempC !== null && p.cpu.tempC !== undefined ? round(p.cpu.tempC) + "°" : ""
  return [prof, t].filter(Boolean).join(" · ") || "—"
}

// Laptop: the battery glyph (charging or level). Desktop: the profile's.
function tileIcon(p, info) {
  if (present(info)) return icon(pct(info.percentage), charging(info))
  return profileIcon(p ? p.active : "")
}
