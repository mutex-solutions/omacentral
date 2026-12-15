# OmaCentral Section Contract v1

OmaCentral is an Omarchy plugin. What it hosts is a **section**.

That distinction matters because both words are already spoken for:

| Term | Means | Owned by |
| --- | --- | --- |
| plugin | a directory with `manifest.json`, discovered by Omarchy | Omarchy |
| section | a QML component in a folder described by `deck.json`, installed into OmaCentral on its own | OmaCentral |

A section is not a plugin. It has no manifest, Omarchy never discovers it, and
it cannot be installed with `omarchy plugin add`. Only OmaCentral reads it.

The host (`qml/Panel.qml`) lays out tiles, owns gestures, and swaps pages. It
never imports a system service. Everything it knows comes from the section.

## A section folder: deck.json

A section is a folder, either a whole repository or a folder inside one. It
describes itself in `deck.json`:

```json
{ "version": "1.2.0",
  "sections": [
    { "id": "weather", "title": "Weather", "icon": "☀", "description": "Today and tomorrow",
      "file": "deck/Section.qml", "page": "deck/Page.qml", "span": 2, "rows": 1 } ] }
```

| Key | Type | Default | Meaning |
| --- | --- | --- | --- |
| `version` | string | required | the folder's version, shown on **Sections** |
| `id` | string | required | unique within OmaCentral; also the name used by the `toggleSection` IPC call |
| `title` | string | `id` | the page header |
| `file` | string | required | section component, relative to the folder |
| `page` | string | none | detail page, relative to the folder; omit for no page |
| `span` | `1`, `2` or `4` | `2` | default width: 1 is a square and renders icon-only, 2 is half width, 4 is a full row |
| `rows` | `1` or `2` | `1` | default height; 2 makes the 2x2 cluster tile |
| `hidden` | bool | `false` | installed but off the grid until placed |
| `icon`, `description` | string | none | shown on the Add page before the section has loaded |

A folder may offer several sections (Connectivity also offers Airplane); each is
installed on its own, with its own copy of the folder. A folder without
`deck.json` still works: `deck/Section.qml` is the section, `deck/Page.qml` its
page, and the id is the folder's name.

A section only uses files inside its folder: it is copied on its own, so `../`
out of the folder does not exist once installed.

## The registry

`~/.config/omacentral/sections.json` lists every installed section, OmaCentral's default
ones included. `scripts/omacentral-sections` writes it; OmaCentral only reads it. Each entry
is the `deck.json` entry with absolute paths, plus where it came from:

| Key | Meaning |
| --- | --- |
| `file`, `page` | absolute, under `~/.local/share/omacentral/sections/<id>/` |
| `repo`, `path` | the GitHub repository and the folder in it (empty for the root) |
| `section` | which section of that folder's `deck.json` |
| `version`, `commit`, `tree` | what is installed: the folder's version, the commit, and the folder's git tree, which is what Update compares |
| `via` | how it got here, kept across updates: `{type:"source", source, name}` (a followed link), `{type:"share", name}` (a code or file), or `{type:"github"}` |
| `importedAt` | when it was first installed |

The registry is explicit. Nothing is scanned, so a half-written section cannot
appear in the panel. A registry without `"version": 2` is from an older OmaCentral;
OmaCentral runs `omacentral-sections migrate` once to bring it over.

## Shared decks and catalog.json

A link someone shares is a repository (or a folder in one, or an https address)
with either a deck file (below) or a `catalog.json`:

```json
{ "name": "Acme extras",
  "sections": [ { "id": "sky", "title": "Sky", "icon": "☁", "description": "Clouds",
                  "repo": "https://github.com/acme/omacentral-extras", "path": "sections/sky",
                  "section": "sky" } ],
  "presets": [ { "id": "desk", "file": "presets/desk.json" } ] }
```

`sections` are what can be imported; each names a repository and folder, not
necessarily the source's own. `section` picks one of several sections in that
folder. `presets` are layout files relative to the catalog, in the format
`omacentral-layout export` writes (`kind: "deck-layout"`, `title`, `description`,
`order`, `sections: [{id, title, repo, path, section, span, rows, col, row}]`).
A link with a catalog offers each preset as a deck, plus all its sections as one
deck without a layout. A link to a deck file offers that deck. A share code
(`deck1:` + base64url of gzipped compact JSON) carries one deck the same way.
Getting a deck installs only the sections ticked in its preview, then, if
asked, applies its layout; it never installs anything to apply a layout.

## Section.qml

Required:

| Member | Type | Meaning |
| --- | --- | --- |
| `active` | bool | on or off; drives the tile's accent colour |
| `canToggle` | bool | optional, default true; false makes click/Enter open the page even if a `toggle()` exists (used by wired-only Network sections with no Wi-Fi station) |
| `label` | string | tile title |
| `detail` | string | tile second line |
| `icon` | string | glyph |
| `toggle()` | function | optional: what a click does. **Omit it when the section has no single on/off** (Display arranges several monitors); OmaCentral then treats a click as "open the page", so the gesture is never dead. |
| `tileComponent` | `Component` | optional: a body for every size |
| `tileCompact` | `Component` | optional: the 1x1 body, falling back to `tileComponent` |
| `tileHalf` | `Component` | optional: the 2x1 body, falling back to `tileComponent` |
| `tileFull` | `Component` | optional: the 4x1 body, falling back to `tileComponent` |
| `tileSquare` | `Component` | optional: the 2x2 body, falling back to `tileComponent` |
| `notice` | object | optional: `{ severity: "info" \| "urgent", title, detail }`; OmaCentral draws it in the shared strip |

## Page.qml

| Member | Type | Meaning |
| --- | --- | --- |
| `section` | var | injected: the live section instance |
| `host` | var | injected: `{ open, close(), notify(text), openStock(id) }` |
| `keyboardEditing` | bool | optional: true while one of the page's text inputs owns focus; OmaCentral stops intercepting keys so arrows, Enter, Tab and characters reach the editor |

A custom body that draws its own icon should put it in the same fixed cell as
OmaCentral's default body: a cell `Style.space(28)` wide, `Style.space(12)` in from
the tile edge, with the glyph centred in it, and the text column starting
`Style.space(8)` after the cell. Anchoring text to the glyph's own edge makes
the column move with the glyph's width, and glyphs from different fonts differ
by several pixels. Colour the glyph accent only when `active`.

Prefer glyphs from one family (Material Design in Nerd Fonts). Mixing Unicode
symbols with Nerd Font glyphs gives icons of visibly different size and weight.

A custom body owns its own clicks. While the deck is in edit mode the host
gesture sits above it, so the tile can still be dragged and held. A body with its
own hold declares `signal holdStarted()` and `signal holdEnded()` and emits them
around the hold; the host then draws the same progress hairline as on any tile.
To open a page, declare `signal pageRequested(string sectionId)` and emit it with
`""` for the current tile. A composite body (for example the Connectivity radios)
may emit a registered section id instead. OmaCentral handles this inside the originating
panel: **never call global `openSection` IPC from a tile**, because that can choose
another monitor's OmaCentral instance. A section with none of the four size components
gets OmaCentral's default body: icon, title and detail, or icon and title at 1x1.

A page taller than the room the screen leaves scrolls inside the card. OmaCentral
draws a position mark in a gutter it reserves only while the page scrolls, and
the page does not need to do anything about it. A page must not assume a fixed
height, and any control that tracks a drag (a slider) must set
`preventStealing: true` on its MouseArea, or the page's scrolling takes the
grab when the pointer wanders vertically and the drag stops.

The page renders content only. The host draws the back button, the title, and
the frame. A page that draws its own back button is a contract violation.

**A wider card.** A page that needs room (the calendar's month next to its
agenda) declares `preferredWidth` (`real`, pixels — use `Style.space(n)`). While
that page is open the panel widens to it, capped to the screen; without it, and
for every other view, the card stays 380 wide. Lay the page out for its actual
`width`, which is smaller on a narrow screen.

**Views inside a page.** A page that has views of its own (Audio opens an
equalizer, which opens a sources page) must not draw a second breadcrumb or
back button. It declares them and the host draws them:

| Member | Type | Meaning |
| --- | --- | --- |
| `trail` | `var` (array of strings) | the labels below the page title, outermost first; empty at the top view |
| `canGoBack` | `bool` | true while a nested view is showing |
| `goBack()` | function | one step up; the host calls it for the back button, Esc and the `back` IPC call |
| `goTo(i)` | function | jump to a crumb: `-1` is the page's top view, `0` the first label in `trail` |

With none of these declared, back closes the page, as before. The header shows
`Title > Equalizer > Sources`, each earlier label clickable. Changing the source or
trail resets the page's scroll position, so a nested view never inherits a previous
view's hidden toolbar.

`host.notify(text)` shows a temporary info notice on the grid (3.2 seconds); an
urgent section notice still takes precedence. It is not a substitute for inline
error text on a page that remains open. `host.openStock(id)` focuses OmaCentral's current
screen and waits for Hyprland before using Omarchy's focus-routed stock summon, so
the stock panel opens on the originating display. It returns false if that request
cannot be started; a failed focus dispatch does not open a panel elsewhere.

`host.open` is whether the page is actually on screen: the panel is open and
the page has not been closed. Anything with a running cost (a capture meter, a
poll, a busy-loop animation) must bind to it rather than to its own existence.
A page is loaded once and kept while the panel opens and closes, so
`Component.onCompleted` alone is the wrong lifetime.

**State lives in the section, never in the page.** The page is handed the same
instance the tile reads, so the two cannot disagree. Anything that must survive
closing the page belongs in the section.

## Gestures

| click | hold |
| --- | --- |
| `toggle()`, or opens the page when the section has no toggle | opens the page, when the registry entry has one |

In edit mode, click never toggles. A hold opens the tile's size chooser instead;
moving far enough to drag cancels the hold.

A hold never toggles. A tap shows no hold indicator: the progress hairline is
attached 180 ms after the press begins, so short presses show nothing at all.

## Lifecycle

- Sections load when the plugin loads and stay mounted. Local state, such as a
  password field or a scroll position, survives closing the panel.
- Pages load when held and are destroyed on back. They derive everything from
  `section`, not from their own memory.
- A section that fails to load is skipped and logged. It must not take the panel
  or the bar down with it.

## What the host guarantees

Theming through `qs.Commons` (`Style`, `Color`, `Util`), the grid, gestures,
page chrome, and error isolation per loader.

## What it does not guarantee

- **Process isolation.** One QML engine, so a crashing section can take the
  panel with it.
- **Cross-section messaging.** Sections must not talk to each other.
- **Discovery.** The registry is explicit: a section is listed, not scanned.

## Page layout conventions

Taken from Apple's Wi-Fi and Bluetooth screens (Apple Support's Wi-Fi status
menu; macOS System Settings, Bluetooth), adapted to OmaCentral's dark theme and to
omaudiopanel's row layout: rows, not cards.

```
[<-]  Title                        [toggle]     header: back, title, master switch
---------------------------------------------
SECTION LABEL                                    small caps, muted
  (*)  item name                   trailing     one row per item
  ( )  item name                   trailing
```

Rules that carry across every page:

- **The master toggle lives in the header**, not as a row. Apple puts Wi-Fi and
  Bluetooth on/off there, and it keeps the list about choices, not state.
- **Grouped sections with small caps labels** (`Known Network`,
  `Other Networks`, `My Devices`, `Nearby Devices`), not one flat list.
- **The connected item is marked by its leading icon**, filled in the accent
  colour. The right edge is reserved for status: lock, signal, battery.
- **Secondary status sits on the row's second line** (`Connected, 78%`), not in
  another column.
- **Actions are explicit**: a `Connect` button on a nearby device, a spinner
  while scanning. Never "click anywhere and hope".
- **An empty group says so** (`No devices`) rather than disappearing, so the
  user knows it is empty rather than missing.
- **A footer action** (`Open Omarchy network settings...`) is the escape hatch to
  the full system UI for the long tail we do not implement.

## Minimal example

```qml
// sections/example/deck/Section.qml
import QtQuick

Item {
  property bool active: false

  readonly property string label: "Example"
  readonly property string detail: active ? "on" : "off"
  readonly property string icon: "◇"

  function toggle() { active = !active }
}
```

Described in `deck.json` next to it:

```json
{ "version": "0.1.0",
  "sections": [ { "id": "example", "title": "Example",
                  "file": "deck/Section.qml", "page": "deck/Page.qml", "span": 4 } ] }
```
