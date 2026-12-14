# Battery

Battery for Omarchy, a section of [Deck](../../README.md): charge, health and
**Omarchy's own charge limit** on a Deck tile.

- **Tile:** percentage and the limit. **Tap** turns the limit on or off;
  **hold** opens the page.
- **Page:** laid out like Omarchy's battery panel: charge, state, size, health,
  cycles and time; **Limit on / off** and **100% once** (charge full this once;
  Omarchy turns the limit back on when the battery is full or unplugged); and
  **Battery history in Omarchy**, which opens Omarchy's power panel for the
  history chart, sleep drain and power profiles.

Since 0.2.0 everything goes through Omarchy 4.6: `omarchy-battery-status
--shell` to read, `omarchy-battery-limit on | off | once` to change, which asks
UPower and needs no root helper. The cap is Omarchy's (80%, or the firmware's
own where the limit is only a switch). **0.1.x's custom stop/start thresholds
(50-100%) and Pause charging are gone**: two tools writing the same threshold
disagreed, and Omarchy's limit has neither.

## Requirements

Omarchy 4.6 or later, and a laptop whose battery supports a charge threshold in
UPower (ThinkPads, many ASUS, some Dell/HP/Framework). Without it the page says
so. Checked on a ThinkPad P1 Gen 7.

## In Deck

One of [Deck](../../README.md)'s default sections, installed on its own into
`~/.local/share/deck/sections/battery/` and off the grid by default: press
**Edit → + Add** and pick Battery. Nothing to install.

### Coming from 0.1.x

0.1.x installed a root helper and a polkit action, which 0.2.0 does not use:

- `/usr/local/libexec/omarchy-battery-limit`
- `/usr/share/polkit-1/actions/com.mutex-solutions.battery.limit.policy`

Remove them with:

```bash
bash ~/.local/share/deck/sections/battery/scripts/install-helper.sh   # needs sudo; does nothing if they are gone
```

The thresholds 0.1.x left in the firmware stay until the limit is next turned
on or off, from this page or from Omarchy's.

## How it is built

| File | Role |
| --- | --- |
| `State.qml` | reads `omarchy-battery-status --shell` every 15 s, runs `omarchy-battery-limit` |
| `Model.js` | pure logic (text, icons, which limit action), tested under node |
| `deck/Section.qml`, `deck/Page.qml` | Deck tile and page |
| `scripts/install-helper.sh` | removes 0.1.x's helper and polkit action |

`bash scripts/validate.sh` from Deck's root runs the checks and tests.

## Licence

Apache-2.0, as Deck.
