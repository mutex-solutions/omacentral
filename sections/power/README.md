# Power

Power for Omarchy, a section of [Deck](../../README.md): the power profile,
GPU power, temperatures and fans on every machine, and the battery with
**Omarchy's own charge limit** on a laptop. It shows only what the machine has.
It was called Battery until 0.3.0; Deck moves an installed Battery over by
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
  - **Temperatures and fans:** CPU, each GPU, each drive; every fan Linux can
    read, and the NVIDIA fan. **Fan control in CoolerControl** when it is
    installed.
  - **Battery history in Omarchy** (laptop): Omarchy's power panel.

## Power profile

Deck sets the profile the way Omarchy's panel does:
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

Setting a mode needs root, through a small helper. **Install GPU helper** on
the page installs it (`pkexec`, so Omarchy asks for your password once); or
from a terminal:

```bash
bash ~/.local/share/deck/sections/power/scripts/install-helper.sh            # sudo; once
bash ~/.local/share/deck/sections/power/scripts/install-helper.sh --remove   # back to defaults, uninstalled
```

It installs `/usr/local/libexec/omarchy-power-gpu` (takes only a PCI address
and one of the three mode words, and works out every clock and limit itself),
the polkit action `com.mutex-solutions.power.gpu` (active local session, no
prompt), and `omarchy-power-gpu.service`, which re-applies the chosen modes at
boot. On a desktop the service also turns on NVIDIA persistence mode, only when
a non-default mode is chosen, so the lock outlives the gap before the
compositor opens the card. On a laptop it does not (that would keep the dGPU
awake); Deck re-applies the mode at login instead. Without the helper, the page
shows the readings and the install button.

A laptop's NVIDIA GPU asleep in D3cold is never woken to read it: the page says
"Asleep" and offers no modes until something wakes it.

## Fans

Deck **shows** fans and does not drive them. Fan curves written by a panel
without a safe fallback can cook hardware, and CoolerControl already does it
well (hwmon, NVIDIA, AMD, liquidctl). When it is installed, the page opens it.

Fans appear wherever Linux can read them (`hwmon` `fanN_input`). Many mini PCs
expose none: the firmware (EC) runs the fan, and the page says so. A Super I/O
chip (nct6775, it87) may still be found with `sudo sensors-detect`.

## Coming from Battery

Deck 0.15.0 moves an installed Battery to Power by itself the first time it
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
| `system/omarchy-power-gpu`, `system/*.policy`, `system/*.service` | the root helper, its polkit action, the boot service |
| `scripts/install-helper.sh` | installs or removes those |
| `deck/Section.qml`, `deck/Page.qml` | Deck tile and page |

`bash scripts/validate.sh` from Deck's root runs the checks and tests.

## Licence

Apache-2.0, as Deck.
