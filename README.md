# OmaCentral

**The control center for Omarchy (unofficial).** One bar icon opens a panel of
tiles; **click toggles, hold opens that tile's page.** Not made by, or
affiliated with, the Omarchy project. Called **Deck** until 0.16.0.

OmaCentral is an Omarchy **plugin**. What it hosts are **sections**: plain QML
components, each installed on its own from a GitHub repository or from a folder
inside one, with its own version, update and remove. A section is not a plugin:
Omarchy never discovers it, and only OmaCentral reads it. The full interface
is in [`docs/CONTRACT.md`](docs/CONTRACT.md).

## What is in the box

OmaCentral's own sections live in this repository, one folder each, and are installed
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
| Power: profile, GPU power, temperatures and fans; the charge limit on a laptop | [`sections/power`](sections/power) | no |

Sections that start off the grid are one tap away on the Add page. Each folder
has its own README, CHANGELOG and `deck.json` (its id, title, size and version).

## Install

```bash
omarchy plugin add https://github.com/mutex-solutions/omacentral --enable
```

On first run OmaCentral installs every section above, each on its own, into
`~/.local/share/omacentral/sections/<id>/`. The panel appears in the bar as `▦`.
`omarchy plugin update mutex-solutions.omacentral` (`mutex-solutions.deck` before
0.17.0) updates OmaCentral itself; each section
is updated, or removed, from **Sections** (below).

A few sections need a one-time system step, which their page offers when it is
missing: Display's re-detect helper (a polkit action, installed with `sudo`)
and Calendar's Google sign-in through `gws`. Battery needs none since 0.2.0: it
uses Omarchy's own charge limit.

### Coming from Deck

OmaCentral was called Deck, with the plugin id `mutex-solutions.deck`, the
repository `mutex-solutions/omarchy-deck` (GitHub redirects it) and its data in
`~/.config/deck`, `~/.local/share/deck`, `~/.local/state/deck` and
`~/.cache/deck`. On its first start, OmaCentral moves a machine over by itself
(`scripts/omacentral-migrate`, logged to `~/.local/state/omacentral/migrate.log`):

- the four folders become `…/omacentral`, and the old paths stay as symlinks;
- paths and the repository URL in the registry, layout, Undo, sources and
  shared decks are rewritten, and the repository cache is renamed;
- every section from this repository is updated to code that uses the new
  paths. Audio's EQ unit moves from `deck-eq.service` to
  `omacentral-eq.service`, staying on or off as it was;
- the plugin checkout follows the new repository URL and gets a post-merge
  hook for the plugin id change (0.17.0): when the update brings the new id,
  the hook renames the bar entry before the shell reloads. OmaCentral then
  moves its own folder to `plugins/mutex-solutions.omacentral` and restarts
  the shell.

Nothing in the system needs moving: Power's and Display's helpers, their polkit
actions and the fancontrol drop-in never had "deck" in their names. A machine
that goes straight from Deck to 0.17.0 or later has no hook, so its bar entry
points at nothing. Move it by hand:

```bash
bash ~/.config/omarchy/plugins/mutex-solutions.deck/scripts/omacentral-migrate
```

What did not change: a section is still described by `deck.json` with its QML
in `deck/`, a layout is still "a deck", and share codes still start `deck1:`.
Existing sections, files and codes keep working.

### Coming from Deck 0.10 or earlier

Deck 0.10 and earlier installed each section as its own plugin
(`mutex-solutions.audio`, …); 0.11.0 carried them inside Deck. OmaCentral sets up the
new layout by itself on its next start; to do it by hand:

```bash
~/.config/omarchy/plugins/mutex-solutions.omacentral/scripts/omacentral-sections migrate
omarchy restart shell
```

It installs each section on its own (keeping which ones were on the grid),
reinstalls sections that were added from other repositories the same way, and
removes the old per-section plugins. A plugin or clone with local changes is
left alone.

### Where the icon sits

OmaCentral is enabled at the end of the bar's right section, which is the screen corner.
To move it:

```bash
scripts/omacentral-bar-position corner              # last icon, the corner (the install default)
scripts/omacentral-bar-position start               # first icon of the right section
scripts/omacentral-bar-position before omarchy.power
scripts/omacentral-bar-position show                # current order, to pick an id from
```

It wraps `omarchy bar move`, so the bar updates live. The position is stored in
`~/.config/omarchy/shell.json`, not in OmaCentral.

## Keyboard

The cursor appears when you first navigate, and follows the section id rather than
its model index, so dragging or resizing does not move focus to another control.

| Key | Action |
| --- | --- |
| Arrows or H/J/K/L | Move spatially across the actual mixed-size grid |
| Enter or Space | The tile's click action (toggle, or open when it has no toggle) |
| O | Open the selected section's page without toggling it |
| E | Begin a staged edit |
| M | Open Sections |
| A | Open Add while editing |
| S | Save the staged layout |
| Delete or X | Remove the selected tile while editing (staged until Save) |
| Ctrl+Up/Down | Move the selected tile vertically while editing |
| Esc | Cancel an input, step back a view, cancel a staged edit, or close |
| Tab / Shift+Tab | Switch to Omarchy's neighbouring panel, as in stock panels |

Text fields take over keys while focused. Escape cancels Wi-Fi credentials and
clears Tailscale search; in other forms it first leaves the editor. Up/Down scroll
long pages and manager views.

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
- **Hold a tile** to open its size choices without opening the section itself.
- A tile dropped over another one **displaces** it: the overlapped tile moves
  to the first free cells, so a `1x1` can take a cell inside a `2x2` or `2x1`
  area. This is what makes a 2x2 block of four individual `1x1` tiles possible.
- **`×`** removes a tile; **Save** writes the layout; **Cancel** discards it.
  **+ Add** lists every installed section, on the grid or not.
- Choosing a size keeps the tile's cell if the new size fits, otherwise it
  finds the first free cells.

Positions are stored per section as `col`/`row` in
`~/.config/omacentral/layout.json`; the linear `order` is only the seed for tiles
that have never been placed. Sections already on the deck are listed on the
add page too, so choosing a size resizes in place. A custom tile keeps its own
buttons clickable in edit mode; drag it by the grip in its top-left corner.

A registry entry marked `"hidden": true` is only a default: it can be placed
from the add page and stays instantiated either way so its page is reachable.

Edit only arranges what is installed. More sections, ready-made decks and
decks other people share are on **Sections → Get & share**.

## Sections and sharing

**Sections** (header, next to Edit) has two tabs. A dot on the bar icon and on
the Sections chip says one of them has something for you: an update, or
something new or changed in a link you follow. OmaCentral checks once a minute after
the shell starts and whenever you press **Reload**; nothing else goes to the
network.

### Installed

OmaCentral, then every section on its own row: its version, **where it came from**
(via a link or code you got it from, or a GitHub link you installed it from)
and whether its repository has something newer. A section is only offered an
update when **its own folder** changed, so two sections from one repository
update independently.

- **Update** installs that section's latest copy. A copy edited by hand is
  refused (`omacentral-sections update <id> --force` drops the edits).
- **Remove** deletes the section and its place on the grid.
- **Install from a GitHub link**: one section from a repository, or a folder in
  one (second field, or a `…/tree/main/<folder>` link). It starts hidden; place
  it from Edit → + Add.

Where a section came from is kept: one the link no longer lists says "no longer
listed", one whose link you unfollowed says "source removed". Both stay
installed and keep updating from their own repository.

Each repository is fetched once into `~/.local/share/omacentral/repos/` (a bare
cache), and each section's folder is copied from it into
`~/.local/share/omacentral/sections/<id>/`. `~/.config/omacentral/sections.json` records the
repository, folder, commit, version and origin (`via`). If the id is already
taken by another section, the new one becomes `<owner>.<id>`. Private
repositories work through your `gh` login.

### Get & share

Everything shared is a **deck**: a list of sections, and usually where each one
goes. It travels as

- a **code**, like a crosshair code in a game: `deck1:…`, a few hundred
  characters with every section, its place and where to get it. **Copy code**
  puts yours on the clipboard; paste it in a chat.
- a **link**: a repository, a folder in one, a file in one (`…/blob/…`), a
  gist, or any `https://` address of a deck or a `catalog.json`.
- a **file**: **Save as file** writes yours to `~/.config/omacentral/deck-layout.json`.

Paste any of them into **Get a deck** and press **Open**. Nothing changes until
you choose; the preview shows

- which decks it offers, when there are several (a repository with a
  `catalog.json` offers each preset it lists, and all its sections as one more),
- the deck's main page, small: tiles you would not get are faint, new ones are
  in the accent colour,
- every section, ticked or not: "you have it", or "new · from owner/repo",
  "on their page" or "extra, starts hidden". Untick anything you don't want.
- **Use their layout** (arrange your main page like theirs; **Undo** puts yours
  back) or **Only add the sections** (your page stays; new ones start hidden),
  with what moves, shows and hides, and a warning when it replaces changes you
  made since you last applied a deck.

One button does it: **Get 2 sections and apply**. A link you get something from
is **followed**: Reload checks it, a new section shows as **new** and a deck you
applied that changed shows as **updated**, and **Review** opens the preview again.
**Unfollow** keeps what you got. OmaCentral's own link is always followed; it offers
Default, ThinkPad P1 Gen 7, XPS 13, Connectivity block and all of OmaCentral's
sections.

```bash
S=~/.config/omarchy/plugins/mutex-solutions.omacentral/scripts/omacentral-sections
$S code "My deck"                        # your deck as a code
$S open deck1:H4sI…                      # the preview, as JSON
$S open acme/omacentral-setups --path desk     # a link (followed ids work too: open deck)
$S get deck1:H4sI… --layout              # get the ticked-by-default sections and apply
$S get deck --deck p1-gen7 --layout      # one of OmaCentral's own decks
$S get acme/omacentral-extras --deck '*' --take sky,moon   # only some sections, no layout
$S unfollow acme-extras
omarchy-shell mutex-solutions.omacentral share 'deck1:H4sI…'   # open it in the panel
```

A deck file is what Save as file writes (`kind: "deck-layout"`, a `title`, and
each section's `repo`, `path`, `section`, `span`, `rows`, `col`, `row`; `extra:
true` for one without a place). A `catalog.json` lists `sections` and, under
`presets`, deck files; see [docs/CONTRACT.md](docs/CONTRACT.md).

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

## Localization

`i18n/en.json` is the fallback catalog. OmaCentral reads it through Omarchy's
`Translations` service, so adding another language as `i18n/<code>.json` follows
Setup > Language without a shell restart. Keep new display strings in the catalog
and their lookups inside QML bindings.

## Licence

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE): the few third-party parts it lists stay under MIT.
