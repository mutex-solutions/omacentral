# Tailscale

Tailscale status, the machines on the tailnet, exit-node selection and account
switching for Omarchy. A section of [OmaCentral](../../README.md).

The engine is **Omarchy's own `Service.qml`**, loaded at runtime from the stock
Tailscale panel. Nothing about status parsing, login or exit-node selection is
copied: an Omarchy update reaches this plugin without a merge. This repository
owns only the shape the tile and page read, and the UI.

## In OmaCentral

One of [OmaCentral](../../README.md)'s default sections. OmaCentral installs it on its own into
`~/.local/share/omacentral/sections/tailscale/`, from `sections/tailscale/` in this repository, and
updates or removes it on its own from **Sections**. If it is not on the grid, press
**Edit → + Add** and pick Tailscale.

## What the page does

- One switch for the connection, with the real status line under the name.
- **Sign in** when the device needs authorization.
- **Exit nodes**: the tailnet's nodes, plus Mullvad regions when the tailnet
  offers them. Tapping the active node disconnects it.
- **Machines**: every peer, with its OS, IP and online dot. Compact actions copy
  the machine name or DNS name, and supported peers offer Taildrop file sending.
- **Search** filters machines and exit nodes together; Escape clears it. Loading,
  empty and no-match states are distinct.
- **Accounts** when more than one is available.

## How it is built

| File | Role |
| --- | --- |
| `State.qml` | loads the upstream `Service.qml` by URL; forwards status, peers, exit nodes, accounts, and the actions |
| `deck/Section.qml` | the five members OmaCentral reads, forwarded to `State` |
| `deck/Page.qml` | the panel content, bound to `state` |
| `TailscaleIcon.qml` | the mark, copied from Omarchy's own plugin (MIT) |

`scripts/check-upstream.sh` fails if the upstream file or any member this
plugin reads moves. Run it after an Omarchy update.

## Prior art and credit

- Omarchy's `panels/tailscale` plugin: `Service.qml` (used at runtime), and the
  Tailscale mark (copied, MIT).
- [OmaCentral](../../README.md): the section contract.

## Requirements

Omarchy 4.x with the stock Tailscale panel installed (the `Service.qml` this
plugin loads) and the `tailscale` CLI.

## Licence

Apache-2.0, as OmaCentral.
