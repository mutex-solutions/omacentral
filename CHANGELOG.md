# Changelog

## 0.17.0

**The plugin id is now `mutex-solutions.omacentral`.** The bar entry, IPC
target (`omarchy-shell mutex-solutions.omacentral …`) and plugin folder
(`~/.config/omarchy/plugins/mutex-solutions.omacentral`) follow.

- A machine on 0.16.x moves over by itself. `omarchy plugin update` (or
  Update on the Sections page) fast-forwards. The post-merge hook that 0.16.0
  installed renames the bar entry, in place and with its settings, before the
  shell reloads. OmaCentral starts under the new id, moves its folder and
  restarts the shell.
- A machine that jumps from Deck (0.15 or earlier) straight here has no hook,
  so its bar entry names an id that no longer exists. Run
  `bash ~/.config/omarchy/plugins/mutex-solutions.deck/scripts/omacentral-migrate`
  once (sysadmin's `install.sh` does).

## 0.16.0

**Deck is now OmaCentral, the control center for Omarchy (unofficial).**
Repository `mutex-solutions/omacentral` (GitHub redirects the old
`omarchy-deck`). Data in `~/.config/omacentral`, `~/.local/share/omacentral`,
`~/.local/state/omacentral` and `~/.cache/omacentral`. Commands are
`scripts/omacentral-sections`, `omacentral-layout`, `omacentral-bar-position`,
`omacentral-add-section` and `omacentral-registry`.

- **Machines that ran Deck move over by themselves** (`scripts/omacentral-migrate`,
  started on the first load, logged to `~/.local/state/omacentral/migrate.log`):
  - the data folders move, and the old paths are left as symlinks;
  - paths and the repository URL inside the registry, layout, Undo, sources and
    shared decks are rewritten, and the repository cache is renamed;
  - this repository's sections are updated, and Audio's EQ unit is renamed;
  - the plugin checkout follows the new URL and gets a post-merge hook.
  Every script moves the data first, so nothing starts afresh beside the old
  folders.
- **The plugin id is still `mutex-solutions.deck` in 0.16.0.** Omarchy's bar
  finds a widget by its manifest id and keeps no former id, so changing it in
  the same update would leave old machines with nothing in the bar. 0.17.0
  changes it, and the hook installed here renames the bar entry during that
  update. OmaCentral then moves its folder to `plugins/mutex-solutions.omacentral`.
- The scripts and the panel find their own folder instead of assuming
  `plugins/mutex-solutions.deck`. The host's own update uses that folder name.
- Old repository URLs (codes, links, registry entries, followed sources) match
  the new repository.
- Unchanged on purpose: `deck.json` and `deck/` in a section, "deck" as the
  word for a layout, `deck1:` share codes, Audio's PipeWire node names, and
  the Power and Display helpers and polkit ids (they never had "deck" in them).
- Every section gets a patch release for its new paths and names. Power
  0.4.1 also offers **Update system helpers** when the installed helpers are
  older than the section's.

## 0.15.1

Found by updating the mini PC from the Sections page itself.

- **Copies that are a published version are that version.** Sections updated
  by copying their files (by hand or by a script) did not match what the
  registry recorded, so every one read as "edited" and Update was refused. Deck
  now looks the files up in the repository's history; when they are exactly
  what was published at some commit, it records that commit and version. Only
  files that match nothing published count as edits. On the mini PC all eleven
  sections turned out current, and its hand-copied Battery moved to Power by
  itself.
- **Restart notice after Deck updates.** `omarchy plugin update` reloads
  plugins, but Qt keeps the loaded page code until the shell restarts, and the
  reload also closed the page with its "Restart shell" note. The Sections page
  now knows which Deck it is (`codeVersion`, kept equal to manifest.json by
  validate.sh) and shows "Deck 0.15.1 is ready" with **Restart shell**
  whenever the installed one is newer. The note stops before the button.

## 0.15.0

**Battery is now Power** ([sections/power](sections/power/CHANGELOG.md)): power
profile per source on every machine, GPU modes, temperatures and fans, and the
charge limit where there is a battery.

- **Sections can move.** `scripts/deck.jq` keeps a table of renamed sections
  (the first: `sections/battery` → `sections/power`). Everything that matches
  sections (presets, codes, links, followed catalogs, the registry) reads the
  old place as the new one, and installing the old place installs the new.
- An installed section that moved is moved over by Deck once its repository is
  fetched (`status`, `poll`, `migrate`): installed under its new id, given the
  old one's place on the main page, shown or hidden as it was, size, origin and
  first-import time, also in the applied deck's snapshot and Undo; then the old
  folder goes. A copy edited by hand is kept, shows **Update → Power v0.3.0**,
  and `update <id> --force` moves it.
- **Replace my copy.** Updating a section changed on this machine was
  refused with "update with --force", which only a terminal could do. The
  row now offers **Replace my copy** (in the warning colour) after such a
  refusal, which updates with `--force`; the note says what it discards.
- `deck-sections` takes its lock once per process (a subshell no longer waits
  on its parent).
- Presets: P1 Gen 7 places Power where it placed Battery.
- `check-upstream.sh` checks `omarchy-powerprofiles-set` and
  `omarchy-powerprofiles-list`, which Power relies on.

## 0.14.1

UI polish, same look. No new colours: only the theme's accent, foreground and
urgent.

- **Audio equalizer** (Audio's CHANGELOG): bands sorted by frequency; aligned
  frequency / gain / Q columns, the type as quiet click-to-cycle text, remove
  on hover with a 24 px target; a taller graph with dB labels clear of the
  curve and a dot per band; New profile and Delete moved apart.
- **Tile subtitles** made of " · " parts drop whole parts from the end until
  they fit, so a value is never cut in half ("2 displays · 130 …" now reads
  "2 displays · 130 Hz" or "2 displays"). Calendar tiles get a heading
  (Calendar 0.4.1); Sessions uses " · " (Sessions 0.2.1).
- **Bigger hit targets.** Every 20 px chip in the grid editor, the Add page
  and the Sections page now answers over 26 px.
- **Sections page:** Remove appears when the row is hovered (it was a full
  chip on every row) and still asks "Confirm remove". It keeps its place, so
  Update never shifts.
- **One primary per view.** In Edit mode Save stays the one filled button;
  Add and the per-row size chips are plain outlined chips now, like Cancel,
  Install and ×, instead of accent ones competing with Save.
- Wi-Fi, Bluetooth and Display page polish are in those sections' CHANGELOGs.

## 0.14.0

**The November release candidate, on top of 0.13.0.** Work that had waited on
`deck/release-candidate-2026-11` since 2026-11-10, replayed onto 0.13.0 with
linear history, then brought up to **Omarchy 4.6.1**: sections now go through
Omarchy's own models and commands where 4.6 grew them (Wi-Fi joins through
`omarchy-network-wifi`, which also fixes enterprise joins that 4.6 broke;
Display saves through Omarchy's monitor helpers, so Omarchy's monitor panel and
Deck edit the same settings; Battery drives `omarchy-battery-limit`).
`scripts/check-upstream.sh` now asserts every stock member and command a section
uses. Sections that change: Audio 0.9.0, Battery 0.2.0, Bluetooth 0.3.0,
Calendar 0.4.0, Connectivity 0.2.0, Display 0.6.0, Lid Awake 0.3.0, Night light
0.1.2, Sessions 0.2.0, Tailscale 0.3.0, Wi-Fi 0.3.0 (each folder's CHANGELOG
has the details). Deck itself:

- Edit-mode holds open the tile's size chooser for default and custom bodies;
  dragging still cancels the hold. Removed the vague "Pick a control, then a size"
  helper text from the catalog.

- Square previews now appear for sections providing `tileSquare` as well as
  `tileComponent`; Calendar's real 2x2 body is no longer hidden by the size picker.

- `host.openStock(id)` confirms focus on Deck's current screen before using
  Omarchy's focus-routed summon. Omarchy settings and stock-page fallbacks stay on
  the originating display, without cross-plugin widget enumeration.
- **Custom pages stay on the originating monitor.** Custom tiles and composite
  radios emit `pageRequested(sectionId)` to their own Tile instead of calling
  global `openSection` IPC, which could select another screen's Deck instance.
- Optional `canToggle: false` makes click/Enter open a page even when a section
  has a toggle, for wired-only Network sections with no Wi-Fi station.
- **Keyboard navigation.** Arrows/HJKL move spatially over the real mixed-size
  grid, with a stable section-id cursor and visible focus ring. Enter/Space
  activates, O opens the page, E enters edit mode, M opens Sections, A adds,
  S saves, Delete removes a staged tile, and Ctrl+Up/Down reorders. Text fields
  suspend the host cursor; Tab keeps Omarchy's panel switching.
- Nested navigation resets page scroll on source/trail changes, so Back cannot
  reveal a page with its own toolbar scrolled offscreen.
- `host.notify()` now shows a temporary info notice; urgent section notices keep
  precedence.
- Added `GridNav.js` tests, plain-text display sinks, accessible tile actions,
  reduced-motion-aware animations, and English translation catalogs with live
  language bindings.
- **M** opens Sections through 0.13.0's `openManage()`, so it lands on the
  Installed tab like the bar chip does.
- Carried onto 0.13.0's rewritten Sections page: its text fields report
  `keyboardEditing`, so the grid cursor stands down while you type, and Escape
  leaves a field. That page's own labels are not in the translation catalog yet.

## 0.13.0

**Share a deck like a crosshair code.** The Sections page has two tabs:
Installed, and Get & share. Sources and presets are one thing now, a deck: a
list of sections and, usually, where each goes.

- **Copy code** puts your deck on the clipboard as `deck1:…` (a few hundred
  characters). **Save as file** writes it as a file.
- **Get a deck:** paste a code or a link (a repository, a folder, a `…/blob/…`
  file, a gist, an https address) and **Open**. The preview shows the decks it
  offers, a small grid of the chosen one, and every section ticked or not; pick
  **Use their layout** or **Only add the sections**, then one button gets it.
  Applying a layout never needs anything you did not tick; **Undo** puts your
  page back.
- **Following:** a link you get something from is followed. Reload shows new
  sections and changed decks there; **Review** reopens the preview. Deck's own
  link offers Default, ThinkPad P1 Gen 7, XPS 13, Connectivity block and all
  its sections.
- **Installed:** each section says where it came from (via a link, a code, or a
  GitHub link) and keeps it across updates; one its link dropped, or whose link
  you unfollowed, says so. Installing from a link starts the section hidden.
- **Polling:** once a minute after the shell starts, and on Reload; one fetch
  per repository. The result is kept in `~/.cache/deck/status.json`, and a dot
  on the bar icon and the Sections chip says when there is something to see.
- **Edit** only arranges installed sections; its presets row, share block and
  GitHub field moved to Sections.
- Scripts: `deck-sections code | open | get | unfollow | refresh | status |
  poll`; `deck-layout plan | apply | undo | export` (`apply --exclude`, and
  `import` no longer installs). IPC: `share <code|link>`, `manageTab <tab>`.

## 0.12.0

**Every section is its own again.** Each one is installed, versioned, updated
and removed on its own, whether it comes from a whole repository or a folder
inside one. The code stays in one repository; what changed is how it is
installed.

- **One folder per section.** Sections are copied into
  `~/.local/share/deck/sections/<id>/` from a bare cache per repository
  (`~/.local/share/deck/repos/`). `~/.config/deck/sections.json` lists every
  section, Deck's own included, with its repo, path, commit and version.
- **`deck.json` per folder** gives a section its id, title, size and its own
  version. Deck's root `sections.json` is gone; `catalog.json` lists Deck's
  sections by repo + path, and `"default": true` installs them on first run.
- **Updates per section.** A section has an update only when its own folder
  changed upstream. One fetch per repository serves all its sections. Update
  refuses a copy edited by hand (`--force` drops the edits).
- **Sections page:** Deck, then one row per section with its version, origin,
  Update and Remove. A removed default section stays on the Add page.
- **Add from GitHub** has a second, optional field for the folder inside the
  repository (both on Sections and on the Add page); `installPath` does the same
  over IPC.
- **Sources are catalogs, and say so.** Each shows how many sections it lists
  and how many are installed, with **Apply** (install all that are missing),
  **Refresh** and **Remove** (installed sections stay). A source can be a
  repository, a folder in one (`--path`, or a second field), or an https
  address; it takes the catalog's own `name`. **Reload** refreshes every source.
- **Migration** is automatic: Deck runs `deck-sections migrate` when the
  registry is from an older Deck. 0.11.0's sections, the old per-section
  plugins, and sections added from repositories (0.11.0's full clones) are all
  reinstalled the new way, keeping the grid.
- **Presets and exported layouts** name each section's repo and folder, so
  importing one reinstalls anything missing.

## 0.11.0

**One repository.** The sections that lived in eleven repositories of their own
(audio, battery, bluetooth, calendar, connectivity, display, lid-awake,
nightlight, sessions, tailscale, wifi) are folders under `sections/` now, with
their history. Installing Deck installs all of them; updating Deck updates all
of them.

- **Built in, not bundled.** `sections.json` lists the twelve built-in sections
  (connectivity also ships Airplane) with paths inside this repository.
  `install-bundle.sh` is gone: `omarchy plugin add …/omarchy-deck` is the whole
  install. Wi-Fi, Bluetooth, Tailscale, Connectivity, Airplane and Battery
  start hidden; place them from the Add page.
- **Apache License 2.0.** Deck and every section are relicensed from MIT to
  Apache-2.0 (`LICENSE`, `manifest.json`). `NOTICE` lists the third-party parts
  that stay under MIT: the calendar's Google backend and the Tailscale mark.
- **Presets.** The Share area of the add page lists layouts shipped in
  `presets/` (Default, ThinkPad P1 Gen 7, XPS 13, Connectivity block); one
  press applies one in Edit mode. `deck-layout presets` lists them and
  `deck-layout import <name>` takes a preset by name.
- **Sections are no longer bar widgets.** Each section's `manifest.json` and
  `Panel.qml` are removed: Omarchy installs one plugin per repository, so a
  folder cannot be one. Lid Awake's indicator-cluster installer
  (`sections/lid-awake/install.sh`) still works from the folder.
- **Two registries, merged.** `~/.config/deck/sections.json` holds only the
  sections added on top of the built-in ones. A built-in id always wins, so the
  entries the old installer wrote stop mattering; `deck-sections migrate` drops
  them, keeps whether each was on the grid, and removes the old per-section
  plugins (a clone with local changes is kept).
- **repo + path.** A section added from GitHub can live in a folder of its
  repository: `deck-add-section <url> --path sections/weather`, a
  `…/tree/<branch>/<path>` link, or `"path"` in a catalog entry. It is cloned
  once per repository into `~/.local/share/deck/sources/<owner>/<repo>`, not
  installed as an Omarchy plugin, and updated with `git pull`. Sections without
  a manifest are versioned by commit.
- The Sections page shows the built-in sections as one Deck row; Remove is only
  offered for added sections and deletes their clone.
- `scripts/deck-registry` prints the merged registry for the shell helpers.
- `scripts/validate.sh` checks every registered file, refuses a manifest inside
  a section folder, and runs the sections' tests.
- Lid Awake installs its `agent-mode` helper from the section on load (the bar
  widget used to). Battery's helper command points at wherever Deck is installed.
- The 2026-11 release candidate of each section is kept on the
  `deck/release-candidate-2026-11` branch of this repository.

## 0.10.6

- **`scripts/deck-bar-position`** places the bar icon: `corner`, `start`,
  `before <id>`, `after <id>`, or `show`. A wrapper over `omarchy bar move`
  that enables Deck in the right section first if it is not in the bar.
- `install-bundle.sh` passes `--yes` to `omarchy plugin add`. Omarchy 4.5 asks to
  confirm a third-party plugin and refuses when there is no terminal to ask in, so
  the bundle stopped at the first plugin it had to add.

## 0.10.5

Merges this laptop's work with 0.10.2 from the other device. Both added
`preferredWidth`; the other device's version is kept.

- **Calendar joins the bundle and the catalog**, as a 4x1 tile.
- The notice strip shows an urgent notice before an info one. It used to show
  whichever section came first, so an info notice could hide an urgent one.
- A custom tile body can report its hold (`holdStarted`, `holdEnded`) and gets the
  same progress hairline. Sessions, Audio, Display and Calendar do.
- The Sections page has the same back arrow as every other page, and the `back` call
  leaves it. It only had the Deck crumb.
- Install and Add source say what is missing when their field is empty. They did nothing.

## 0.10.2

- **Wide pages.** A page can declare `preferredWidth` (docs/CONTRACT.md) and
  the panel widens to it while that page is open, capped to the screen. The
  calendar's month + agenda uses it (860); every other view keeps 380.

## 0.10.1

- **Universal back for nested pages.** A page can declare `trail`,
  `canGoBack`, `goBack()` and `goTo(i)` (docs/CONTRACT.md). The header's back
  arrow, Esc and the `back` IPC call then step up one view instead of closing
  the page, and the header shows clickable crumbs (`Audio > Equalizer`).

## 0.10.0

- **Section management.** A **Sections** button in the header opens a page
  that lists every installed section with its version and whether it is the
  latest on GitHub (`latest`, `v0.1.1 to v0.1.2`, `ahead of GitHub`, `could not
  check`, `edited here` for a clone with local changes). **Reload** re-reads
  the registry and re-checks every version. **Update** runs
  `omarchy plugin update` and refuses a clone with local changes; **Remove**
  (asks twice) takes the section off the deck and leaves the plugin installed,
  so it can be added back. After an update the page offers **Restart shell**.
- **Install from a GitHub link** is now on that page as well as under
  Edit > Add.
- **Section sources.** A source is a catalog: a `catalog.json` in a GitHub
  repository, or any https address returning the same shape. Add and remove
  them on the page; their entries join the bundled catalog on the Add page. The
  bundled catalog is always present and cannot be removed. Stored in
  `~/.config/deck/section-sources.json`, fetched into
  `~/.config/deck/catalog-extra.json`.
- New `scripts/deck-sections` does the work (`list`, `check`, `update`,
  `remove`, `sources`, `source-add`, `source-remove`, `sync`) and prints one
  JSON object per call. New IPC: `manageSections`.

## 0.9.2

- **Pages show that they scroll.** A page was capped at a fixed 420 px with its
  scrollbar hidden, so anything past the fold (the whole Audio equaliser, the
  Wi-Fi list, the Add page's sharing controls, the second extra canvas row)
  looked missing. The cap now follows the room the screen leaves, and a thin
  position mark sits in a gutter that is reserved only while the page scrolls.
  The card has the same mark for the Add and canvas views.
- **Tile text lines up.** The default tile body anchored its text to the glyph's
  right edge, so the text column moved with the glyph's width and font. The
  glyph now sits in a fixed cell (`Style.space(28)`, in `Style.space(12)` from
  the edge) and custom bodies are asked to use the same one.
- **A press can be abandoned.** Pressing a tile, sliding off it and releasing
  no longer toggles it or opens its page.
- **Bigger remove target.** The x on a tile keeps its small disc but has a
  hit area 12 px larger, for touch.
- **Short pages are no longer padded.** The 180 px floor on the card now only
  guards the first, empty frame, so Night light and Lid Awake end under their
  last line.
- **Size previews are the real size.** They used a 6 px gap and took 16 px off
  the width, so the 4x1 preview ended short of the edge. They now use the
  deck's own gap and unit.
- **Add page.** "On the grid" is no longer repeated under every name, and the
  intro line fits instead of ending in an ellipsis.
- **Save is the primary action** in edit mode (filled), and the canvas label
  matches the DECK label.
- `layout.json` is written to a temporary file and renamed, so a crash
  mid-write cannot leave it empty. `firstFreePlace` no longer returns a
  position on top of another tile when the grid is full, and the unreachable
  null check after it is gone.

## 0.9.1

- **Edit mode is position-only.** A press in edit mode never starts the hold
  gesture and a release never toggles or opens a page. The host gesture covers
  custom bodies again, so their controls are not clickable while arranging;
  the grip is the visual hint, not the only drag area. Dragging still works
  anywhere on the tile.
- This corrects 0.9.0's "custom tiles stay interactive while editing", which
  made a hold-to-drag release open the section page. Outside edit mode custom
  bodies are fully interactive and their 450ms hold opens the page.

## 0.9.0

- **Editing is staged.** Entering Edit snapshots the layout. Adding, removing,
  moving, resizing and canvas rows update the preview but do not write
  `layout.json`. The header now has **Save** and **Cancel**; Save writes, Cancel
  restores. Clicking outside the panel or pressing Esc while editing restores
  the snapshot and leaves edit mode.
- **Custom tiles stay interactive while editing.** The host drag no longer
  covers a custom body: its own buttons (audio slider and mute, connectivity
  radios, page taps) still work. Drag a custom tile by the grip in its top-left
  corner.
- The add page's Done is now **Grid** and returns to the staged deck; it does
  not discard or save.
- Registry changes from installing a plugin are immediate; only the layout is
  staged.

## 0.8.2

- The empty canvas exists **only in edit mode**. Leaving edit collapses the
  deck back to its content; the rows return when Edit is pressed again.
- In edit mode **every empty cell** is drawn as a faint square, not just the
  added rows: gaps left by free placement are visible places to drag a tile
  into. Cells under a tile stay hidden.

## 0.8.1

- **Empty canvas rows.** In edit mode, Canvas has `+ 1 row` and `- 1 row`. Each
  added row is four faint empty cells at the bottom of the grid, so a tile can
  be dragged down even when the content already fills the canvas. Click twice
  for two rows.
- `extraRows` is stored in `layout.json` and carried in shared decks.
- The Canvas control sits above the grid, so it is visible without scrolling
  past the tiles.

## 0.8.0

- **The grid is a free four-column canvas.** A tile now has a column and a row
  instead of a place in a linear packing. Drag it to any cell; the slot snaps
  to the cells and the drop commits. This is what makes a left-hand 2x2 block
  out of four individual 1x1 tiles possible.
- **Dropping a tile over another displaces it.** The overlapped tile moves to
  the first free cells, so a small tile can take a cell inside a larger tile's
  area instead of being refused.
- Positions are stored as `col`/`row` in `layout.json` and carried in shared
  decks. `order` is only the seed for tiles that have never been placed.
- The grid model is the registry, not the placement list, so moving tiles no
  longer recreates every section and resets its live state.
- Sizes keep their cell when they still fit and find the first free cells when
  they do not.

## 0.7.3

- Shared decks carry **`sectionFile`**. A plugin can host more than one
  section (connectivity has the block and an individual Airplane section);
  import now registers the file the deck actually used instead of assuming
  `deck/Section.qml`. `deck-add-section --section-file` is the CLI equivalent,
  and a second section looks for a page beside its file, not the plugin's
  generic page.

## 0.7.2

- `tileBleed` applies to a 2x2 body only. The connectivity block keeps its
  edge-to-edge square, while its half and full bodies get the standard tile
  surface and border.

## 0.7.1

- **One add action.** The full-width Add a control tile competed with the
  header +; the header is now a clear "+ Add" button and the duplicate tile is
  gone.
- Larger remove targets (18px, 16px on compact), a more visible drag grip, and
  the insertion line is aligned to the landing slot at every tile width. The
  floating copy's backdrop is slightly translucent so the grid stays visible
  around it.

## 0.7.0

- **A section can own its surface.** `tileBleed: true` on a section hides the
  host tile behind its custom body. The connectivity block uses it, so the
  four radios sit on the panel background instead of on a tinted tile. That
  tint was the haze around the block.
- **Drag targets the layout, not one tile.** A full-width block targets the
  row's leftmost tile, so dropping it on either half of a pair moves both
  halves below it. A narrower tile targets before or after the tile under the
  pointer. Gutters resolve to the nearest tile instead of refusing the drop.
- A slot the size of the dragged tile previews the landing place, with an
  accent insertion line at its edge. The floating copy has an opaque backdrop
  so its text does not mix with the tile below. A grip marks draggable tiles
  and the cursor closes while dragging.
- The Add a control tile lays out its label without anchors inside a Column,
  which previously left it blank.
- Connectivity radios carry captions (Wi-Fi, Bluetooth, Tailscale, Airplane),
  so the block is readable without hovering.

## 0.6.2

- The Deck mark draws at the optical size of a bar glyph instead of filling
  the whole icon canvas, so it no longer looks larger than its neighbours.

## 0.6.1

- **Every tile keeps the standard surface and border.** A custom body used to
  replace the tile chrome, which left the 4x1 Sessions, Audio and Display
  tiles without a border. The custom body now draws on the same surface as
  everything else.

## 0.6.0

- **A section can look different at each size.** `tileCompact`, `tileHalf`,
  `tileFull` and `tileSquare` are optional components; each falls back to
  `tileComponent` and then to the default body. A section that only wants a
  simple title supplies none. The size page renders the real component for
  each size, so the preview is what the deck will show.
- **1u tiles carry their title** under the icon, not just the glyph.
- **Full tiles are more useful**: Audio 4x1 has a live volume slider and mute
  button, Display lists each monitor with its resolution and rate, Sessions
  lists each monitor's window count and workspace.
- **Add a control is a tile** at the end of the grid in edit mode, full width,
  as well as the header +. The size page's Remove is styled as destructive.
- Custom tiles can be dragged while editing: the host gesture sits above a
  custom body only in edit mode, so normal mode still gives the body its
  clicks.
- **New Deck mark in the bar**: a 2x2 control grid with one filled tile,
  replacing the generic ▦ glyph.

## 0.5.2

- The custom-tile progress bar is the standard accent bar again. The
  connectivity block now uses the selected fill like any other tile, so it is
  no longer bright enough to swallow an accent bar.

## 0.5.1

- **Connectivity block is an optional section again**, for a compact 2x2
  cluster without arranging four individual tiles. The catalogue calls it
  "Connectivity block"; Wi-Fi, Bluetooth and Tailscale remain individual
  sections, and the bundle still does not install the block.
- Custom tiles draw the hold progress bar in the background colour with a
  light edge, so it stays visible over a bright block. The connectivity
  radios use a tinted active fill rather than solid accent.
- The popup reopens on the deck: closing it clears any open section page.
- `presets/connectivity-block.json`: the old deck as a shareable layout.

## 0.5.0

- **Mutations are gated behind Edit.** Outside edit mode the grid is read-only:
  tap toggles, hold opens the page, and there is no `+`, no `×` and no drag.
  Edit shows `+` and `×`, enables dragging, and Done leaves it. Esc leaves edit
  before it closes the panel.
- **Share a deck.** Export writes `~/.config/deck/deck-layout.json` with the
  order, sizes and every section's git origin. Import installs missing
  sections from those repositories and applies the layout; sections without a
  repository are reported as missing. The UI has Export and a path plus Import
  on the add page; `scripts/deck-layout` does both from the command line.
- IPC: `arrange`, `shareExport`, `shareImport`, `shareStatusText`.

## 0.4.0

- **No edit mode.** The popup opens on the grid, as before. Tiles are direct:
  drag one to reorder (a floating copy follows the pointer and the target
  takes an accent outline), or press its `×` to remove it.
- **`+` in the header** opens Add a control: choose a section, then a size,
  and it is appended to the deck. The add page still lists the sections that
  are already placed, so resizing never disappears.
- Drag order is persisted in `layout.json` as `order`; a section keeps its
  place when hidden and returns there when re-added.
- IPC: `move(id, target)`.

## 0.3.1

- The size page only offers **Remove from the deck** for a section that is
  actually on the deck. An Available section's page is a place to add it.

## 0.3.0

- **Arranging is a page, not a mode on the grid.** Edit opens the Layout page:
  every placed section with a size door and a remove, every available section,
  and the first-party catalogue. The home grid keeps its controls.
- **Full size previews.** The size page renders the real tile at `1×1`, `2×1`,
  `4×1` and `2×2` (custom tiles only) with the live section inside, rather
  than an abstract outline. Choosing a size places the section and returns to
  the deck.
- **`catalog.json`.** The nine first-party sections are preloaded with their
  repository URLs, titles, glyphs and descriptions.
- **Install from GitHub.** Paste a repository URL; `scripts/deck-add-section`
  clones it with `omarchy plugin add`, reads the manifest, requires
  `deck/Section.qml`, and merges one entry into the registry with an atomic
  rename. Already-installed plugins are registered by their git origin instead
  of failing. The registry keeps its order and its span/rows on re-add.
- IPC: `edit`, `choose`, `install`, `status`, `setSize`, `setShown`.
- The grid's content scrolls; the tile overlay and the old size cycle are
  gone.
- **Connectivity is no longer a section.** It was a composite of four radios;
  the catalogue carries Wi-Fi, Bluetooth and Tailscale as individual sections,
  and a user places them in whatever arrangement they want. The connectivity
  plugin still works standalone but is not registered with Deck.

## 0.2.0

- **Arrange mode.** An Edit button in the panel header turns the grid into a
  layout editor: every tile gets a remove `×` and a size chip, and a list under
  the grid offers every section that is not currently shown. Done leaves the
  editor. The panel leaves arrange mode when it closes.
- **Tile sizes.** `1×1` (icon only), `2×1` (half), `4×1` (full) and `2×2`
  (square). A custom tile, such as the connectivity cluster, becomes its icon
  at `1×1`, so the small size means the same thing for every section.
- **`~/.config/deck/layout.json`.** The user's shown/size overrides, kept
  separate from the registry so the bundle and `omarchy plugin update` stay
  clean. The registry's `hidden` flag is now only a default: any registry
  entry can be added from arrange mode.
- **Custom tiles fill their cells.** A 2x2 custom tile is inset by zero and its
  children use the grid's own gap, so the connectivity cluster's four radios
  are the big square rather than four small squares inside one.
- The grid's content scrolls when the editor needs more height.
- IPC: `edit`, `setSize(id, span, rows)` and `setShown(id, shown)`, for a
  keybind or a scripted setup.

## 0.1.7

- The bundle installs and registers **Tailscale** as a hidden section, so the
  connectivity cluster's Tailscale radio can hold into its page without a
  second tile for the same radio.

## 0.1.6

- `host.open`: pages now know whether they are actually on screen. A page is
  loaded once and survives the panel closing, so `Component.onCompleted` is the
  wrong lifetime for anything with a running cost. The audio page's input meter
  is the first caller: it is a real capture stream, and it now stops when the
  panel closes instead of recording behind it.

## 0.1.5

- `Loader.errorString` is a property, not a function. A section that failed to
  load took the deck log down with a TypeError instead of naming the file.
  Both the tile and hidden-section loaders, and the page loader, now read the
  property.

## 0.1.4

- The bundle wires the **Sessions** section, for moving windows, workspaces
  and whole sessions between displays. Window and workspace management moved
  out of the Display page.

## 0.1.3

- **Hidden sections.** A registry entry with `"hidden": true` is instantiated
  and can be opened through `openSection`, but is not drawn as a tile. This is
  what lets the connectivity cluster's hold open Wi-Fi and Bluetooth without
  duplicating those controls in the grid.
- The bundle wires `wifi` and `bluetooth` as hidden sections.

## 0.1.2

- `docs/UPSTREAM.md`: the sync rule for section authors. Reference Omarchy at
  runtime (helpers, Quickshell modules, upstream `Service.qml` loaded by URL);
  never copy behaviour, because a copy is a fork. The stock panel UI cannot be
  embedded; sections render their own UI over upstream state.
- `scripts/check-upstream.sh`: verifies every helper the sections call and the
  Tailscale `Service.qml` members, so a moved seam fails loudly.

## 0.1.1

- The page ScrollBar is hidden. It overlays the right edge of the page content
  and blocked controls there (the Display page's rate chevron and switches).
  The page still scrolls by wheel and touch.

## 0.1.0 (2026-10-18)

Barebone: the host and the contract, no real sections yet.

- `qml/Panel.qml`: the popup, the grid, click-vs-hold, page swap and back.
- `qml/Tile.qml`: one tile: chrome, state colour, gestures, hold indicator.
- `sections.json`: explicit registry, one entry per section.
- One example section and page, to demonstrate the contract and keep the panel
  from rendering empty.
- `docs/CONTRACT.md`: the members, gestures, lifecycle and limits.

Extracted from the `sysadmin` homelab repo, where it was prototyped alongside
Wi-Fi/Bluetooth sections that are not part of this release.
