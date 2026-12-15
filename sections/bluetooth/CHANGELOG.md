# Changelog

## 0.3.2

**Deck is now OmaCentral.** Paths and names follow: installed under `~/.local/share/omacentral/sections/bluetooth/`, from `mutex-solutions/omacentral`.

## 0.3.1

- **Scanning…** is status text, not a bordered chip that looked clickable; the
  button shows only when there is something to do (**Scan again**).
- The device list is as tall as its rows (up to 340 px), so one nearby device no
  longer floats over a large empty gap.

## 0.3.0

- **Omarchy 4.6 discovery groups.** Nearby devices come from stock
  `discoveryRows`: several devices sharing one name collapse into one row
  ("N devices with this name"); a tap expands it and each member shows its
  address, so every one stays pairable. Groups collapse when scanning stops.

## 0.2.0

- Full-width tiles show the connected device plus battery, or paired-device count
  when idle, instead of merely "on". Fixed-width metric geometry prevents the
  right-hand value collapsing during BlueZ updates.

- Rebuilt device presentation around Omarchy's Bluetooth model, with human-name
  filtering, explicit Pair/Connect/Disconnect/Forget actions, battery state,
  pairing guidance, two-step removal and visible errors/timeouts.
- Pending actions resolve from actual BlueZ state, including derived-list changes.
  Audio routing starts only after connection and migrates streams through
  Omarchy's output helper.
- Device delegates now hold primitive address/name/battery/icon rows rather than
  live BlueZ objects; actions resolve the device by address at click time.
- The UI ships an English translation catalog with live language bindings.

## 0.1.2

- The tile glyph is a Material icon, matching the other Deck tiles.

## 0.1.1

- Connecting a device now routes audio to it, as the stock Bluetooth panel
  does: the matching PipeWire sink is found by BlueZ address or device name,
  retried for a moment while the link comes up, then made the default through
  `omarchy-audio-output-set-default`. The sink matching follows the stock
  panel's properties list, so renamed and vendor-named sinks still match.

## 0.1.0

First release.

- Standalone Omarchy bar widget: Bluetooth state, My Devices and Nearby Devices,
  connect, disconnect, and pair for an unknown device.
- Deck section (`deck/Section.qml` + `deck/Page.qml`) sharing one state object.
- Discovery follows the UI: enabled while the panel or page is open, cleared
  when it closes.
