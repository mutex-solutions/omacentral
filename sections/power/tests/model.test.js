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
console.log("model ok: " + n + " tests")
