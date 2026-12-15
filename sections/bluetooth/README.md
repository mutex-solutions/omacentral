# Bluetooth

Bluetooth state, devices and pairing for Omarchy. A section of [OmaCentral](../../README.md).

## In OmaCentral

One of [OmaCentral](../../README.md)'s default sections. OmaCentral installs it on its own into
`~/.local/share/omacentral/sections/bluetooth/`, from `sections/bluetooth/` in this repository, and
updates or removes it on its own from **Sections**. If it is not on the grid, press
**Edit → + Add** and pick Bluetooth.

The page (hold the tile) lists My Devices and Nearby Devices, with device-type
icons and battery state when BlueZ provides it. Actions are explicit: Pair for a
new device, Connect or Disconnect for a remembered one, and Forget behind a
second confirmation. Pairing guidance, busy state and failures stay in the page.
Once a device connects, matching audio output is selected through Omarchy's
stream-migrating helper.

## How it is built

| File | Role |
| --- | --- |
| `State.qml` | adapter state, device groups, connect and pair |
| `deck/Section.qml` | the five members OmaCentral reads |
| `deck/Page.qml` | the panel content |

Device state comes from Quickshell's `Bluetooth` service. Power and device
actions go through Omarchy's own helpers, `omarchy-bluetooth-power` and
`omarchy-bluetooth-device`, which own the rfkill and trust sequences. Pending
actions resolve from BlueZ state rather than the helper's deliberately quiet exit
status. Delegates hold primitive device snapshots and resolve by address when an
action runs, avoiding dangling BlueZ wrappers during discovery or unpairing.

The footer opens Omarchy's Bluetooth panel for anything this plugin does not
implement.

## Requirements

Omarchy 4.x with BlueZ.

## Licence

Apache-2.0, as OmaCentral.
