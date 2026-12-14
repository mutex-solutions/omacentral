# Changelog

## 0.2.0

**Omarchy's charge limit, not our own.** Omarchy 4.6 ships a charge limit in
its power panel (`omarchy-battery-limit`, through UPower). Two tools writing
the same firmware threshold disagreed, so Battery now drives Omarchy's:

- Reads `omarchy-battery-status --shell` (what Omarchy's panel reads): charge,
  state, size, health, cycles, time left/to full, and the limit's state.
- **Limit on / off** and **100% once** call `omarchy-battery-limit on | off |
  once`. Omarchy's battery service turns the limit back on after a top-up, so
  the section no longer watches for it.
- **Removed:** the custom stop/start thresholds (50-100%, in 5s) and **Pause
  charging**. Omarchy's limit is a fixed cap (80% unless the firmware sets it)
  with no pause. The root helper and polkit action are gone too.
- `scripts/install-helper.sh` now only removes the 0.1.x helper and policy
  where they exist.
- **Battery history in Omarchy** opens Omarchy's power panel (history, sleep
  drain, power profiles), which a Deck section cannot read itself.

## 0.1.0

- Two fields: **Stop charging at** (50-100%) and **Start charging below**
  (0 to stop-5, "Always" at 0), each a − / + stepper in 5s; start never
  reaches stop. **Limit on / off** button; off = stop at 100%.
- Tap the tile to turn the limit on (the last stop/start used) or off.
- Charge to 100% once: lifts the limit until the battery is full or
  unplugged, then puts it back by itself.
- Pause charging (firmware `inhibit-charge`) where the battery supports it.
- Page laid out like Omarchy's own battery panel; battery size, cycles and
  health alongside.
- Root helper + polkit action, installed once with scripts/install-helper.sh;
  allowed for the active session without a prompt.
