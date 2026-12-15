# Changelog

## 0.4.1

**Deck is now OmaCentral.** Paths and names follow: installed under `~/.local/share/omacentral/sections/power/`, from `mutex-solutions/omacentral`.

- `omarchy-power-fan` recognises a `/etc/fancontrol` it wrote under either name ("Deck's" or "OmaCentral's Power section").
- **Update system helpers** appears when the installed helpers, polkit actions, GPU service or fancontrol drop-in differ from this version's (after an update changed them); it runs the same install as Enable.

## 0.4.0

**Fan presets, through lm_sensors' fancontrol.**

- **Quiet / Balanced / Cool / Off** for a fan on a desktop board's Super I/O
  chip with a pwm and a spinning fan, following the CPU temperature. fancontrol
  does the control; Deck never writes pwm. Laptop EC fans and GPU fans are not
  offered.
- **Enable fan control** installs `omarchy-power-fan` (polkit, no prompt
  after) and a `fancontrol.service` drop-in: the config is rewritten for each
  boot's hwmon numbers, the fan goes to full speed before start and after any
  stop or crash, and fancontrol restarts on failure. A hand-written
  `/etc/fancontrol` is never overwritten.
- **Off** stops fancontrol: full speed until a restart gives the fan back to
  the BIOS.
- Fans are named per board where measured (mini PC: "Case fan", "CPU fan");
  one the firmware drives says **BIOS**.
- CoolerControl is no longer mentioned or launched.

## 0.3.0

**Battery becomes Power, and works on desktops.** One section for everything
about power; each part shows only where the machine has it.

- **Power profile** for **On AC** and **On battery** (just **Profile** without a
  battery), through `omarchy-powerprofiles-set ac|battery`, so Omarchy's saved
  choice stays the one that counts and comes back at login. Says when nothing
  is chosen yet (Omarchy then uses Performance on AC: the reason a desktop ran
  hot and loud at idle) and when the profile was changed outside Omarchy.
- **Graphics:** each GPU's readings (watts, temperature, fan, clock) and its
  modes. NVIDIA: Saver locks the graphics clock to 60% and the power limit to
  its minimum; Performance appears only where the card allows more than its
  default. AMD: Saver (`low`) and Balanced (`auto`). Intel: nothing to set, not
  shown. A sleeping laptop dGPU is not woken to read it.
- **GPU modes need a root helper**: a pkexec helper that takes only a PCI
  address and a mode word, its polkit action, and a boot service that
  re-applies the modes. **Enable GPU modes** on the page installs them
  (Omarchy asks for the password once); `scripts/install-helper.sh` does the
  same from a terminal.
- **Temperatures and fans:** CPU and drives, and every fan Linux can read
  ("Fan 2", or the chip's own label; empty Super I/O headers left out). GPU
  temperature and fan are on the GPU's row. Deck never writes pwm: a forced
  Super I/O id can map channels wrongly. CoolerControl opens when installed. On an APU, the package power (PPT) is
  shown as the CPU's, not the GPU's.
- **Tile:** charge and profile with a battery, profile and CPU temperature
  without. **Tap now moves to the next profile** (it toggled the charge limit;
  that is on the page). Lit on Power saver.
- **Hero:** CPU temperature on a desktop; "No battery here" is gone.
- The id is `power` (it was `battery`); Deck 0.15.0 moves an installed Battery
  over, keeping its place, and reads old codes and presets that name it.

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
