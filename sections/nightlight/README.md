# Night light

Night light for Omarchy. A section of [OmaCentral](../../README.md).

## In OmaCentral

One of [OmaCentral](../../README.md)'s default sections. OmaCentral installs it on its own into
`~/.local/share/omacentral/sections/nightlight/`, from `sections/nightlight/` in this repository, and
updates or removes it on its own from **Sections**. If it is not on the grid, press
**Edit → + Add** and pick Night light.

## How it is built

| File | Role |
| --- | --- |
| `State.qml` | reads status and toggles through Omarchy's command |
| `deck/Section.qml` | the five members OmaCentral reads |
| `deck/Page.qml` | the panel content |

Omarchy owns night light as a service plugin, and a third-party plugin is given
a scoped facade without service access. The supported interface is therefore the
command itself: `omarchy-toggle-nightlight --status` to read, no argument to
toggle. The state is re-read every ten seconds so the tile stays honest if the
toggle is flipped from the Omarchy menu.

## Requirements

Omarchy 4.x with `hyprsunset`.

## Licence

Apache-2.0, as OmaCentral.
