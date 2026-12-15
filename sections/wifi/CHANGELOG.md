# Changelog

## 0.3.2

**Deck is now OmaCentral.** Paths and names follow: installed under `~/.local/share/omacentral/sections/wifi/`, from `mutex-solutions/omacentral`.

## 0.3.1

- Network rows drop the hollow circle that every row carried; a mark stays only
  for the connected network (●) and one being joined (◌).
- Hovering a row says what a click does: **Join**, or **Connect** for a saved
  network.
- The list is as tall as its rows, up to the old 300 px cap, so a short list
  leaves no gap; when it scrolls, a fade at the bottom edge says there is more.
- While scanning, the footer shows **Scanning…** as status text instead of a
  disabled button.

## 0.3.0

- **Omarchy 4.6 parity.** Joins with a password, WPA-Enterprise (PEAP/MSCHAPv2)
  included, go through `omarchy-network-wifi connect --password-stdin` like the
  stock panel; the passphrase travels on stdin, never in argv. 4.6 removed the
  `enterpriseConnectScript` 4.5's Model.js exported, so enterprise joins were
  broken on 4.6 until now. A CLI failure NetworkManager did not report itself
  fails the action after stock's 750 ms head start, and reopens the form when
  secrets were required.
- NetworkManager's passing Limited state on connect is waited out (3 s, as
  stock) before it counts as an outage, so a join no longer flashes a warning.
- The network list is rebuilt like stock's: on `wifiStateKey` changes, not at
  all when nothing a row shows changed (which kept stealing focus from the
  password field), and held in place (`sortWifiRows(rows, held)`) while the
  credential form is open.

## 0.2.0

- Full-width Wi-Fi tiles show network, band/signal, download rate and latency with
  a clear two-column hierarchy; wired mode shows link speed/IP instead. Full tiles
  hold a reference-counted details subscription without enabling background scans.
- Omarchy settings opens the stock network widget on the current screen in both
  Deck and standalone modes, with an inline error instead of a wrong-monitor
  fallback when that widget is unavailable.
- **Wired networks are supported.** Connected Ethernet takes display priority,
  with Omarchy's icon, negotiated link speed, IP/gateway, throughput and ping.
  Wi-Fi-only band/scan controls disappear; the radio switch remains when a station
  exists, and a wired-only tile opens its page instead of exposing a dead toggle.
- Link selection and Omarchy's wired formatting have unit tests. Physical
  cable/dock verification remains hardware-dependent.
- Rebuilt the connection flow on Quickshell and Omarchy's network model: correct
  `name` identity, secured and PEAP/MSCHAPv2 forms, OWE without a password,
  captive-portal action, and serialized connect/disconnect/forget with visible
  failures, reprompt and a 30-second timeout.
- Added connection details, throughput and ping/loss, band and DNS controls, and
  Omarchy settings as the escape hatch.
- Network delegates now use Omarchy's primitive `wifiRow` snapshots instead of
  retaining live NetworkManager objects. Actions resolve by SSID at click time;
  hidden networks have a localized display label and an explicit form-open flag.
- Password and enterprise fields cooperate with Deck's keyboard cursor, including
  before-item Escape cancellation. The UI ships an English translation catalog.
- 0.1.2's fix is kept: the box closes once that network is connected. It stays
  open while connecting, so a failure shows in it.

## 0.1.2

- The password box closes when you join, and on its own once that network is
  connected. It could stay open after a successful join.
- Enter on the keypad joins too, and the box opens empty each time.

## 0.1.1

- The tile glyph is a Material icon, matching the other Deck tiles.

## 0.1.0

First release.

- Standalone Omarchy bar widget: Wi-Fi state, network list, connect, disconnect,
  and a password prompt for secured networks with no saved key.
- Deck section (`deck/Section.qml` + `deck/Page.qml`) sharing one state object.
- Scanning is tied to the UI being open, because the device only populates its
  network list while `scannerEnabled` is set.
