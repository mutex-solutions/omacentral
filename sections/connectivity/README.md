# Connectivity

Wi-Fi, Bluetooth, Tailscale and airplane mode as one 2x2 tile in OmaCentral.

The recommended [OmaCentral](../../README.md) setup
uses the individual sections, so each radio can be placed and sized on its
own: Wi-Fi, Bluetooth, Tailscale and **Airplane** (`deck/Airplane.qml`). For a
compact cluster, this folder also ships an optional 2x2 block section: four
radios in one tile. The block is one control, so its radios cannot be moved
separately; the four individual sections are the alternative. Both start off
the grid; place them from **Edit → + Add**.

## In OmaCentral

One of [OmaCentral](../../README.md)'s default sections. OmaCentral installs it on its own into
`~/.local/share/omacentral/sections/connectivity/`, from `sections/connectivity/` in this repository, and
updates or removes it on its own from **Sections**. If it is not on the grid, press
**Edit → + Add** and pick Connectivity.

## How it is built

| File | Role |
| --- | --- |
| `State.qml` | the four radios and the derived airplane mode |
| `deck/Section.qml` | the optional 2x2 block |
| `deck/Airplane.qml` | airplane mode as an individual OmaCentral section |
| `Radio.qml` | one square in the block |
| `deck/Page.qml` | the four switches |

## Requirements

Omarchy 4.x, `tailscale`.

## Licence

Apache-2.0, as OmaCentral.
