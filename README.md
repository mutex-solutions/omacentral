# Deck

A pluggable control surface for the Omarchy bar. One icon opens a panel of
tiles; **click toggles, hold opens that tile's page.**

Deck is an Omarchy **plugin**. What it hosts are **sections**: plain QML
components, each installed on its own from a GitHub repository or from a folder
inside one, with its own version, update and remove. A section is not a plugin:
Omarchy never discovers it, and only Deck reads it. The full interface
is in [`docs/CONTRACT.md`](docs/CONTRACT.md).

## What is in the box

Deck's own sections live in this repository, one folder each, and are installed
on first run:

| Section | Folder | On the grid by default |
|---|---|---|
| Audio: output, microphone, per-app streams, EQ | [`sections/audio`](sections/audio) | yes |
| Display: arrangement, resolution, scale, brightness | [`sections/display`](sections/display) | yes |
| Sessions: move windows and workspaces between displays | [`sections/sessions`](sections/sessions) | yes |
| Night light | [`sections/nightlight`](sections/nightlight) | yes |
| Lid Awake: keep working with the lid shut | [`sections/lid-awake`](sections/lid-awake) | yes |
| Calendar: Google Calendar agenda and month | [`sections/calendar`](sections/calendar) | yes |
| Wi-Fi | [`sections/wifi`](sections/wifi) | no |
| Bluetooth | [`sections/bluetooth`](sections/bluetooth) | no |
| Tailscale: tailnet, machines, exit nodes | [`sections/tailscale`](sections/tailscale) | no |
| Connectivity: the radios as one 2x2 block, plus Airplane | [`sections/connectivity`](sections/connectivity) | no |
| Battery: charge limit | [`sections/battery`](sections/battery) | no |

Sections that start off the grid are one tap away on the Add page. Each folder
has its own README, CHANGELOG and `deck.json` (its id, title, size and version).

## Install

```bash
omarchy plugin add https://github.com/mutex-solutions/omarchy-deck --enable
```

On first run Deck installs every section above, each on its own, into
`~/.local/share/deck/sections/<id>/`. The panel appears in the bar as `▦`.
`omarchy plugin update mutex-solutions.deck` updates Deck itself; each section
is updated, or removed, from **Sections** (below).

A few sections need a one-time system step, which their page offers when it is
missing: Battery's charge-limit helper and Display's re-detect helper (each a
polkit action, installed with `sudo`), and Calendar's Google sign-in through
`gws`.

### Coming from an older Deck

Deck 0.10 and earlier installed each section as its own plugin
(`mutex-solutions.audio`, …); 0.11.0 carried them inside Deck. Deck sets up the
new layout by itself on its next start; to do it by hand:

```bash
~/.config/omarchy/plugins/mutex-solutions.deck/scripts/deck-sections migrate
omarchy restart shell
```

It installs each section on its own (keeping which ones were on the grid),
reinstalls sections that were added from other repositories the same way, and
removes the old per-section plugins. A plugin or clone with local changes is
left alone.

### Where the icon sits

Deck is enabled at the end of the bar's right section, which is the screen corner.
To move it:

```bash
scripts/deck-bar-position corner              # last icon, the corner (the install default)
scripts/deck-bar-position start               # first icon of the right section
scripts/deck-bar-position before omarchy.power
scripts/deck-bar-position show                # current order, to pick an id from
```

It wraps `omarchy bar move`, so the bar updates live. The position is stored in
`~/.config/omarchy/shell.json`, not in Deck.

## Arranging the grid

Outside edit mode the grid is a control surface: tap toggles, hold opens the
section's page. Nothing can be added, removed, resized or moved.

**Edit** is staged. The header shows **+ Add**, **Cancel** and **Save**; the
canvas and every change are previews until Save writes `layout.json`. Cancel
or clicking outside the panel discards the staged layout and restores the last
saved one.

Inside edit mode:

- **Drag a tile to any cell.** The grid is four columns wide and as tall as it
  needs to be. The landing slot snaps to the cells under the pointer.
- A tile dropped over another one **displaces** it: the overlapped tile moves
  to the first free cells, so a `1x1` can take a cell inside a `2x2` or `2x1`
  area. This is what makes a 2x2 block of four individual `1x1` tiles possible.
- **`×`** removes a tile; **Save** writes the layout; **Cancel** discards it.
  **+ Add** lists every installed section, on the grid or not.
- Choosing a size keeps the tile's cell if the new size fits, otherwise it
  finds the first free cells.

Positions are stored per section as `col`/`row` in
`~/.config/deck/layout.json`; the linear `order` is only the seed for tiles
that have never been placed. Sections already on the deck are listed on the
add page too, so choosing a size resizes in place. A custom tile keeps its own
buttons clickable in edit mode; drag it by the grip in its top-left corner.

A registry entry marked `"hidden": true` is only a default: it can be placed
from the add page and stays instantiated either way so its page is reachable.

Edit only arranges what is installed. Getting more sections is **Sections →
Sources**; ready-made arrangements are **Sections → Layouts**.

## Sections, sources and layouts

**Sections** (header, next to Edit) has three tabs. A dot on the bar icon and on
the Sections chip says one of them has something for you: an update, something
new in a source, or a preset that changed. Deck checks once a minute after the
shell starts and whenever you press **Reload**; nothing else goes to the
network.

### Installed

Deck, then every section on its own row: its version, **where it came from**
(via a source, via a preset, or from a GitHub link) and whether its repository
has something newer. A section is only offered an update when **its own folder**
changed, so two sections from one repository update independently.

- **Update** installs that section's latest copy. A copy edited by hand is
  refused (`deck-sections update <id> --force` drops the edits).
- **Remove** deletes the section and its place on the grid.
- **Install from a GitHub link**: a repository, or a folder in one (second
  field, or a `…/tree/main/<folder>` link). It starts hidden; place it from
  Edit → + Add.

Where a section came from is kept even when that changes: a section a source no
longer lists says "no longer listed", one whose source was removed says "source
removed". Both stay installed and keep updating from their own repository.

```bash
S=~/.config/omarchy/plugins/mutex-solutions.deck/scripts/deck-sections
$S install https://github.com/acme/deck-extras --path sections/sky --hidden
$S update sky
$S remove sky
```

Each repository is fetched once into `~/.local/share/deck/repos/` (a bare
cache), and each section's folder is copied from it into
`~/.local/share/deck/sections/<id>/`. `~/.config/deck/sections.json` records the
repository, folder, commit, version and origin (`via`). If the id is already
taken by another section, the new one becomes `<owner>.<id>`. Private
repositories work through your `gh` login.

### Sources

A **source** is a list of sections to import from: a `catalog.json`, like Deck's
own [`catalog.json`](catalog.json). Adding one imports nothing. Open it to see
what it lists:

- each section says **imported**, **new** (since you last opened the source) or
  nothing yet, with **Import**; the source has **Import all**,
- its row counts how many are imported ("3 of 7 imported"), how many have
  updates, and how many you imported that it no longer lists.

Imported sections start hidden; place them from Edit → + Add. **Refresh**
fetches one source again; **Remove** forgets it (what you imported stays).
Deck's own source is always first.

Add one with its repository (`catalog.json` at the root), the repository plus a
folder (second field, or a `…/tree/main/<folder>` link), or the `https://`
address of a `catalog.json`.

```bash
S=~/.config/omarchy/plugins/mutex-solutions.deck/scripts/deck-sections
$S source-add acme/deck-extras --path catalogs
$S source-import acme-extras sky       # one section (or --all)
$S source-refresh acme-extras
$S source-remove acme-extras
$S status | jq .sources                # what each lists, imported, new
```

```json
{ "name": "Acme extras",
  "sections": [ { "id": "sky", "title": "Sky", "icon": "☁", "description": "Clouds",
                  "repo": "https://github.com/acme/deck-extras", "path": "sections/sky" } ],
  "presets": [ { "id": "desk", "file": "presets/desk.json" } ] }
```

### Layouts

**Your layout** says which preset it is based on and how many tiles you changed
since. **Export** writes it as a preset file (`~/.config/deck/deck-layout.json`);
**Edit** opens the grid.

**Presets** are arrangements a source publishes (Deck's own below). Applying one
**only arranges the main page; it never downloads**:

1. If it uses sections you don't have, it lists them, each with where it comes
   from, **Install** and **Skip** (and **Install all**). Continue once each is
   installed or skipped; a skipped one is simply left out.
2. A preview says what shows, moves, hides and is skipped, and warns when it
   replaces changes you made to your current layout. **Apply** writes it;
   **Undo apply** puts the previous layout back.

A preset you applied that its source later changed is marked **updated**, so
you can review and apply it again. **Apply a file** does the same for a layout
someone shared.

| Preset | What it shows |
|---|---|
| Default | the deck as it comes: audio, display, sessions, night light, lid awake, calendar |
| ThinkPad P1 Gen 7 | the radios as one 2x2 Connectivity block, a 2x2 calendar, airplane and battery |
| XPS 13 | each radio as its own 1x1 tile, the controls at 2x1, sessions and calendar full width |
| Connectivity block | the Connectivity block next to the controls |

```bash
L=~/.config/omarchy/plugins/mutex-solutions.deck/scripts/deck-layout
$L plan deck/p1-gen7              # what would change, what is missing
$L install-missing deck/p1-gen7   # install what it uses and you don't have
$L apply deck/p1-gen7             # arrange (a bare name or a file path works too)
$L undo
$L export
```

A preset is a layout file (the format Export writes, plus a `title` and a
`description`) listed under `presets` in its source's `catalog.json`. Every
section in it names its repository and folder, so it can be installed on
another machine (`scripts/validate.sh` checks Deck's own).

### Writing a section

1. Copy [`sections/example`](sections/example) to `sections/<name>`, change the
   five members in `deck/Section.qml`, and set `deck.json` (id, title, icon,
   description, files, default size, version).
2. Optional: edit `deck/Page.qml` for a detail view, or delete it.
3. To offer it on the Add page, add it to `catalog.json` with `repo` and `path`
   (and `"default": true` to install it on first run). `bash scripts/validate.sh`
   checks both files.

The host does not change. If adding a section ever requires editing `qml/`, the
contract is wrong. That is the property this repo exists to protect.

To publish a section without sending it here, put the same folder in a
repository of your own, as its root or a folder in it, and add it as above. A
repository with a `catalog.json` of the same shape can be added on **Sections**
as a source, so its sections appear on the Add page.

## What the host does and does not do

**Does:** the popup, the grid (half-width and full-row tiles), click-vs-hold,
page swap and back, theme via `qs.Commons` (`Style`, `Color`, `Util`), error
isolation per loader.

**Does not:** know anything about what a section controls, cache section state,
isolate sections from each other (one QML engine), or discover sections
automatically. The registry is explicit, so a half-written section cannot appear.

## Requirements

- Omarchy 4.x (Quickshell shell)

## Licence

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE): the few third-party parts it lists stay under MIT.
