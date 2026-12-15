import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// Display state: every monitor, its layout position, brightness, and the
// actions that rearrange them.
//
// Since 0.6.0 Omarchy owns what is KEPT: mode, scale, rotation and position are
// changed through Omarchy 4.6's own helpers (omarchy-hyprland-monitor-
// resolution / -scaling / -layout / -internal-mirror), the same ones its
// monitor panel runs. They apply the change live, move neighbours so nothing
// overlaps, and save it per physical monitor with omarchy-hyprland-monitor-
// persist (~/.local/state/omarchy/monitors/settings), which Omarchy re-applies
// on every config load and whenever the monitor arrives. This section no longer
// writes ~/.config/omacentral/monitors.{json,lua}.
//
// Hyprland positions are in SCALED logical pixels, so a 3840x2160 panel at
// scale 2 occupies 1920x1080 in the layout. Every calculation here uses
// logical size; the physical size is only ever displayed.
Item {
  id: s

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // [{ name, description, w, h, x, y, scale, rate, disabled, mirrorOf, focused }]
  // New fields are appended by the code that reads them; the preview only
  // ever needs the ones above.
  property var monitors: []

  property int brightness: 0
  property bool brightnessAvailable: false
  property string brightnessMonitor: ""
  property string brightnessProbeName: ""
  property string pendingBrightnessProbe: ""
  property string actionError: ""
  property int pendingBrightnessValue: -1
  property string pendingBrightnessName: ""

  readonly property bool active: true
  readonly property string label: strings.t("display.display")
  readonly property string icon: "󰍹"

  readonly property var enabledMonitors: {
    var out = []
    for (var i = 0; i < monitors.length; i++)
      if (!monitors[i].disabled) out.push(monitors[i])
    return out
  }

  // Mirrored outputs are enabled but sit on top of another monitor, so they
  // are not part of the extended desktop and must not be drawn in the layout
  // preview (they would overlap their target exactly).
  readonly property var layoutMonitors: {
    var out = []
    for (var i = 0; i < monitors.length; i++)
      if (!monitors[i].disabled && monitors[i].mirrorOf === "none") out.push(monitors[i])
    return out
  }

  readonly property var focusedMonitor: {
    for (var i = 0; i < monitors.length; i++)
      if (monitors[i].focused) return monitors[i]
    return enabledMonitors.length ? enabledMonitors[0] : null
  }

  readonly property string detail: {
    if (!focusedMonitor) return ""
    var parts = []
    if (enabledMonitors.length > 1) parts.push(enabledMonitors.length + " displays")
    parts.push(Math.round(focusedMonitor.rate) + " Hz")
    return parts.join(" · ")
  }

  function byName(name) {
    for (var i = 0; i < monitors.length; i++)
      if (monitors[i].name === name) return monitors[i]
    return null
  }

  function logicalW(m) { return m && m.scale > 0 ? Math.round(m.w / m.scale) : 0 }
  function logicalH(m) { return m && m.scale > 0 ? Math.round(m.h / m.scale) : 0 }

  function modeString(m) {
    return m.w + "x" + m.h + "@" + Math.round(m.rate)
  }

  function currentMode(m) {
    return m ? modeString(m) : ""
  }

  // The internal panel is the one with a backlight. brightnessctl addresses
  // that panel only; an external display has no backlight here.
  function isInternal(name) {
    return /^(eDP|LVDS|DSI)/.test(String(name))
  }
  function hasBrightness(name) {
    return brightnessAvailable && isInternal(name)
  }

  function rateLabel(rate) {
    var r = Math.round(Number(rate) * 100) / 100
    return (Math.abs(r - Math.round(r)) < 0.005 ? String(Math.round(r)) : r.toFixed(2)) + " Hz"
  }

  function modeRateLabel(mode) {
    var p = String(mode).match(/@([0-9.]+)/)
    return p ? rateLabel(Number(p[1])) : ""
  }

  // Refresh rates the panel advertises at its CURRENT resolution. The mode in
  // use is included even when the panel does not advertise it (the XPS 13
  // accepts a custom 60 Hz mode that is absent from availableModes).
  function gcd(a, b) {
    while (b) { var t = a % b; a = b; b = t }
    return a
  }

  // Hyprland only accepts scales where the mode divides into whole logical
  // pixels (1/120 steps), the same rule as omarchy-hyprland-monitor-scaling.
  function cleanScale(scale, w, h) {
    var g = gcd(w * 120, h * 120)
    var k = Math.round(Number(scale) * 120)
    if (k > g) k = g
    while (g % k !== 0) k++
    return k / 120
  }

  function scaleLabel(scale) {
    var s = Math.round(Number(scale) * 100) / 100
    return (Math.abs(s - Math.round(s)) < 0.005 ? String(Math.round(s)) : String(s)) + "×"
  }

  function scaleOptions(w, h) {
    var presets = [1, 1.25, 1.6, 2, 3, 4]
    var out = []
    var seen = {}
    for (var i = 0; i < presets.length; i++) {
      var c = cleanScale(presets[i], w, h)
      var key = String(Math.round(c * 10000))
      if (seen[key]) continue
      seen[key] = true
      out.push({ value: c, label: scaleLabel(c) })
    }
    return out
  }

  function aspectLabel(w, h) {
    var r = w / h
    var known = [[16 / 9, "16:9"], [16 / 10, "16:10"], [3 / 2, "3:2"],
                 [21 / 9, "21:9"], [32 / 9, "32:9"], [4 / 3, "4:3"], [5 / 4, "5:4"]]
    var best = null
    var bestD = 0.02
    for (var i = 0; i < known.length; i++) {
      var d = Math.abs(r - known[i][0])
      if (d < bestD) { bestD = d; best = known[i][1] }
    }
    return best
  }

  // Resolutions the panel advertises, grouped and labelled by common aspect
  // ratio. Small legacy modes are dropped; the current resolution is always
  // present even if it matches nothing. `mode` is the highest-rate mode at
  // that resolution, used when the user picks it.
  // Common sizes per shape (16:10, 16:9, 3:2, 4:3), offered below a built-in
  // panel's native resolution. See resolutionsFor.
  readonly property var scaledSizes: [
    [2880, 1800], [2560, 1600], [1920, 1200], [1680, 1050], [1440, 900], [1280, 800],
    [3200, 1800], [2560, 1440], [1920, 1080], [1600, 900], [1366, 768], [1280, 720],
    [2880, 1920], [2256, 1504], [1920, 1280], [1500, 1000],
    [2048, 1536], [1600, 1200], [1400, 1050], [1024, 768]
  ]

  function resolutionsFor(name) {
    var m = byName(name)
    if (!m) return []
    var map = {}
    for (var i = 0; i < m.modes.length; i++) {
      var p = String(m.modes[i]).match(/^([0-9]+)x([0-9]+)@([0-9.]+)Hz$/)
      if (!p) continue
      var w = Number(p[1]), h = Number(p[2]), rate = Number(p[3])
      var key = w + "x" + h
      if (!map[key]) map[key] = { w: w, h: h, maxRate: 0, mode: "" }
      if (rate > map[key].maxRate) {
        map[key].maxRate = rate
        map[key].mode = w + "x" + h + "@" + p[3]
      }
    }
    var cur = m.w + "x" + m.h
    if (!map[cur]) map[cur] = { w: m.w, h: m.h, maxRate: Number(m.rate), mode: currentMode(m) }
    // Resolutions the kernel has but Hyprland was never given (a partial EDID
    // at connect, see kernelModes). sysfs carries no rates, so these are
    // offered at 60 Hz, the rate every EDID resolution is in practice listed
    // at; Hyprland builds the mode itself and falls back if the link refuses.
    var km = kernelModes[name] || []
    for (var j = 0; j < km.length; j++) {
      var kk = km[j].w + "x" + km[j].h
      if (!map[kk]) map[kk] = { w: km[j].w, h: km[j].h, maxRate: 60, mode: kk + "@60" }
    }
    // A built-in panel's EDID usually lists ONLY its native mode, yet the GPU's
    // scaler (panel fitter) drives smaller ones fine: on the XPS 13 (xe)
    // 1920x1200@120 and 1680x1050@60 both applied as asked (2026-12-14). Offer
    // the standard sizes of the same shape below native, as Windows does,
    // marked scaled. They are not advertised, so setMode applies them with a
    // live rule and saves them with omarchy-hyprland-monitor-persist.
    if (isInternal(m.name)) {
      var native = null
      for (var nk in map)
        if (!native || map[nk].w * map[nk].h > native.w * native.h) native = map[nk]
      if (native) {
        var nAspect = native.w / native.h
        for (var si = 0; si < scaledSizes.length; si++) {
          var sw = scaledSizes[si][0], sh = scaledSizes[si][1]
          var sk = sw + "x" + sh
          if (map[sk] || sw >= native.w || sh >= native.h || sh < 720) continue
          if (Math.abs(sw / sh - nAspect) > 0.01) continue
          map[sk] = { w: sw, h: sh, maxRate: native.maxRate, scaled: true,
                      mode: sk + "@" + String(native.mode).split("@")[1] }
        }
      }
    }
    var out = []
    for (var k in map) {
      var e = map[k]
      var asp = aspectLabel(e.w, e.h)
      var isCurrent = e.w === m.w && e.h === m.h
      if (!isCurrent && (e.h < 720 || asp === null)) continue
      out.push({
        w: e.w, h: e.h, mode: e.mode, maxRate: e.maxRate, aspect: asp, scaled: !!e.scaled,
        label: e.w + "×" + e.h + (asp ? " · " + asp : "") + (e.scaled ? " · scaled" : "")
      })
    }
    out.sort(function(a, b) { return b.w * b.h - a.w * a.h })
    return out
  }

  function ratesFor(name, wantW, wantH) {
    var m = byName(name)
    if (!m) return []
    var out = []
    var seen = {}
    var tw = (wantW !== undefined && wantW > 0) ? wantW : m.w
    var th = (wantH !== undefined && wantH > 0) ? wantH : m.h
    var res = tw + "x" + th
    var isNative = (tw === m.w && th === m.h)
    for (var i = 0; i < m.modes.length; i++) {
      var ms = String(m.modes[i])
      var p = ms.match(/^([0-9]+)x([0-9]+)@([0-9.]+)Hz$/)
      if (!p) continue
      if (p[1] + "x" + p[2] !== res) continue
      var rate = Number(p[3])
      var key = rate.toFixed(2)
      if (seen[key]) continue
      seen[key] = true
      // hyprctl reports "WxH@RHz" but hl.monitor wants "WxH@R". Passing the
      // Hz form back is silently rejected.
      out.push({ mode: p[1] + "x" + p[2] + "@" + p[3], rate: rate,
                 label: rateLabel(rate) })
    }
    var ck = Number(m.rate).toFixed(2)
    if (isNative && !seen[ck]) {
      seen[ck] = true
      out.push({ mode: currentMode(m), rate: Number(m.rate), label: rateLabel(m.rate) })
    }
    // The XPS 13 panel advertises only 120 Hz but accepts its native
    // 2560x1600@60 mode. Without this fallback the 120/60 choice is invisible.
    // The seen check must include the current-mode entry above, or a live
    // 60 Hz rate would be listed twice.
    if (isNative && isInternal(m.name) && !seen["60.00"]) {
      seen["60.00"] = true
      out.push({ mode: res + "@60", rate: 60, label: rateLabel(60) })
    }
    out.sort(function(a, b) { return a.rate - b.rate })
    return out
  }

  // ---------------------------------------------------------------- actions

  // Changes that are KEPT go through Omarchy's helpers, one at a time and in
  // order, like its monitor panel's action queue: each reads `hyprctl monitors`
  // afresh, so a second change must not start before the first has landed.
  // State is re-read after each, never assumed, so a refused change shows up
  // as "nothing moved" plus the helper's own message.
  property var queuedActions: []

  function runAction(command) {
    actionError = ""
    if (actionProc.running) {
      queuedActions = queuedActions.concat([command])
      return
    }
    actionProc.command = command
    actionProc.running = true
  }

  Process {
    id: actionProc
    stderr: StdioCollector { id: actionErr; waitForEnd: true }
    onExited: function(code) {
      if (code !== 0)
        s.actionError = String(actionErr.text || "").trim().split("\n").pop()
          || ("Display change failed (" + code + ")")
      if (s.queuedActions.length > 0) {
        var next = s.queuedActions[0]
        s.queuedActions = s.queuedActions.slice(1)
        actionProc.command = next
        actionProc.running = true
        return
      }
      settleTimer.restart()
    }
  }

  // A live-only change (one Omarchy has no saved form for). Fire and forget,
  // re-read after the settle delay.
  function applyLua(script) {
    actionError = ""
    Quickshell.execDetached(["hyprctl", "eval", script])
    settleTimer.restart()
  }

  // "WxH@R" from availableModes ("WxH@RHz"), or "" when the monitor does not
  // advertise it. Omarchy's resolution helper only takes advertised modes.
  function advertised(m, mode) {
    var p = String(mode).match(/^([0-9]+)x([0-9]+)(?:@([0-9.]+))?$/)
    if (!m || !p) return false
    for (var i = 0; i < m.modes.length; i++) {
      var q = String(m.modes[i]).match(/^([0-9]+)x([0-9]+)@([0-9.]+)Hz$/)
      if (!q || q[1] !== p[1] || q[2] !== p[2]) continue
      if (p[3] === undefined || Math.abs(Number(q[3]) - Number(p[3])) < 0.01) return true
    }
    return false
  }

  // Mode (resolution and rate). An advertised mode goes through
  // omarchy-hyprland-monitor-resolution, which resizes in the same step as its
  // neighbours close up and saves it. A mode the monitor does not advertise
  // (the XPS 13 panel's 60 Hz, or a kernel resolution a dock hid from
  // Hyprland) is applied with one live rule, then saved with
  // omarchy-hyprland-monitor-persist so Omarchy keeps it too.
  function setMode(name, mode) {
    var m = byName(name)
    if (!m || !mode || String(mode) === modeString(m)) return
    var md = String(mode)
    if (advertised(m, md)) {
      runAction(["omarchy-hyprland-monitor-resolution", "--monitor", name, md])
      return
    }
    if (!/^[0-9]+x[0-9]+@[0-9.]+$/.test(md) || !/^[A-Za-z0-9._-]+$/.test(name)) return
    var p = md.match(/^([0-9]+)x([0-9]+)/)
    var sc = cleanScale(m.scale, Number(p[1]), Number(p[2]))
    runAction(["hyprctl", "eval", 'hl.monitor({ output = "' + name + '", mode = "' + md
      + '", position = "' + m.x + "x" + m.y + '", scale = ' + sc + ' })'])
    runAction(["omarchy-hyprland-monitor-persist", name, String(sc), md])
  }

  function setScale(name, scale) {
    var m = byName(name)
    if (!m || !(Number(scale) > 0) || Math.abs(Number(scale) - m.scale) < 0.001) return
    runAction(["omarchy-hyprland-monitor-scaling", "--monitor", name, String(scale)])
  }

  // Kept for the page: a mode and/or scale change at the monitor's place. The
  // position argument is ignored; Omarchy's helpers keep the monitor's corner
  // and move its neighbours.
  function applyArrangement(name, x, y, mode, scale) {
    if (mode !== undefined && String(mode) !== "") setMode(name, mode)
    if (scale !== undefined) setScale(name, scale)
  }

  // A whole arrangement (logical pixels): staged modes first, then every
  // position in one omarchy-hyprland-monitor-layout, which applies them in one
  // eval (no half-moved step) and saves each monitor's position.
  function applyLayout(entries) {
    if (!entries || entries.length === 0) return
    var args = ["omarchy-hyprland-monitor-layout"]
    for (var i = 0; i < entries.length; i++) {
      var e = entries[i]
      var m = byName(e.name)
      if (!m) continue
      if (e.mode && String(e.mode) !== modeString(m)) setMode(e.name, e.mode)
      args.push(e.name + "=" + Math.round(e.x) + "x" + Math.round(e.y))
    }
    if (args.length > 1) runAction(args)
  }

  function moveTo(name, x, y) { applyLayout([{ name: name, x: x, y: y }]) }

  // Mirroring that Omarchy keeps is one shape: every external showing the
  // built-in panel (omarchy-hyprland-monitor-internal-mirror, a toggle). Any
  // other pair (two externals on a desktop) is mirrored live only, as before.
  readonly property string internalName: {
    for (var i = 0; i < monitors.length; i++)
      if (isInternal(monitors[i].name)) return monitors[i].name
    return ""
  }

  function mirrorTo(name, target) {
    if (isInternal(target) && !isInternal(name)) {
      runAction(["omarchy-hyprland-monitor-internal-mirror", "on"])
      return
    }
    applyLua('hl.monitor({ output = "' + name + '", mirror = "' + target + '" })')
  }

  function unmirror(name) {
    var m = byName(name)
    if (!m) return
    if (internalName !== "" && m.mirrorOf === internalName) {
      runAction(["omarchy-hyprland-monitor-internal-mirror", "off"])
      return
    }
    applyLua('hl.monitor({ output = "' + name + '", mirror = "", mode = "'
      + modeString(m) + '", position = "auto-right", scale = ' + m.scale + ' })')
  }

  // Live only: Omarchy keeps no "off" per monitor, and a panel switched off
  // once must not come back off after a reload (clamshell has its own toggle).
  function setDisabled(name, off) {
    var m = byName(name)
    if (off) {
      if (enabledMonitors.length <= 1) {
        actionError = "Keep at least one display enabled"
        return
      }
      applyLua('hl.monitor({ output = "' + name + '", disabled = true })')
      return
    }
    // A disabled output has no usable mode, so bring it back explicitly
    // rather than trusting whatever Hyprland remembers. Omarchy's saved
    // settings for it apply again on the next config load.
    applyLua('hl.monitor({ output = "' + name + '", disabled = false, mode = "preferred"'
      + ', position = "auto-right", scale = ' + (m && m.scale > 0 ? m.scale : 1)
      + ', mirror = "" })')
  }

  // ---------------------------------------------------------------- reading

  Process {
    id: monitorProbe
    command: ["hyprctl", "monitors", "all", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var raw = JSON.parse(text || "[]")
          var out = []
          for (var i = 0; i < raw.length; i++) {
            var m = raw[i]
            out.push({
              id: Number(m.id || 0),
              name: String(m.name || ""),
              description: String(m.description || ""),
              w: Number(m.width || 0),
              h: Number(m.height || 0),
              x: Number(m.x || 0),
              y: Number(m.y || 0),
              scale: Number(m.scale || 1),
              rate: Number(m.refreshRate || 0),
              modes: (m.availableModes && m.availableModes.length)
                ? m.availableModes.slice() : [],
              activeWorkspaceId: Number((m.activeWorkspace && m.activeWorkspace.id) || 0),
              disabled: m.disabled === true,
              // Hyprland reports the mirror target as a monitor *id*, not a
              // name ("none" when not mirrored). Resolve it below, once every
              // monitor is known.
              mirrorId: Number(m.mirrorOf || 0),
              mirrorOf: "none",
              focused: m.focused === true
            })
          }
          for (var j = 0; j < out.length; j++) {
            if (out[j].mirrorId <= 0) continue
            for (var k = 0; k < out.length; k++) {
              if (out[k].id === out[j].mirrorId) {
                out[j].mirrorOf = out[k].name
                break
              }
            }
          }
          s.monitors = out
        } catch (e) {
        }
      }
    }
  }

  Process {
    id: brightnessProbe
    command: ["true"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (s.brightnessProbeName !== s.brightnessMonitor) return
        var raw = String(text || "").trim()
        var pct = parseInt(raw, 10)
        if (raw === "" || raw === "unavailable" || isNaN(pct)) {
          s.brightnessAvailable = false
          s.brightness = 0
        } else {
          s.brightnessAvailable = true
          s.brightness = Math.max(0, Math.min(100, pct))
        }
      }
    }
    onExited: {
      if (s.pendingBrightnessProbe !== "" && s.pendingBrightnessProbe !== s.brightnessProbeName) {
        var next = s.pendingBrightnessProbe
        s.pendingBrightnessProbe = ""
        s.startBrightnessProbe(next)
      }
    }
  }

  function startBrightnessProbe(name) {
    s.brightnessMonitor = name
    s.brightnessProbeName = name
    s.brightnessAvailable = false
    brightnessProbe.command = ["omarchy-brightness-display", "--monitor", name]
    brightnessProbe.running = true
  }

  function probeBrightness(name) {
    if (!name) {
      s.brightnessMonitor = ""
      s.brightnessAvailable = false
      return
    }
    if (brightnessProbe.running) {
      s.pendingBrightnessProbe = name
      return
    }
    s.startBrightnessProbe(name)
  }

  Process {
    id: brightnessSetter
    command: ["true"]
    onExited: {
      if (s.pendingBrightnessValue < 0) return
      var value = s.pendingBrightnessValue
      var name = s.pendingBrightnessName
      s.pendingBrightnessValue = -1
      s.pendingBrightnessName = ""
      if (name !== s.brightnessMonitor) return
      s.brightnessSetter.command = ["omarchy-brightness-display", "--no-osd",
        "--monitor", name, value + "%"]
      s.brightnessSetter.running = true
    }
  }

  function setBrightness(pct) {
    var value = Math.max(1, Math.min(100, Math.round(Number(pct))))
    s.brightness = value
    if (s.brightnessMonitor === "") return
    if (brightnessSetter.running) {
      // Latest value wins while the helper is running; never drop the end of a
      // fast slider drag and leave hardware on an earlier step.
      s.pendingBrightnessValue = value
      s.pendingBrightnessName = s.brightnessMonitor
      return
    }
    brightnessSetter.command = ["omarchy-brightness-display", "--no-osd",
      "--monitor", s.brightnessMonitor, value + "%"]
    brightnessSetter.running = true
  }

  // ------------------------------------------------------------ kernel modes
  //
  // Hyprland reads a monitor's modes once, at connect. A dock that hands over a
  // partial EDID first leaves it with a short list (the XG27UCG offered 1440p
  // through an OWC Thunderbolt 3 dock while the kernel later had 4K), and a
  // config reload does not re-read it. The kernel's list is world-readable in
  // sysfs, so the resolution picker offers what the kernel has too. Read only:
  // forcing a re-probe needs root and is not this plugin's business.
  property var kernelModes: ({})

  Process {
    id: kernelModesProbe
    command: ["sh", "-c",
      'for c in /sys/class/drm/card*-*; do [ "$(cat "$c/status" 2>/dev/null)" = connected ] || continue; '
      + 'n=${c##*/}; n=${n#card*-}; sort -u "$c/modes" 2>/dev/null | sed "s/^/$n /"; done']
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var out = {}
        var lines = String(text || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
          var p = lines[i].match(/^(\S+) ([0-9]+)x([0-9]+)/)
          if (!p) continue
          if (!out[p[1]]) out[p[1]] = []
          out[p[1]].push({ w: Number(p[2]), h: Number(p[3]) })
        }
        s.kernelModes = out
      }
    }
  }

  // ------------------------------------------------------------- re-detect
  //
  // A software unplug and replug of one external monitor, so Hyprland reads its
  // modes afresh (see kernelModes). It needs root, so it goes through pkexec and
  // the polkit agent prompts. The helper and its polkit action are installed
  // once by scripts/install-redetect.sh; until then the button is hidden.
  // Omarchy's saved settings bring the monitor back as it was: its
  // monitor-settings.lua re-applies them on monitor.added.
  readonly property string redetectHelper: "/usr/local/libexec/omarchy-display-redetect"
  property bool redetectAvailable: false
  property string redetecting: ""
  property string redetectError: ""

  Process {
    id: redetectProbe
    command: ["sh", "-c", 'test -x "$1" && test -f /usr/share/polkit-1/actions/com.mutex-solutions.display.redetect.policy',
              "_", s.redetectHelper]
    onExited: function(code) { s.redetectAvailable = (code === 0) }
  }

  Process {
    id: redetectRunner
    command: ["true"]
    stderr: StdioCollector { id: redetectStderr; waitForEnd: true }
    onExited: function(code) {
      // 126: the prompt was dismissed; 127: not authorised. Neither is an error
      // worth a red line, the user chose it.
      if (code === 0 || code === 126) s.redetectError = ""
      else if (code === 127) s.redetectError = "Not authorised to re-detect"
      else s.redetectError = (String(redetectStderr.text || "").trim()
                              || ("Re-detect failed (" + code + ")"))
      s.redetecting = ""
      settleTimer.restart()
    }
  }

  function canRedetect(m) {
    return redetectAvailable && !!m && !m.disabled && !isInternal(m.name)
  }

  function redetect(name) {
    if (redetectRunner.running || !name || isInternal(name)) return
    redetectError = ""
    redetecting = name
    redetectRunner.command = ["pkexec", redetectHelper, name]
    redetectRunner.running = true
  }

  // ---------------------------------------------------------------- polling

  function refresh() {
    if (!monitorProbe.running) monitorProbe.running = true
    if (!kernelModesProbe.running) kernelModesProbe.running = true
  }

  // After an action, wait for the compositor to settle, then re-read.
  Timer {
    id: settleTimer
    interval: 700
    onTriggered: s.refresh()
  }

  Timer {
    interval: 3000
    running: true
    repeat: true
    onTriggered: s.refresh()
  }

  Component.onCompleted: {
    redetectProbe.running = true
    refresh()
  }
}
