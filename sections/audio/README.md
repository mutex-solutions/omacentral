# Audio

Volume, mute and output selection for Omarchy. A section of [OmaCentral](../../README.md).

## In OmaCentral

One of [OmaCentral](../../README.md)'s default sections. OmaCentral installs it on its own into
`~/.local/share/omacentral/sections/audio/`, from `sections/audio/` in this repository, and
updates or removes it on its own from **Sections**. If it is not on the grid, press
**Edit → + Add** and pick Audio.

## Headphone EQ

The **Equalizer** row at the bottom of the audio page opens a view of its own
(breadcrumb `Audio > Equalizer`, with the on/off switch in its header):

- a profile drop-down;
- a library of built-in presets (Flat, Bass Boost, Vocal, Treble) and any
  profile you import;
- **Find online** (folded until opened): type a headphone model and the list
  updates once you have stopped typing for a second. Results are **grouped by
  provider** (crinacle, oratory1990, Rtings, Super Review and the rest of what
  AutoEq publishes), three per group until you open one. A pasted
  `ParametricEQ.txt` address imports on Enter.
- **Sources**: Find online reads from a list you manage on its own page
  (`Audio > Equalizer > Sources`). AutoEq is built in; you can switch any source
  off, and add a **GitHub repo** laid out like AutoEq (`owner/repo[@branch]`), a
  **list address** returning `[{name, url, provider?, category?}]`, or a
  **folder** of `ParametricEQ.txt` files. A source is checked when it is added
  and an unreadable one is refused. Indexes are cached for a week and
  `Refresh all` rebuilds them. The list lives in
  `~/.config/omacentral/eq/sources.json`;
- a response curve, a preamp and a one-line summary per band that opens to
  editable **type** (peak, low shelf, high shelf), **frequency**, **gain** and
  **Q**, plus add/remove band; **Apply** (in the header, shown when there are
  edits) regenerates the graph;
- the live profiles are hosted as a PipeWire filter-chain sink (`deck_eq`) in a
  dedicated user service, the same shape Omarchy uses for its speaker tuning.
  Turning EQ on moves the default sink and any playing app streams through it;
  turning it off restores the hardware sink and the volume levels.

Profiles are AutoEQ `ParametricEQ.txt` files. The helper is
[`scripts/audio-eq`](scripts/audio-eq); the UI calls the copy installed with
the plugin. No root is needed. The filter-chain host config is Omarchy's own
`/usr/share/omarchy/default/audio/filter-chain-host.conf`.

With EQ on, the rate/codec report probes the **hardware** the filter feeds, so
Bluetooth codec and bitrate controls stay available instead of disappearing
behind the filter sink.

### How the EQ is routed

```
apps ──▶ deck_eq (virtual sink) ──▶ filter-chain: preamp · band 1 · … · band n ──▶ deck_eq_output ──▶ hardware
```

`deck_eq` is the default sink while the EQ is on; the chain's output plays to
one **hardware** sink (`.hardware` in `~/.local/state/omacentral/eq.json`). The
hardware is parked at 100% and your level lives on `deck_eq`, so the chain is
not attenuated twice; the hardware's own level is remembered and given back
when the EQ moves off it or turns off. The preamp is an exact gain (PipeWire's
`linear` node); the bands are RBJ biquads.

- `audio-eq target <sink>` moves the running EQ to another output (EQ must be
  on). It refuses `deck_eq` itself, a filter sink that plays into `deck_eq` (a
  loop) and null/virtual sinks with no device. Other filter sinks, such as
  Omarchy's speaker tuning, are real outputs and allowed.
- **Per-output profiles.** `audio-eq assign <sink> <profile|off|none>` keeps one
  choice per output in `~/.config/omacentral/eq/assignments.json` (`none` forgets it).
  `audio-eq follow <sink>` is what the UI calls when you pick an output:
  an assigned profile is applied to that output (`action: applied`); `off`
  turns the EQ off and makes that output the default (`off`); with no
  assignment a running EQ moves to it (`retargeted`), otherwise it simply
  becomes the default (`default`).
- **A/B bypass.** `audio-eq bypass on|off` sets the running chain's controls
  flat (preamp ×1, every band 0 dB) and back with `pw-cli set-param`, without
  restarting it or moving streams. It is never saved: a restarted EQ is
  never flat, and `status` reports `bypass`.

### Import, export and share

`audio-eq import-file <path> [name]` reads, and `import <url|path>` downloads
and reads:

| Format | Example |
|---|---|
| AutoEq `ParametricEQ.txt`, Equalizer APO / Peace config | `Filter 1: ON PK Fc 105 Hz Gain 5.5 dB Q 0.70` (also `Filter: …`, `BW Oct n`, `LS`/`LSC`/`HS`/`HSC`, a `12dB` slope is ignored) |
| squig.link "Export filters" (crinacle's graph tool and its mirrors) | the same lines with `LSC`/`HSC`, CRLF, six-digit Q |
| this helper's JSON export | `{"name","preamp","bands":[{"type","fc","gain","q"}]}` |

Imports are **strict**: types PK/LS/HS, 20–20000 Hz, ±30 dB, Q 0.05–20, at
most 20 filters; an out-of-range value is refused with the filter and the
value, not clamped into a different EQ. `OFF` filters and unsupported types
(LP, HP, notch…) are skipped and counted (`skipped`). A Wavelet **GraphicEQ**
line is refused: it is a 127-point curve, not filters, and fitting filters to
it is AutoEq's job — import the parametric version instead. Files with
separate left/right filters (`Channel: L` / `Channel: R`) are refused, since
the EQ applies one set to both. Names never overwrite: a second "HD 600"
becomes "HD 600 (2)".

`audio-eq export <profile> --format apo|graphiceq|json [--out path [--force]]`:

- `apo` — AutoEq/APO/Peace text, shelves as `LSC`/`HSC` (the types that take a
  Q). squig.link's equalizer imports it ("Import filters"), so a profile can be
  checked against a measurement there and shared.
- `graphiceq` — `GraphicEQ: 20 -3.1; 21 -3.0; …` for Wavelet (Android) and
  other graphic EQs: the true summed biquad response at 48 kHz, preamp
  included, at the same 127 frequencies squig.link uses.
- `json` — `{name, preamp, bands}`.

Without `--out` the text is returned in the JSON (`text`); `--out` refuses to
replace a file unless `--force`.

**Share code.** `audio-eq code <profile>` gives `eq1:` + base64url(gzip(compact
JSON)), a few hundred characters that paste into chat; `code-import <code>
[name]` checks it like any import.

Tests: `python3 tests/test_eq.py` (run by `scripts/validate.sh`) covers every
import format, the refusals, export round-trips and share codes, with PipeWire
stubbed out.

## Codec and bitrate

The **Rate & codec** section always shows the sample rate and the clock
policy. The Bluetooth rows (codec, LDAC quality, AAC bitrate mode) appear when
a Bluetooth output is selected; on a wired or internal output the section says
that a Bluetooth output is needed.

## How it is built

| File | Role |
| --- | --- |
| `State.qml` | output, input, streams, codec/rate and EQ state; one object shared by both modes |
| `scripts/audio-eq` | the PipeWire EQ host, profile parser, AutoEQ search and routing |
| `deck/Section.qml` | the five members OmaCentral reads, forwarded to `State` |
| `deck/Page.qml` | the panel content, bound to `state` |

Output, input and per-app streams bind directly to Quickshell's Pipewire
service, so a volume change from anywhere updates both modes immediately. Device
lists follow Omarchy's availability and platform filtering, including virtual or
untyped sources. Choosing an output or input uses Omarchy's default-device helper,
which also migrates existing application streams.

List delegates contain primitive id/name snapshots rather than live PipeWire
objects. The node is resolved again at action time, so graph teardown cannot leave
a delegate or a delayed click holding a deleted object.

The **Rate & codec** section reads the bundled `scripts/audio-capability`
helper's JSON report. That helper is the join between what the hardware
advertises and what PipeWire is actually allowed to use, and it is the only way
to show that gap honestly. If it fails the section says so; the rest of the
panel works. Its design notes and traps are in `docs/AUDIO-CAPABILITY.md`.
The input meter is a real capture stream, so it runs only while the page is on
screen, not while the widget sits in the bar.

## Requirements

Omarchy 4.x with PipeWire.

## Licence

Apache-2.0, as OmaCentral.
