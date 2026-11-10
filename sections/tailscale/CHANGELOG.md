# Changelog

## Unreleased

- Full-width tiles show hostname, online-peer count, exit-node/direct state and IP.
  Full tiles hold a reference-counted peer subscription, so previews and closed
  panels cannot produce a false zero or drop the page's live peer data.

- Deck now requests Omarchy's full peer data (`peersWanted` and the two-argument
  refresh), so machines and exit nodes no longer read as an empty tailnet.
- Added machine/exit-node search with loading-vs-empty states, bounded scrollable
  lists, copy-name/DNS actions and Taildrop controls. The upstream contract check
  covers every member used.
- Search cooperates with Deck's keyboard cursor and Escape clears it. The UI
  ships an English translation catalog with live language bindings.

## 0.1.1

- The tile glyph is a Material dot grid, which is the Tailscale mark, instead of a hexagon that read much smaller than its neighbours.

## 0.1.0

First release.

- Deck section, hidden by default so the connectivity cluster's Tailscale radio
  can hold into its page without a duplicate tile.
- Standalone bar widget with the Tailscale mark and the same page in its popup.
- Status and switch, sign-in, exit nodes (tailnet and Mullvad), machines with
  online state and copy-IP, and account switching.
- The engine is Omarchy's `Service.qml` loaded by URL; no copy of the status
  parsing or the actions.
