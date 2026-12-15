# Power

Power for Omarchy, a section of [OmaCentral](../../README.md): the power profile,
GPU power, temperatures and fans on every machine, and the battery with
**Omarchy's own charge limit** on a laptop. It shows only what the machine has.
It was called Battery until 0.3.0; OmaCentral moves an installed Battery over by
itself (see [Coming from Battery](#coming-from-battery)).

- **Tile:** with a battery, its charge and the profile (`89% · Balanced`);
  without one, the profile and CPU temperature (`Balanced · 61°`). **Tap** moves
  to the next power profile; **hold** opens the page. It lights up on Power saver.
- **Page**, from top to bottom, each part only where it applies:
  - **Hero:** battery % on a laptop, CPU temperature on a desktop.
  - **Battery:** charge bar and facts (size, cycles, health, state, time).
  - **Power profile:** Omarchy's saved choice **On AC** and **On battery**
    (only **Profile** on a desktop); "now" marks the one in use. It says when
    nothing is chosen yet (Omarchy then uses Performance on AC) and when the
    profile was changed outside Omarchy.
  - **Charge limit:** **Limit on / off** and **100% once**, as Omarchy's panel.
  - **Graphics:** each GPU that can be read or set, with its readings (watts,
    temperature, fan, clock) and its modes; see below.
  - **Temperatures and fans:** CPU and drives; every fan Linux can read, BIOS
    ones marked; **Quiet / Balanced / Cool / Off** for a fan fancontrol can
    drive (see [Fans](#fans)).
  - **Battery history in Omarchy** (laptop): Omarchy's power panel.

## Power profile

OmaCentral sets the profile the way Omarchy's panel does:
`omarchy-powerprofiles-set ac|battery <profile>` saves the choice under
`~/.local/state/omarchy/powerprofiles/<source>` and applies it when that source
is in use, and Omarchy re-applies it at every login. No root.

Why it matters on a desktop: Omarchy's only profile picker is in its battery
panel, which a machine without a battery never shows, and with nothing saved it
picks **Performance on AC**. On a Ryzen mini PC (amd_pstate, 16 cores) that
kept 10 of 32 threads above 3.5 GHz at idle; Balanced measured:

| Idle, 99% | Package (PPT) | CPU (Tctl) | Average clock |
| --- | --- | --- | --- |
| Performance | 47 W | 70-71 °C | 2.5 GHz |
| Balanced | 32 W | 61-63 °C | 2.2 GHz |
| Power saver | — | 61 °C | 1.0 GHz |

Power saver was no cooler than Balanced at idle and is slower to respond, so
Balanced is the one to pick on a desktop.

## GPU modes

Three modes, offered only where they do something:

| | Saver | Balanced | Performance |
| --- | --- | --- | --- |
| NVIDIA | graphics clock locked to 60% of its maximum (`nvidia-smi -lgc`), power limit at its minimum | the driver's own | the highest power limit, offered only when it is above the default |
| AMD | `power_dpm_force_performance_level` = `low` | `auto` | not offered: `high` pins the clock even at idle |
| Intel | — | — | — (no mode to set; not shown) |

**What they gain, honestly:** nothing at idle. A GPU at idle is already at its
lowest clock; the modes change how hot and loud it gets **under load**. On an
RTX 5060 the power limit only spans 123-145 W, so the clock lock is the real
lever (Saver caps it at 1854 of 3090 MHz). NVIDIA's application clocks, the
other lever, are deprecated on current GeForce drivers.

Setting a mode needs root, through a small helper. **Enable GPU modes** on
the page installs it (`pkexec`, so Omarchy asks for your password once); or
from a terminal:

```bash
bash ~/.local/share/omacentral/sections/power/scripts/install-helper.sh            # sudo; once
bash ~/.local/share/omacentral/sections/power/scripts/install-helper.sh --remove   # back to defaults, uninstalled
```

It installs `/usr/local/libexec/omarchy-power-gpu` (takes only a PCI address
and one of the three mode words, and works out every clock and limit itself),
the polkit action `com.mutex-solutions.power.gpu` (active local session, no
prompt), and `omarchy-power-gpu.service`, which re-applies the chosen modes at
boot. On a desktop the service also turns on NVIDIA persistence mode, only when
a non-default mode is chosen, so the lock outlives the gap before the
compositor opens the card. On a laptop it does not (that would keep the dGPU
awake); OmaCentral re-applies the mode at login instead. Without the helper, the page
shows the readings and the install button.

A laptop's NVIDIA GPU asleep in D3cold is never woken to read it: the page says
"Asleep" and offers no modes until something wakes it.

## Fans

Every fan Linux can read is shown, with the board's name for it where OmaCentral
knows it ("Case fan"), else "Fan 2". A fan with no pwm on a desktop board's
chip says **BIOS**: the firmware drives it and Linux cannot.

**Fan presets** (Quiet / Balanced / Cool / Off) appear for a fan OmaCentral can hand
to **lm_sensors' fancontrol**, which is on nearly every distro and does the
actual control. OmaCentral never writes pwm itself. A fan qualifies when it sits on
a desktop board's Super I/O chip (it87, nct67xx, f71xxx, w83xxx), has a pwm
with an enable, and is spinning. Laptop EC fans and GPU fans are never offered.

| Preset | Floor below | Full at | Floor pwm |
| --- | --- | --- | --- |
| Quiet | 70 °C | 95 °C | 60 |
| Balanced | 65 °C | 90 °C | 60 |
| Cool | 55 °C | 85 °C | 90 |

Linear between, following the CPU temperature (k10temp Tctl, or coretemp's
package). **Off** stops fancontrol and leaves the fan at full speed until a
restart gives it back to the BIOS: on a chip whose id had to be forced, the
BIOS mode cannot be restored by writing it back.

**Enable fan control** installs a root helper (`omarchy-power-fan`, polkit
`com.mutex-solutions.power.fan`) and a drop-in for `fancontrol.service`:

- The helper takes a `<chip>/<pwmN>` and one of the four preset words,
  checks the channel as above, writes `/etc/fancontrol` with `DEVPATH` and
  `DEVNAME` (fancontrol refuses to start if hwmon numbers no longer match), and
  starts or stops fancontrol. It checks fancontrol is still running a few
  seconds later. A `/etc/fancontrol` someone else wrote is never overwritten
  (it is kept as `/etc/fancontrol.before-deck` the first time OmaCentral takes over).
- The drop-in rewrites the config for each boot's hwmon numbers before
  fancontrol starts, and sets the fan to **full speed** before start (so
  fancontrol's own exit restore is full speed) and after every stop, crash or
  `kill -9`. It restarts fancontrol on failure.

Measured on the mini PC (IT8613E read through it87 `force_id=0x8620`; pwm2 the
case fan, the CPU fan BIOS-driven), Quiet under a 45 s all-core load: CPU 61 →
86 °C, case fan 610 → 2130 rpm, back to 610 once cool.

## Coming from Battery

OmaCentral 0.15.0 moves an installed Battery to Power by itself the first time it
fetches (Reload, or a minute after the shell starts): same place on the main
page, shown or hidden as it was, same origin. Old codes, presets and links that
name `sections/battery` still work. A Battery copy edited by hand is kept and
shows **Update → Power**; updating with `--force` moves it.

Battery 0.1.x installed a root helper and polkit action that nothing uses since
0.2.0 (`/usr/local/libexec/omarchy-battery-limit`,
`com.mutex-solutions.battery.limit.policy`); `scripts/install-helper.sh`
removes them where they exist.

## Requirements

Omarchy 4.6 or later (`omarchy-powerprofiles-set`, `omarchy-battery-status`,
`omarchy-battery-limit`) and power-profiles-daemon. The charge limit needs a
laptop whose battery supports a threshold in UPower. Checked on a Ryzen mini PC
with a Radeon iGPU and an RTX 5060 (desktop case); the battery parts on a
ThinkPad P1 Gen 7 and XPS 13 with Battery 0.2.0.

## How it is built

| File | Role |
| --- | --- |
| `State.qml` | reads the battery every 20 s (3 s with the page open), `scripts/power-read` likewise; runs `omarchy-powerprofiles-set`, `omarchy-battery-limit` and, through pkexec, the GPU helper |
| `Model.js` | pure logic (profiles, GPU modes, readings, text), tested under node |
| `scripts/power-read` | reads profile, CPU, GPUs, temperatures and fans as JSON; no root; `--quick` asks no GPU |
| `system/omarchy-power-gpu`, `system/omarchy-power-fan`, `system/*.policy`, `system/*.service`, `system/fancontrol-omarchy-power.conf` | the root helpers, their polkit actions, the GPU boot service, the fancontrol drop-in |
| `scripts/install-helper.sh` | installs or removes those |
| `deck/Section.qml`, `deck/Page.qml` | OmaCentral tile and page |

`bash scripts/validate.sh` from OmaCentral's root runs the checks and tests.

## Licence

Apache-2.0, as OmaCentral.
