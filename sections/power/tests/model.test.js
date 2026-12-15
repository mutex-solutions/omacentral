// node tests/model.test.js
const fs = require("fs"), path = require("path"), assert = require("assert"), vm = require("vm")
const src = fs.readFileSync(path.join(__dirname, "../Model.js"), "utf8").replace(/^\.pragma library\n/, "")
const M = {}; vm.runInNewContext(src, M)
let n = 0; const t = (name, fn) => { fn(); n++ }

// Shapes as `omarchy-battery-status --shell` prints them (Omarchy 4.6.1).
const raw = (o) => Object.entries(Object.assign({
  percentage: "43%", state: "discharging", rate: "6.8W", size: "52Wh", time: "3h 20m",
  health: "100%", cycles: "20", limit_supported: "1", limit_state: "off",
  limit_mode: "threshold", limit_end: "80"
}, o)).filter(([, v]) => v !== undefined).map(([k, v]) => k + "\t" + v).join("\n") + "\n"
const info = (o) => M.parse(raw(o))

t("parse key/value lines", () => {
  const p = M.parse("percentage\t89%\nstate\tcharging\nbad line\n")
  assert.equal(p.percentage, "89%"); assert.equal(p.state, "charging"); assert.equal(p["bad line"], undefined)
})
t("numbers", () => {
  assert.equal(M.num(""), -1); assert.equal(M.num("85"), 85); assert.equal(M.num(undefined), -1)
  assert.equal(M.pct("43%"), 43); assert.equal(M.pct(""), -1); assert.equal(M.pct(undefined), -1)
})
t("no battery: the helper prints nothing", () => {
  assert.equal(M.present(M.parse("")), false)
  assert.equal(M.detail(M.parse("")), "No battery")
  assert.equal(M.limitState(M.parse("")), "unsupported")
})
t("limit states", () => {
  assert.equal(M.limitState(info({})), "off")
  assert.equal(M.limitState(info({ limit_state: "on" })), "on")
  assert.equal(M.limitState(info({ limit_state: "once" })), "once")
  assert.equal(M.limitState(info({ limit_supported: "0", limit_state: undefined })), "unsupported")
  assert.equal(M.limitOn(info({ limit_state: "mixed" })), true)
  assert.equal(M.limitOn(info({ limit_state: "once" })), false)
})
t("cap: a number only in threshold mode", () => {
  assert.equal(M.cap(info({ limit_state: "on" })), 80)
  assert.equal(M.cap(info({ limit_state: "on", limit_mode: "firmware", limit_end: undefined })), -1)
  assert.equal(M.cap(info({ limit_end: "100" })), -1)
})
t("limit text like Omarchy's panel", () => {
  assert.equal(M.limitText(info({})), "None")
  assert.equal(M.limitText(info({ limit_state: "on" })), "80%")
  assert.equal(M.limitText(info({ limit_state: "on", threshold: "75-80%" })), "75-80%")
  assert.equal(M.limitText(info({ limit_state: "on", limit_mode: "firmware", limit_end: undefined })), "On")
  assert.equal(M.limitText(info({ limit_state: "once" })), "Off until full")
  assert.equal(M.limitText(info({ limit_supported: "0" })), "—")
})
t("state words", () => {
  assert.equal(M.stateText(info({ state: "holding" })), "Holding")
  assert.equal(M.stateText(info({ state: "charging" })), "Charging")
  assert.equal(M.stateText(info({})), "Discharging")
  assert.equal(M.stateText(info({ state: "fully-charged" })), "Full")
  assert.equal(M.stateText(info({ state: "pending-charge" })), "Not charging")
  assert.equal(M.stateText(info({ state: "weird" })), "—")
})
t("tile detail", () => {
  assert.equal(M.detail(info({ limit_state: "on" })), "43% · limit 80%")
  assert.equal(M.detail(info({})), "43% · no limit")
  assert.equal(M.detail(info({ limit_state: "once" })), "43% · to 100% once")
  assert.equal(M.detail(info({ limit_state: "on", limit_mode: "firmware", limit_end: undefined })), "43% · limit on")
  assert.equal(M.detail(info({ limit_supported: "0" })), "43%")
})
t("which omarchy-battery-limit action a press asks for", () => {
  assert.equal(M.tapAction(info({})), "on")
  assert.equal(M.tapAction(info({ limit_state: "on" })), "off")
  assert.equal(M.tapAction(info({ limit_state: "once" })), "off")
  assert.equal(M.onceAction(info({ limit_state: "on" })), "once")
  assert.equal(M.onceAction(info({ limit_state: "once" })), "on")   // cancel = back to the limit
})
t("icons", () => {
  assert.equal(M.icon(89, false), M.ICONS[9]); assert.equal(M.icon(0, false), M.ICONS[0])
  assert.equal(M.icon(40, true), M.CHARGING)
  assert.equal(M.charging(info({ state: "charging" })), true)
})
t("parses this XPS's real output", () => {
  const real = "percentage\t43%\nstate\tdischarging\nrate\t6.8W\nsize\t52Wh\ntime\t3h 20m\nhealth\t100%\ncycles\t20\nlimit_supported\t1\nlimit_state\toff\nlimit_mode\tthreshold\nlimit_end\t80\n"
  const i = M.parse(real)
  assert.equal(M.present(i), true); assert.equal(M.detail(i), "43% · no limit"); assert.equal(M.tapAction(i), "on")
})

// ---- power-read ----------------------------------------------------------------
// minipc.json: this mini PC's real reading (desktop: Ryzen with a Radeon 610M
// iGPU and an RTX 5060, no system battery, no readable fans). The P1 and XPS
// shapes are written by hand from what their drivers report.
const minipc = JSON.parse(fs.readFileSync(path.join(__dirname, "fixtures/minipc.json"), "utf8"))
const clone = (o, extra) => Object.assign(JSON.parse(JSON.stringify(o)), extra || {})
const p1 = clone(minipc, {
  onBattery: true, battery: true, active: "power-saver",
  saved: { ac: "balanced", battery: "power-saver" },
  cpu: { tempC: 48, sensor: "coretemp", mhz: 900, epp: "power", packageW: null },
  gpus: [
    { addr: "0000:00:02.0", driver: "i915", name: "Arc Graphics", card: "card1", mode: "balanced", integrated: true },
    { addr: "0000:01:00.0", driver: "nvidia", name: "NVIDIA RTX 2000 Ada", card: "card0", mode: "balanced", asleep: true }
  ],
  fans: [{ label: "thinkpad fan1", rpm: 0, pwm: true }, { label: "thinkpad fan2", rpm: 2400, pwm: true }]
})
const xps = clone(minipc, {
  battery: true, saved: { ac: null, battery: null }, active: "performance",
  gpus: [{ addr: "0000:00:02.0", driver: "xe", name: "Arc Graphics 130V", card: "card0", mode: "balanced", integrated: true }],
  temps: [{ label: "WD PC SN740", kind: "ssd", c: 38 }], fans: []
})

t("parsePower takes power-read's JSON, nothing else", () => {
  assert.equal(M.parsePower(JSON.stringify(minipc)).active, "balanced")
  assert.equal(M.parsePower(""), null); assert.equal(M.parsePower("{}"), null); assert.equal(M.parsePower("nope"), null)
})
t("profiles: saver to performance, labels and icons", () => {
  assert.deepEqual(M.profiles(minipc), ["power-saver", "balanced", "performance"])
  assert.equal(M.profileLabel("power-saver"), "Power saver"); assert.equal(M.profileShort("power-saver"), "Saver")
  assert.equal(M.profileIcon("balanced"), "󰊚"); assert.equal(M.profileLabel(""), "—")
  const two = clone(minipc, { profiles: [{ name: "balanced", active: true }, { name: "power-saver", active: false }] })
  assert.deepEqual(M.profiles(two), ["power-saver", "balanced"])
})
t("chosen profile per source, and Omarchy's default when none is saved", () => {
  assert.equal(M.source(minipc), "ac"); assert.equal(M.source(p1), "battery")
  assert.equal(M.chosen(minipc, "ac"), "balanced"); assert.equal(M.saved(minipc, "ac"), true)
  assert.equal(M.chosen(minipc, "battery"), "balanced"); assert.equal(M.saved(minipc, "battery"), false)
  assert.equal(M.chosen(xps, "ac"), "performance"); assert.equal(M.saved(xps, "ac"), false)
  const noPerf = clone(xps, { profiles: [{ name: "power-saver" }, { name: "balanced" }] })
  assert.equal(M.chosen(noPerf, "ac"), "balanced")
})
t("drift: the active profile is not what Omarchy would apply", () => {
  assert.equal(M.drifted(minipc), false)
  assert.equal(M.drifted(clone(minipc, { active: "performance" })), true)
  assert.equal(M.drifted(p1), false)
})
t("tap cycles the profile and wraps", () => {
  assert.equal(M.nextProfile(minipc), "performance")
  assert.equal(M.nextProfile(clone(minipc, { active: "performance" })), "power-saver")
  assert.equal(M.nextProfile(clone(minipc, { profiles: [] })), "")
})
t("mini PC GPUs: AMD iGPU saver/balanced, NVIDIA without Performance (max = default)", () => {
  const [amd, nv] = minipc.gpus
  assert.deepEqual(M.gpuModes(amd), ["saver", "balanced"])
  assert.deepEqual(M.gpuModes(nv), ["saver", "balanced"])
  assert.equal(M.nvidiaSaverClock(nv), 1854)
  assert.equal(M.gpuNote(clone(nv, { mode: "saver" })), "Max 1854 MHz · 123 W")
  assert.equal(M.gpuNote(nv), "")
  assert.equal(M.gpuNote(clone(amd, { mode: "saver" })), "Lowest clock")
  assert.equal(M.gpuTitle(amd), "Radeon 610M (integrated)")
  assert.match(M.gpuReadings(nv), /^\d+ W · \d+° · fan \d+% · \d+ MHz$/)
  assert.equal(M.gpuShown(amd), true)
})
t("Performance only where the card allows more than its default", () => {
  const nv = clone(minipc.gpus[1], { defaultLimitW: 115, maxLimitW: 145 })
  assert.deepEqual(M.gpuModes(nv), ["saver", "balanced", "performance"])
})
t("P1: an asleep NVIDIA is not offered modes nor read; Intel offers nothing", () => {
  const [intel, nv] = p1.gpus
  assert.deepEqual(M.gpuModes(nv), []); assert.equal(M.gpuReadings(nv), "Asleep · not woken to read it")
  assert.deepEqual(M.gpuModes(intel), []); assert.equal(M.gpuShown(intel), false)
  assert.equal(M.gpuShown(nv), true)
})
t("temperatures: CPU and drives (GPUs are on their own rows); numbered SSDs only when several", () => {
  const rows = M.tempRows(minipc).map(r => r.label)
  assert.deepEqual(rows, ["CPU", "SSD 1", "SSD 2"])
  assert.deepEqual(M.tempRows(xps).map(r => r.label), ["CPU", "SSD"])
  assert.deepEqual(M.tempRows(p1).map(r => r.label), ["CPU", "SSD 1", "SSD 2"])
})
t("fans: hwmon rpm (the NVIDIA fan is on its GPU row), and what to say when none can be read", () => {
  assert.deepEqual(M.fanRows(minipc), [])
  assert.equal(M.fanNote(minipc), "Fans run by the firmware")
  assert.deepEqual(M.fanRows(p1).map(r => r.value), ["stopped", "2400 rpm"])
  assert.equal(M.fanNote(p1), "")
})
t("tile: battery first on a laptop, profile and CPU on a desktop", () => {
  assert.equal(M.tileDetail(minipc, M.parse("")), "Balanced · " + Math.round(minipc.cpu.tempC) + "°")
  assert.equal(M.tileIcon(minipc, M.parse("")), "󰊚")
  assert.equal(M.tileDetail(p1, info({ percentage: "89%" })), "89% · Power saver")
  assert.equal(M.tileIcon(p1, info({ percentage: "89%", state: "charging" })), M.CHARGING)
})

// The mini PC once it87 reads its IT8613E: pwm2 drives the case fan, the CPU
// fan has no pwm (the BIOS drives it).
const fanpc = clone(minipc, {
  fans: [{ label: "Case fan", rpm: 611, pwm: true, channel: "it8620/pwm2", bios: false },
         { label: "CPU fan", rpm: 920, pwm: false, channel: "", bios: true }],
  fanControl: { helper: true, channel: "", preset: "", running: false }
})
t("fan presets: the case fan is offered, the CPU fan is read-only BIOS", () => {
  assert.deepEqual(M.fanChannels(fanpc).map(f => f.channel), ["it8620/pwm2"])
  assert.deepEqual(M.fanRows(fanpc), [{ label: "CPU fan", value: "920 rpm · BIOS" }])
  assert.equal(M.fanNote(fanpc), "")
  assert.deepEqual(M.FAN_PRESETS.map(M.fanPresetLabel), ["Quiet", "Balanced", "Cool", "Off"])
})
t("fan preset state: none, running, not running, off", () => {
  assert.equal(M.fanPreset(fanpc, "it8620/pwm2"), "")
  assert.equal(M.fanPresetNote(fanpc, "it8620/pwm2"), "BIOS controlled")
  const on = clone(fanpc, { fanControl: { helper: true, channel: "it8620/pwm2", preset: "quiet", running: true } })
  assert.equal(M.fanPreset(on, "it8620/pwm2"), "quiet"); assert.equal(M.fanPresetNote(on, "it8620/pwm2"), "")
  const dead = clone(on, { fanControl: Object.assign({}, on.fanControl, { running: false }) })
  assert.equal(M.fanPresetNote(dead, "it8620/pwm2"), "fancontrol is not running")
  const off = clone(on, { fanControl: Object.assign({}, on.fanControl, { preset: "off", running: false }) })
  assert.match(M.fanPresetNote(off, "it8620/pwm2"), /restart gives it back to the BIOS/)
  assert.equal(M.fanPreset(on, "it8620/pwm9"), "")
})
console.log("model ok: " + n + " tests")
