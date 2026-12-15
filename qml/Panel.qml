import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons
import "GridNav.js" as GridNav

// OmaCentral: a pluggable control surface.
//
// The panel is a host. It owns the popup, the grid, the page swap and the
// gestures; it knows nothing about Wi-Fi or Bluetooth. Everything it shows
// comes from the section files listed in sections.json, each of which is a QML
// component exposing:
//
//   active, label, detail, icon, stockPanel, toggle()
//
// and optionally a `page`, a component OmaCentral renders in place of the grid,
// under a back button. The page owns its own data and actions.
//
// Adding a control = one file + one line in sections.json. This file does not
// change, which is the property worth protecting: if a new section ever needs
// an edit here, the contract is wrong.
Panel {
  id: root

  Translations { id: strings; directory: Qt.resolvedUrl("../i18n") }

  moduleName: "mutex-solutions.omacentral"
  ipcTarget: "mutex-solutions.omacentral"

  // Resolved from HOME rather than a relative URL: FileView and Loader need a
  // stable base, and a relative one resolves against the shell's cwd.
  // Where this checkout is: ~/.config/omarchy/plugins/<folder>. The folder is
  // mutex-solutions.deck until OmaCentral moves itself (scripts/omacentral-migrate).
  readonly property string pluginDir: decodeURIComponent(String(Qt.resolvedUrl("..")).replace(/^file:\/\//, "").replace(/\/$/, ""))

  // What the registry shipped. `layout` is the user's override on top of it:
  // which entries are on the grid, in what size. The registry stays a
  // read-only catalogue owned by the plugin or the bundle.
  property var registrySections: []
  property var layout: ({})
  // The user's display order. A section absent from it keeps its registry
  // position; dragging writes this array.
  property var order: []
  // Empty canvas rows below the placed tiles, so a tile can be moved down
  // without first placing something there.
  property int extraRows: 0

  // Drag state. The ghost lives in the popup, outside the scroll view, so it
  // is not clipped by the grid while the pointer moves.
  property string draggingId: ""
  property real dragGrabX: 0
  property real dragGrabY: 0
  property bool dropValid: false
  property int dropCol: 0
  property int dropRow: 0
  property real dropSlotX: 0
  property real dropSlotY: 0
  property real dropSlotW: 0
  property real dropSlotH: 0
  property real dragX: 0
  property real dragY: 0
  property real dragW: 0
  property real dragH: 0

  // The embedded catalog of first-party sections. It is only a list of what
  // can be installed; the registry is what is actually installed.
  property var catalogBase: []
  // Entries fetched from the user's section sources (scripts/omacentral-sections sync).
  property var catalogExtra: []
  readonly property var catalog: {
    var out = catalogBase.slice()
    var seen = {}
    for (var i = 0; i < out.length; i++) seen[String(out[i].id)] = true
    for (var j = 0; j < catalogExtra.length; j++) {
      var k = String(catalogExtra[j].id)
      if (seen[k] === undefined) { seen[k] = true; out.push(catalogExtra[j]) }
    }
    return out
  }

  // The size page is for one section: chooserId names it.
  property string chooserId: ""
  property bool installing: false
  property string installStatus: ""
  property string installError: ""
  property string _installOut: ""
  property string _installErr: ""

  // Share/import. The file is the deck's order, sizes and each section's git
  // origin, so another user can install what is missing and get the same deck.
  property bool sharing: false
  property string shareStatus: ""
  property string shareError: ""
  property string _shareOut: ""
  property string _shareErr: ""
  readonly property string sharePathDefault: Quickshell.env("HOME") + "/.config/omacentral/deck-layout.json"

  // ---- updates: polled once at startup, then whenever Sections → Reload runs.
  // status.json holds the result; its badges put a dot on the bar button and
  // the Sections chip.
  property var statusBadges: ({})
  readonly property int pendingCount: Number(statusBadges.installed || 0)
    + Number(statusBadges.sources || 0)

  function openManage(tab) {
    // "sources" and "layouts" were tabs before Get & share.
    if (tab) manage.tab = (tab === "sources" || tab === "layouts" || tab === "share") ? "share" : "installed"
    if (editing) cancelEdit()
    view = "manage"
  }

  readonly property string layoutPath: Quickshell.env("HOME") + "/.config/omacentral/layout.json"

  // every arrangement a tile may take, in the order the size chip cycles
  readonly property var sizeChoices: [
    { label: "1×1", sub: "1u", span: 1, rows: 1 },
    { label: "2×1", sub: "Half", span: 2, rows: 1 },
    { label: "4×1", sub: "Full", span: 4, rows: 1 },
    { label: "2×2", sub: "Square", span: 2, rows: 2 }
  ]

  // Registry order, with the user's shown/span/rows applied. A registry entry
  // marked hidden is only a default: it can be put on the grid from arrange
  // mode, and a hidden entry is still instantiated so its page stays reachable.
  readonly property var allSections: {
    var out = []
    for (var i = 0; i < registrySections.length; i++) {
      var s = registrySections[i]
      var id = String(s.id)
      var o = layout[id] || ({})
      var span = o.span !== undefined ? Number(o.span) : Number(s.span)
      if (span !== 1 && span !== 2 && span !== 4) span = 2
      var rows = o.rows !== undefined ? Number(o.rows) : Number(s.rows)
      rows = rows === 2 ? 2 : 1
      out.push({
        id: id,
        title: String(s.title || id),
        file: s.file,
        page: s.page,
        icon: String(s.icon || ""),
        description: String(s.description || ""),
        repo: String(s.repo || ""),
        path: String(s.path || ""),
        version: String(s.version || ""),
        defaultHidden: s.hidden === true,
        shown: o.shown !== undefined ? (o.shown === true) : (s.hidden !== true),
        span: span,
        rows: rows
      })
    }
    var registryIndex = ({})
    for (var r = 0; r < registrySections.length; r++)
      registryIndex[String(registrySections[r].id)] = r

    out.sort(function(a, b) {
      var ia = order.indexOf(a.id)
      var ib = order.indexOf(b.id)
      if (ia === -1) ia = 100000 + (registryIndex[a.id] || 0)
      if (ib === -1) ib = 100000 + (registryIndex[b.id] || 0)
      return ia - ib
    })
    return out
  }

  readonly property var gridSections: allSections.filter(function(s) { return s.shown })
  readonly property var hiddenSections: allSections.filter(function(s) { return !s.shown })

  // ---- 2D placement ------------------------------------------------------
  //
  // The grid is four columns wide and as tall as it needs to be. A tile has a
  // column, a row, a width in columns and a height in rows. The linear `order`
  // is only the seed for tiles that have not been placed yet.

  readonly property real gridGap: Style.space(9)

  // How tall the card may be: what the screen leaves, up to a ceiling that
  // keeps it a popup rather than a wall. A fixed number clipped the Audio
  // page's equaliser on a screen with plenty of room.
  readonly property real panelCap: Math.min(
    panel.availableCardHeight > 0 ? panel.availableCardHeight : Style.space(720),
    Style.space(720))
  // A page scrolls inside the card, under the back row and its spacing.
  readonly property real pageMaxHeight: Math.max(Style.space(240),
    panelCap - panel.verticalContentInset - Style.space(24 + 10))

  // Whether the page scrolls decides whether a gutter is reserved, and the
  // gutter narrows the page, which can change its height. Decided on the way up
  // and down at different heights, so a page sitting right at the cap cannot
  // flip the gutter on and off every layout pass.
  readonly property real pageImplicitHeight: pageLoader.item ? pageLoader.item.implicitHeight : 0
  property bool pageScrolls: false
  function updatePageScrolls() {
    pageScrolls = pageImplicitHeight > pageMaxHeight - (pageScrolls ? Style.space(48) : 0)
  }
  onPageImplicitHeightChanged: updatePageScrolls()
  onPageMaxHeightChanged: updatePageScrolls()
  onPageSourceChanged: { updatePageScrolls(); resetPageScroll() }

  readonly property real gridUnit: Math.max(1, (gridHost.width - 3 * gridGap) / 4)

  function placementFits(list, col, row, span, rows, skipId) {
    if (col < 0 || row < 0 || col + span > 4) return false
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (skipId !== undefined && String(p.id) === String(skipId)) continue
      if (col < p.col + p.span && col + span > p.col
          && row < p.row + p.rows && row + rows > p.row)
        return false
    }
    return true
  }

  function firstFreePlace(list, span, rows, skipId) {
    for (var row = 0; row < 100; row++)
      for (var col = 0; col <= 4 - span; col++)
        if (placementFits(list, col, row, span, rows, skipId))
          return { col: col, row: row }
    // Nothing fits in 100 rows: go below everything rather than on top of it.
    return { col: 0, row: 100 }
  }

  readonly property var placements: {
    var placed = []
    var pending = []
    for (var i = 0; i < allSections.length; i++) {
      var s = allSections[i]
      if (!s.shown) continue
      var o = layout[String(s.id)] || ({})
      var item = {
        id: s.id, title: s.title, file: s.file, page: s.page,
        span: s.span, rows: s.rows, col: 0, row: 0
      }
      if (o.col !== undefined && o.row !== undefined
          && placementFits(placed, Number(o.col), Number(o.row), s.span, s.rows)) {
        item.col = Number(o.col)
        item.row = Number(o.row)
        placed.push(item)
      } else {
        pending.push(item)
      }
    }
    for (var j = 0; j < pending.length; j++) {
      var p = pending[j]
      var pos = firstFreePlace(placed, p.span, p.rows)
      p.col = pos.col
      p.row = pos.row
      placed.push(p)
    }
    return placed
  }

  readonly property int baseGridRows: {
    var rows = 1
    for (var i = 0; i < placements.length; i++)
      rows = Math.max(rows, placements[i].row + placements[i].rows)
    return rows
  }
  readonly property int gridRows: baseGridRows + extraRows
  // The extra canvas is an editing aid: outside edit mode the deck ends at
  // its content.
  readonly property int displayRows: baseGridRows + (editing ? extraRows : 0)

  function cellOccupied(col, row) {
    for (var i = 0; i < placements.length; i++) {
      var p = placements[i]
      if (col >= p.col && col < p.col + p.span
          && row >= p.row && row < p.row + p.rows)
        return true
    }
    return false
  }

  function setExtraRows(n) {
    extraRows = Math.max(0, Number(n) || 0)
    afterLayoutChange()
  }

  function placementById(id) {
    for (var i = 0; i < placements.length; i++)
      if (String(placements[i].id) === String(id)) return placements[i]
    return null
  }

  // ---- keyboard cursor ---------------------------------------------------
  // Hidden until a key is used: pointer users do not get a second selection
  // ring. The id survives reflows, so a drag or resize never moves focus to a
  // different section merely because its model index changed.
  property string cursorId: ""
  property bool cursorActive: false

  function ensureCursor() {
    if (placements.length === 0) {
      cursorId = ""
      return false
    }
    if (!placementById(cursorId)) cursorId = String(placements[0].id)
    cursorActive = true
    return true
  }

  function scrollCursorIntoView() {
    var p = placementById(cursorId)
    if (!p || !contentScroll.contentItem) return
    var flick = contentScroll.contentItem
    var top = gridHost.y + p.row * (gridUnit + gridGap)
    var bottom = top + p.rows * gridUnit + Math.max(0, p.rows - 1) * gridGap
    if (top < flick.contentY) flick.contentY = top
    else if (bottom > flick.contentY + flick.height) flick.contentY = bottom - flick.height
  }

  function moveCursor(dx, dy) {
    if (pageOpen || view !== "grid") return
    if (!cursorActive) { ensureCursor(); return }
    if (!ensureCursor()) return
    cursorId = GridNav.next(placements, cursorId, dx, dy)
    scrollCursorIntoView()
  }

  function activateCursor() {
    if (pageOpen || view !== "grid" || !ensureCursor()) return
    var p = placementById(cursorId)
    if (!p) return
    if (editing) {
      chooserId = cursorId
      view = "size"
      return
    }
    var section = sectionMap[cursorId]
    if (section && section.canToggle !== false && typeof section.toggle === "function") section.toggle()
    else openPage(p)
  }

  function openCursorPage() {
    if (pageOpen || view !== "grid" || editing || !ensureCursor()) return
    var p = placementById(cursorId)
    if (p) openPage(p)
  }

  function removeCursorTile() {
    if (!editing || pageOpen || view !== "grid" || !ensureCursor()) return
    setShown(cursorId, false)
    ensureCursor()
    scrollCursorIntoView()
  }

  function reorderCursor(dy) {
    if (!editing || pageOpen || view !== "grid" || !ensureCursor()) return
    var p = placementById(cursorId)
    if (!p) return
    var row = Math.max(0, p.row + dy)
    if (row === p.row) return
    var next = placeWithDisplacement(cursorId, p.col, row)
    if (next) {
      commitPlacements(next)
      scrollCursorIntoView()
    }
  }

  function sectionById(id) {
    for (var i = 0; i < allSections.length; i++)
      if (String(allSections[i].id) === String(id)) return allSections[i]
    return null
  }

  // Place a section at col/row, moving anything it overlaps to the first free
  // cells. Returns the complete placement list, or null if impossible.
  function placeWithDisplacement(id, col, row) {
    var s = sectionById(id)
    if (!s) return null
    var base = []
    var moved = null
    for (var i = 0; i < placements.length; i++) {
      if (String(placements[i].id) === String(id)) moved = placements[i]
      else base.push(placements[i])
    }
    if (!moved) moved = { id: id, title: s.title, file: s.file, page: s.page,
                          span: s.span, rows: s.rows, col: 0, row: 0 }
    var next = []
    var overlapped = []
    for (var j = 0; j < base.length; j++) {
      var p = base[j]
      if (col < p.col + p.span && col + moved.span > p.col
          && row < p.row + p.rows && row + moved.rows > p.row)
        overlapped.push(p)
      else
        next.push(p)
    }
    next.push({ id: moved.id, title: moved.title, file: moved.file, page: moved.page,
                span: moved.span, rows: moved.rows, col: col, row: row })
    for (var k = 0; k < overlapped.length; k++) {
      var o = overlapped[k]
      var pos = firstFreePlace(next, o.span, o.rows, o.id)
      next.push({ id: o.id, title: o.title, file: o.file, page: o.page,
                  span: o.span, rows: o.rows, col: pos.col, row: pos.row })
    }
    return next
  }

  // Freeze a placement list into layout.json: every shown tile gets col/row,
  // every section not in the list is hidden.
  function commitPlacements(list) {
    var next = ({})
    for (var k in layout) next[k] = layout[k]
    var shown = ({})
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      var cur = ({})
      var existing = layout[String(p.id)]
      if (existing) for (var f in existing) cur[f] = existing[f]
      cur.shown = true
      cur.span = p.span
      cur.rows = p.rows
      cur.col = p.col
      cur.row = p.row
      next[String(p.id)] = cur
      shown[String(p.id)] = true
    }
    for (var id in next) {
      if (!shown[id]) {
        var e = ({})
        for (var g in next[id]) e[g] = next[id][g]
        e.shown = false
        next[id] = e
      }
    }
    layout = next
    afterLayoutChange()
  }

  function findCatalogEntry(sectionId) {
    for (var i = 0; i < catalog.length; i++) {
      var e = catalog[i]
      var sid = String(e.sectionId || String(e.id || "").split(".").pop())
      if (sid === String(sectionId)) return e
    }
    return null
  }

  // One row per section a user can put on the grid: registered sections in
  // registry order, then catalog entries that are not installed yet. A
  // section already on the grid is still here, with its size choices, which
  // is the point: arrange mode is a catalogue, not an "add the missing ones"
  // list.
  readonly property var catalogEntries: {
    var out = []
    var seen = ({})
    for (var i = 0; i < allSections.length; i++) {
      var s = allSections[i]
      var c = findCatalogEntry(s.id)
      var live = sectionMap[String(s.id)]
      out.push({
        id: s.id,
        title: s.title,
        pluginId: c ? String(c.id) : "",
        repo: c ? String(c.repo || "") : String(s.repo || ""),
        path: c ? String(c.path || "") : String(s.path || ""),
        description: c && c.description ? String(c.description) : String(s.description || ""),
        glyph: live && live.icon !== undefined && String(live.icon) !== ""
          ? String(live.icon) : (c && c.icon ? String(c.icon) : (s.icon ? String(s.icon) : "▦")),
        installed: true,
        shown: s.shown,
        span: s.span,
        rows: s.rows,
        custom: !!(live && (live.tileComponent || live.tileSquare)) || s.rows === 2
      })
      seen[String(s.id)] = true
    }
    // Sections that are not installed are not here: Edit arranges, and
    // importing is the Sources tab's job.
    return out
  }

  readonly property var onGridEntries: catalogEntries.filter(function(e) { return e.shown })
  readonly property var availableEntries: catalogEntries.filter(function(e) { return !e.shown })

  function catalogEntryById(id) {
    for (var i = 0; i < catalogEntries.length; i++)
      if (catalogEntries[i].id === String(id)) return catalogEntries[i]
    return null
  }

  // The three sizes the owner named, plus 2x2 only where a tile is a custom
  // component that needs the height (the connectivity cluster).
  function sizeChoicesFor(entry) {
    var out = []
    for (var i = 0; i < sizeChoices.length; i++) {
      var c = sizeChoices[i]
      if (c.rows === 2 && !(entry && (entry.custom || entry.rows === 2))) continue
      out.push(c)
    }
    return out
  }

  function applySize(id, span, rows) {
    var list = placements.slice()
    var index = -1
    for (var i = 0; i < list.length; i++)
      if (String(list[i].id) === String(id)) index = i
    var old = index >= 0 ? list[index] : null
    if (index >= 0) list.splice(index, 1)

    var col = 0, row = 0
    if (old && placementFits(list, old.col, old.row, span, rows)) {
      col = old.col
      row = old.row
    } else {
      var pos = firstFreePlace(list, span, rows)
      col = pos.col
      row = pos.row
    }

    var s = sectionById(id)
    list.push({
      id: String(id),
      title: old ? old.title : (s ? s.title : String(id)),
      file: old ? old.file : (s ? s.file : ""),
      page: old ? old.page : (s ? s.page : ""),
      span: span, rows: rows, col: col, row: row
    })
    commitPlacements(list)
  }

  function moveTo(id, col, row) {
    var list = placeWithDisplacement(String(id), Number(col), Number(row))
    if (list) commitPlacements(list)
  }

  function moveToTarget(id, targetId) {
    var target = placementById(targetId)
    if (target) moveTo(id, target.col, target.row)
  }

  function beginDrag(id, w, h, px, py, gx, gy) {
    draggingId = String(id)
    dragW = w
    dragH = h
    dragX = px
    dragY = py
    dragGrabX = gx
    dragGrabY = gy
    dropValid = false
    dropCol = 0
    dropRow = 0
    dropSlotW = 0
    dropSlotH = 0
  }

  // The pointer is mapped into grid cells. The slot snaps to the cell the
  // tile would occupy; overlapped tiles are moved aside on commit, so a small
  // tile can take a cell inside a larger one's area.
  function moveDragAt(px, py) {
    var p = placementById(draggingId)
    if (!p) return
    dragX = px
    dragY = py
    var step = gridUnit + gridGap
    var localX = px - dragGrabX
    var localY = py - dragGrabY
    var col = Math.round(localX / step)
    var row = Math.max(0, Math.round(localY / step))
    col = Math.max(0, Math.min(4 - p.span, col))
    row = Math.min(row, Math.max(0, gridRows - p.rows))
    dropCol = col
    dropRow = row

    var list = placeWithDisplacement(draggingId, col, row)
    dropValid = list !== null
    dropSlotX = col * step
    dropSlotY = row * step
    dropSlotW = p.span * gridUnit + Math.max(0, p.span - 1) * gridGap
    dropSlotH = p.rows * gridUnit + Math.max(0, p.rows - 1) * gridGap
  }

  function endDrag() {
    if (draggingId !== "" && dropValid) {
      var list = placeWithDisplacement(draggingId, dropCol, dropRow)
      if (list) commitPlacements(list)
    }
    draggingId = ""
    dragW = 0
    dragH = 0
    dragGrabX = 0
    dragGrabY = 0
    dropValid = false
    dropSlotW = 0
    dropSlotH = 0
  }

  function reloadRegistry() {
    root.userRegistryPresent = true
    userRegistry.reload()
  }

  function installSection(url, pluginId, sectionId, title, path) {
    url = String(url || "").trim()
    if (installing) return
    if (url === "" && String(pluginId || "") === "") {
      installError = "Paste a GitHub URL first"
      return
    }
    installing = true
    installStatus = ""
    installError = ""
    _installOut = ""
    _installErr = ""
    var cmd = ["bash", root.pluginDir + "/scripts/omacentral-add-section"]
    if (pluginId) cmd = cmd.concat(["--id", String(pluginId)])
    // The catalog knows the registry key; a pasted URL does not, and the
    // helper then reuses an existing entry or derives one from the manifest.
    if (sectionId) cmd = cmd.concat(["--section-id", String(sectionId)])
    if (title) cmd = cmd.concat(["--title", String(title)])
    // A catalog entry can name a folder inside its repository.
    path = String(path || "").trim()
    if (path !== "") cmd = cmd.concat(["--path", path])
    if (url !== "") cmd.push(url)
    installProc.command = cmd
    installProc.running = true
  }

  function exportLayout() {
    if (sharing) return
    sharing = true
    shareStatus = ""
    shareError = ""
    _shareOut = ""
    _shareErr = ""
    layoutProc.command = ["bash", root.pluginDir + "/scripts/omacentral-layout", "export"]
    layoutProc.running = true
  }

  function importLayout(path) {
    path = String(path || "").trim()
    if (sharing) return
    if (path === "") {
      shareError = "Enter the path of a deck file"
      return
    }
    sharing = true
    shareStatus = ""
    shareError = ""
    _shareOut = ""
    _shareErr = ""
    layoutProc.command = ["bash", root.pluginDir + "/scripts/omacentral-layout", "import", path]
    layoutProc.running = true
  }

  function sizeLabelFor(entry) {
    if (!entry) return ""
    for (var i = 0; i < sizeChoices.length; i++)
      if (sizeChoices[i].span === entry.span && sizeChoices[i].rows === entry.rows)
        return sizeChoices[i].label
    return entry.span + "×" + entry.rows
  }

  function saveLayout() {
    var payload = JSON.stringify({ version: 1, order: order, extraRows: extraRows, entries: layout })
    // Write beside the target and rename, so a crash mid-write cannot leave an
    // empty layout.json that the next load reads as "no layout".
    Quickshell.execDetached(["bash", "-c",
      "printf '%s' \"$1\" > \"$2.tmp\" && mv -f \"$2.tmp\" \"$2\"",
      "deck-save", payload, root.layoutPath])
  }

  // Edit is staged. Changes update the live model for preview, but only Save
  // writes layout.json; closing the panel or Cancel restores the snapshot.
  function afterLayoutChange() {
    if (editing) editDirty = true
    else saveLayout()
  }

  function beginEdit() {
    if (editing) return
    editSnapshot = {
      layout: JSON.parse(JSON.stringify(layout)),
      order: order.slice(),
      extraRows: extraRows
    }
    editDirty = false
    editing = true
  }

  function cancelEdit() {
    if (editSnapshot) {
      layout = editSnapshot.layout
      order = editSnapshot.order
      extraRows = editSnapshot.extraRows
    }
    editSnapshot = null
    editDirty = false
    editing = false
    view = "grid"
    chooserId = ""
    closePage()
  }

  function saveEdit() {
    saveLayout()
    editSnapshot = null
    editDirty = false
    editing = false
    view = "grid"
    chooserId = ""
  }

  function updateLayout(id, patch) {
    var next = ({})
    for (var k in layout) next[k] = layout[k]
    var cur = ({})
    var existing = layout[String(id)]
    if (existing) for (var p in existing) cur[p] = existing[p]
    for (var q in patch) cur[q] = patch[q]
    next[String(id)] = cur
    layout = next
    // A section that becomes visible for the first time goes at the end; a
    // hidden one keeps its place so re-adding it does not jump the queue.
    if (cur.shown === true && order.indexOf(String(id)) === -1)
      order = order.concat([String(id)])
    afterLayoutChange()
  }

  function setShown(id, shown) {
    id = String(id)
    if (shown) {
      if (placementById(id)) {
        commitPlacements(placements)
        return
      }
      var s = sectionById(id)
      if (!s) return
      var list = placements.slice()
      var col = 0, row = 0
      var o = layout[id] || ({})
      if (o.col !== undefined && o.row !== undefined
          && placementFits(list, Number(o.col), Number(o.row), s.span, s.rows)) {
        col = Number(o.col)
        row = Number(o.row)
      } else {
        var pos = firstFreePlace(list, s.span, s.rows)
        col = pos.col
        row = pos.row
      }
      list.push({ id: id, title: s.title, file: s.file, page: s.page,
                  span: s.span, rows: s.rows, col: col, row: row })
      commitPlacements(list)
    } else {
      var next = []
      for (var i = 0; i < placements.length; i++)
        if (String(placements[i].id) !== id) next.push(placements[i])
      commitPlacements(next)
    }
  }

  // id -> loaded section item, so an IPC call or keybind can drive a section
  // without the panel being open.
  property var sectionMap: ({})
  property string hostNotice: ""

  Timer {
    id: hostNoticeTimer
    interval: 3200
    onTriggered: root.hostNotice = ""
  }

  function showHostNotice(text) {
    hostNotice = String(text || "").trim()
    if (hostNotice !== "") hostNoticeTimer.restart()
    else hostNoticeTimer.stop()
  }

  // The notice to draw, urgent before info. A section exposes
  // `notice = { severity, title, detail }` or null; OmaCentral draws the strip, so the
  // grid stays pure controls and severity can be graded honestly.
  readonly property var notice: {
    var first = null
    for (var id in sectionMap) {
      var item = sectionMap[id]
      if (!item || !item.notice || !item.notice.title) continue
      if (item.notice.severity === "urgent") return item.notice
      if (!first) first = item.notice
    }
    if (hostNotice !== "") return { severity: "info", title: hostNotice, detail: "" }
    return first
  }
  property string pageSource: ""
  property string pageTitle: ""
  property string pageSectionId: ""
  readonly property bool pageOpen: pageSource !== ""
  // Width the open page asks for (docs/CONTRACT.md, "Pages"); 0 = the default.
  readonly property real pagePreferredWidth: pageOpen && pageLoader.item
    && Number(pageLoader.item.preferredWidth) > 0 ? Number(pageLoader.item.preferredWidth) : 0
  // grid: the home surface. catalog: the list of every control. size: the
  // full previews for one control. Editing is a place you go, not a mode the
  // grid wears.
  property string view: "grid"
  onViewChanged: cursorActive = false
  // Nothing on the grid is mutable unless this is on: no x, no drag, no +.
  property bool editing: false
  property bool editDirty: false
  property var editSnapshot: null

  // Handed to every page. close() is the only navigation a page may trigger;
  // notify() is a one-line message on the notice strip.
  readonly property QtObject host: QtObject {
    // Whether the page is actually on screen. A page that runs a capture or a
    // poll should bind to this rather than staying hot behind a closed panel.
    readonly property bool open: root.opened && root.pageOpen
    function close() { root.closePage() }
    function notify(text) { root.showHostNotice(text) }
    // Open a stock panel on this panel's own screen, not through focus-routed IPC.
    function openStock(id) { return root.openStockById(id) }
  }

  // A section may live in this plugin or in another installed plugin. Absolute
  // paths are how the bundle wires sections from their own repositories without
  // copying files into OmaCentral.
  function resolvePath(path) {
    var value = String(path || "")
    if (value === "") return ""
    return value.charAt(0) === "/" ? "file://" + value : root.pluginDir + "/" + value
  }

  function registerSection(id, item) {
    var next = ({})
    for (var k in sectionMap) next[k] = sectionMap[k]
    next[String(id)] = item
    sectionMap = next
  }

  function toggleSection(id) {
    var item = sectionMap[String(id)]
    if (item && typeof item.toggle === "function") item.toggle()
    else console.warn("deck: no section named", id)
  }

  // Hold: open this section's page inside OmaCentral. If it has no page, fall back to
  // the stock Omarchy panel. Still useful, and better than doing nothing.
  function openPage(entry) {
    if (!entry) return
    cursorActive = false
    if (entry.page) {
      pageTitle = String(entry.title || entry.id || "")
      pageSectionId = String(entry.id || "")
      pageSource = root.resolvePath(String(entry.page))
      return
    }
    var item = sectionMap[String(entry.id)]
    if (item && item.stockPanel) root.openStock(item)
  }

  function closePage() {
    pageSource = ""
    pageTitle = ""
  }

  // A page with views of its own (Audio > Equalizer > Sources) says so through
  // `trail`, `canGoBack`, `goBack()` and `goTo(i)`. Back, Esc and the crumbs in
  // the header all go through here, so a nested view is never a dead end.
  readonly property var pageTrail: pageLoader.item && pageLoader.item.trail ? pageLoader.item.trail : []

  // A nested view is a new screen, not a continuation of the previous scroll
  // position. Reset on both loader changes and in-place trail changes, so Back
  // never reveals a month or form with its own toolbar scrolled offscreen.
  function resetPageScroll() {
    if (pageScroll.contentItem) pageScroll.contentItem.contentY = 0
  }
  onPageTrailChanged: resetPageScroll()

  function pageBack() {
    if (!pageOpen && view === "manage") {
      view = "grid"
      return
    }
    var it = pageLoader.item
    if (it && it.canGoBack === true && typeof it.goBack === "function") it.goBack()
    else closePage()
  }

  function pageGoTo(index) {
    var it = pageLoader.item
    if (it && typeof it.goTo === "function") it.goTo(index)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // manageIpc false so this panel can own the target: the base handler would
  // otherwise occupy it and leave no room for the extra methods.
  manageIpc: false

  IpcHandler {
    target: "mutex-solutions.omacentral"
    function open() { root.open() }
    function close() { root.close() }
    function toggle() { root.toggle() }
    // Explicit types: an untyped argument is QVariant, which cannot cross IPC.
    function toggleSection(id: string) { root.toggleSection(id) }
    function openSection(id: string) {
      var entry = null
      for (var i = 0; i < root.allSections.length; i++)
        if (root.allSections[i].id === String(id)) entry = root.allSections[i]
      if (!entry) { console.warn("deck: no section", id); return }
      root.openPage(entry)
      root.open()
    }
    function back() { root.pageBack() }
    function edit() {
      root.beginEdit()
      root.view = "catalog"
      root.closePage()
      root.open()
    }
    function arrange(on: bool) {
      if (on === true) root.beginEdit()
      else root.cancelEdit()
      root.view = "grid"
      root.closePage()
      root.open()
    }
    function shareExport() { root.exportLayout() }
    function shareImport(path: string) { root.importLayout(String(path)) }
    function shareStatusText(): string {
      return root.shareError !== "" ? root.shareError : root.shareStatus
    }
    // Scriptable arrange actions, for a keybind or a reproducible setup.
    function setSize(id: string, span: int, rows: int) {
      root.updateLayout(id, { span: span, rows: rows })
    }
    function setShown(id: string, shown: bool) {
      root.setShown(id, shown)
    }
    function choose(id: string) {
      root.beginEdit()
      root.view = "size"
      root.chooserId = String(id)
      root.closePage()
      root.open()
    }
    // Scriptable install and a readable result, for a keybind or a test.
    function install(url: string) {
      root.beginEdit()
      root.view = "catalog"
      root.installSection(String(url), "", "", "")
    }
    function installPath(url: string, path: string) {
      root.beginEdit()
      root.view = "catalog"
      root.installSection(String(url), "", "", "", String(path))
    }
    function manageSections() {
      root.closePage()
      root.view = "manage"
      root.open()
    }
    // installed or share
    function manageTab(tab: string) {
      root.closePage()
      root.openManage(tab)
      root.open()
    }
    // Open a deck code or link in the Get & share preview.
    function share(input: string) {
      root.closePage()
      root.openManage("share")
      manage.openShare(String(input), "", "")
      root.open()
    }
    function status(): string {
      if (root.installing) return "installing"
      return root.installError !== "" ? root.installError : root.installStatus
    }
    function home() {
      root.view = "grid"
      root.chooserId = ""
    }
    function move(id: string, target: string) {
      root.moveToTarget(String(id), String(target))
    }
    function place(id: string, col: int, row: int) {
      root.moveTo(String(id), col, row)
    }
    function canvasRows(n: int) {
      root.setExtraRows(n)
    }
    function saveEdits() {
      root.saveEdit()
    }
  }

  // ---- section registry -------------------------------------------------
  //
  // ~/.config/omacentral/sections.json lists every section, OmaCentral's default ones
  // included: each is a folder under ~/.local/share/omacentral/sections/<id>,
  // installed from its repository (and folder in it) by scripts/omacentral-sections,
  // and updated or removed on its own. A missing registry, or one from an
  // older OmaCentral (no "version": 2), is set up once by `omacentral-sections migrate`.
  property bool userRegistryPresent: false
  property bool migrating: false
  property bool migrateTried: false

  function parseSections(raw, source, fallback) {
    try {
      var parsed = JSON.parse(raw || "{}")
      if (parsed.version !== 2) root.runMigrate()
      return parsed.sections || []
    } catch (e) {
      // A malformed registry must not take the bar down. Keep what was
      // loaded before and say so where a developer will see it.
      console.warn("deck: " + source + " is not valid JSON:", e)
      return fallback
    }
  }

  function runMigrate() {
    if (migrating || migrateTried) return
    migrating = true
    migrateTried = true
    migrateProc.running = true
  }

  // Deck became OmaCentral (0.16.0). On a machine that ran Deck, move its
  // data, sections, EQ unit, plugin folder and bar entry over: checked once
  // per start, done detached (it may restart the shell when it is finished).
  Process {
    id: renameCheck
    running: true
    command: ["bash", root.pluginDir + "/scripts/omacentral-migrate", "--check"]
    onExited: function(code) {
      if (code === 1)
        Quickshell.execDetached(["setsid", "-f", "bash", root.pluginDir + "/scripts/omacentral-migrate"])
    }
  }

  Process {
    id: migrateProc
    command: ["bash", root.pluginDir + "/scripts/omacentral-sections", "migrate"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var res = JSON.parse(String(text || "{}"))
          if (res.failed && res.failed.length)
            console.warn("deck: sections not installed:", JSON.stringify(res.failed))
        } catch (e) {}
      }
    }
    onExited: {
      root.migrating = false
      userRegistry.reload()
    }
  }

  FileView {
    id: userRegistry
    path: Quickshell.env("HOME") + "/.config/omacentral/sections.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.userRegistryPresent = true
      root.registrySections = root.parseSections(text(), "~/.config/omacentral/sections.json", root.registrySections)
    }
    onLoadFailed: {
      root.registrySections = []
      root.runMigrate()
    }
  }

  // The user's arrangement. Absent means "the registry defaults", which is a
  // valid state and the one a fresh install is in.
  FileView {
    id: layoutFile
    path: root.layoutPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var parsed = JSON.parse(text() || "{}")
        root.layout = parsed.entries || ({})
        root.order = parsed.order || []
        root.extraRows = Math.max(0, Number(parsed.extraRows || 0))
      } catch (e) {
        console.warn("deck: ~/.config/omacentral/layout.json is not valid JSON:", e)
      }
    }
  }

  // The embedded catalogue: first-party sections and where to get them. It is
  // a suggestion list, not a registry; the registry above says what exists.
  FileView {
    id: catalogFile
    path: root.pluginDir + "/catalog.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var parsed = JSON.parse(text() || "{}")
        root.catalogBase = parsed.sections || []
      } catch (e) {
        console.warn("deck: catalog.json is not valid JSON:", e)
      }
    }
  }

  FileView {
    id: catalogExtraFile
    path: Quickshell.env("HOME") + "/.config/omacentral/catalog-extra.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.catalogExtra = (JSON.parse(text() || "{}").sections) || [] } catch (e) {}
    }
  }

  FileView {
    path: Quickshell.env("HOME") + "/.cache/omacentral/status.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.statusBadges = (JSON.parse(text() || "{}").badges) || ({}) } catch (e) {}
    }
  }

  // A minute after the shell starts, quietly: no network at login.
  Timer {
    interval: 60000
    running: true
    onTriggered: startupPoll.running = true
  }

  Process {
    id: startupPoll
    command: ["bash", root.pluginDir + "/scripts/omacentral-sections", "poll"]
  }

  // ---- section install --------------------------------------------------
  //
  // The helper does the transactional part: clone, read the manifest, require
  // deck/Section.qml, merge one entry into the registry with an atomic rename,
  // and print one JSON object. A failed registration leaves the old registry
  // untouched and the plugin installed but unused, which is recoverable.
  Process {
    id: installProc
    command: []

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root._installOut = String(text || "")
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root._installErr = String(text || "")
    }

    onExited: function(code) {
      root.installing = false
      var result = null
      try { result = JSON.parse(root._installOut || "{}") } catch (e) {}

      if (code === 0 && result && result.ok === true) {
        root.installStatus = "Added " + String(result.title || result.id || "section")
        root.reloadRegistry()
        if (result.id) root.setShown(String(result.id), true)
        return
      }

      var message = result && result.error ? String(result.error)
        : (root._installErr || root._installOut || "Install failed")
      root.installError = message.trim()
    }
  }

  Process {
    id: layoutProc
    command: []

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root._shareOut = String(text || "")
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root._shareErr = String(text || "")
    }

    onExited: function(code) {
      root.sharing = false
      var result = null
      try { result = JSON.parse(root._shareOut || "{}") } catch (e) {}

      if (code === 0 && result && result.ok === true) {
        if (result.action === "export") {
          root.shareStatus = "Saved " + String(result.count || 0) + " sections to "
            + String(result.path || "")
          return
        }
        var parts = ["Imported " + (result.imported ? result.imported.length : 0) + " sections"]
        if (result.installed && result.installed.length)
          parts.push("installed " + result.installed.join(", "))
        if (result.missing && result.missing.length)
          parts.push("missing " + result.missing.join(", "))
        root.shareStatus = parts.join("; ")
        root.reloadRegistry()
        layoutFile.reload()
        root.view = "grid"
        root.beginEdit()
        return
      }

      var message = result && result.error ? String(result.error)
        : (root._shareErr || root._shareOut || "Share action failed")
      root.shareError = message.trim()
    }
  }

  // One catalogue row. Every registered section is here, on the grid or not;
  // its size chip opens the full previews. A section that is already placed
  // must not lose its choices just because it is on the deck.
  component CatalogRow: Item {
    id: row

    property var entry: null
    property bool onGrid: false

    signal removeRequested()
    signal installRequested()
    signal sizeRequested()

    width: parent ? parent.width : 0
    height: Style.space(34)

    readonly property bool canSize: !!entry && entry.installed === true

    // The row itself is a door too: a user should not have to find the size
    // chip to see what a control can look like.
    MouseArea {
      anchors.fill: parent
      enabled: row.canSize
      cursorShape: row.canSize ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: row.sizeRequested()
    }

    Column {
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Math.max(0, row.width
        - (sizeChip.visible ? sizeChip.width : 0)
        - (removeChip.visible ? removeChip.width : 0)
        - (installChip.visible ? installChip.width : 0)
        - Style.space(30))
      spacing: 0

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: row.entry ? row.entry.title : ""
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.bold: row.onGrid
        elide: Text.ElideRight
      }

      // The section header already says "On the grid"; repeating it under
      // every name is noise.
      Text {
        visible: !row.onGrid
        width: parent.width
        text: row.canSize ? "Installed" : "Not installed"
        color: Util.alpha(Color.foreground, 0.45)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }

    // The size is a door, not a set of thumbnails. Pressing it opens the full
    // previews; the grid stays a grid.
    Rectangle {
      id: sizeChip
      visible: row.canSize
      anchors.right: removeChip.left
      anchors.rightMargin: row.onGrid ? Style.space(6) : Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: sizeText.implicitWidth + Style.space(16)
      height: Style.space(20)
      radius: Style.cornerRadius
      color: sizeMouse.containsMouse
        ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
      border.width: 1
      border.color: Util.alpha(Color.foreground, 0.32)

      Text {
        id: sizeText
        anchors.centerIn: parent
        text: row.onGrid
          ? root.sizeLabelFor(row.entry) + "  ▾"
          : "Add  ▾"
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      MouseArea {
        id: sizeMouse
        anchors.fill: parent
        anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.sizeRequested()
      }
    }

    Rectangle {
      id: removeChip
      visible: row.onGrid
      anchors.right: parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: removeText.implicitWidth + Style.space(12)
      height: Style.space(20)
      radius: Style.cornerRadius
      color: removeMouse.containsMouse
        ? Util.alpha(Color.urgent, 0.12) : "transparent"
      border.width: 1
      border.color: Util.alpha(Color.foreground, 0.3)

      Text {
        id: removeText
        anchors.centerIn: parent
        text: "×"
        color: Util.alpha(Color.foreground, 0.8)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      MouseArea {
        id: removeMouse
        anchors.fill: parent
        anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.removeRequested()
      }
    }

    Rectangle {
      id: installChip
      visible: !row.canSize
      anchors.right: parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: installText.implicitWidth + Style.space(14)
      height: Style.space(20)
      radius: Style.cornerRadius
      color: installMouse.containsMouse
        ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
      border.width: 1
      border.color: Util.alpha(Color.foreground, 0.3)

      Text {
        id: installText
        anchors.centerIn: parent
        text: strings.t("deck.install")
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      MouseArea {
        id: installMouse
        anchors.fill: parent
        anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.installRequested()
      }
    }
  }

  // ---- bar button -------------------------------------------------------
  Component {
    id: deckMark
    DeckIcon {
      // Something to update, new in a source, or a changed preset.
      Rectangle {
        visible: root.pendingCount > 0
        width: Math.max(4, parent.width * 0.2)
        height: width
        radius: width / 2
        x: parent.width - width * 1.2
        y: width * 0.2
        color: Color.accent
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    iconComponent: deckMark
    onPressed: function(b) { root.toggle() }
  }

  // ---- popup ------------------------------------------------------------
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    // A page may ask for a wider card with `preferredWidth` (the calendar's
    // month + agenda needs ~860). fittedContentWidth caps it to the screen, so
    // a small display still gets a card that fits; every other view keeps 380.
    contentWidth: panel.fittedContentWidth(Math.max(Style.space(380), root.pagePreferredWidth))
    // fittedContentHeight already adds verticalContentInset (padding * 2), so
    // adding padding here as well leaves a dead band under the content.
    // Arrange mode shows the size controls and the add list under the grid;
    // give it the extra room rather than clipping the last control.
    // A minimum matters because the content is inside a ScrollView: before the
    // popup has a width the grid's implicitHeight is 0, and a zero-height popup
    // is closed by the host before it can lay out.
    // The floor only guards that first, empty frame; once there is content it
    // must not pad a short page (Night light, Lid Awake) with dead space.
    contentHeight: Math.max(
      deckContent.implicitHeight > 0 ? 0
        : (root.view === "grid" ? Style.space(180) : Style.space(360)),
      panel.fittedContentHeight(deckContent.implicitHeight, root.panelCap))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      // Text entry belongs to the section, not to OmaCentral's spatial cursor. Pages
      // expose keyboardEditing while one of their inputs owns focus.
      blocked: manage.keyboardEditing
        || (pageLoader.item && pageLoader.item.keyboardEditing === true)
      reorderable: root.editing && !root.pageOpen && root.view === "grid"
      onMoveRequested: function(dx, dy) {
        if (root.pageOpen && dy !== 0) {
          var flick = pageScroll.contentItem
          flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height,
            flick.contentY + dy * Style.space(48)))
        } else if (root.view !== "grid" && dy !== 0) {
          var outer = contentScroll.contentItem
          outer.contentY = Math.max(0, Math.min(outer.contentHeight - outer.height,
            outer.contentY + dy * Style.space(48)))
        } else root.moveCursor(dx, dy)
      }
      onReorderRequested: function(dy) { root.reorderCursor(dy) }
      onActivateRequested: root.activateCursor()
      onDeleteRequested: root.removeCursorTile()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (root.pageOpen) return
        if (t === "o" || t === "O") root.openCursorPage()
        else if ((t === "e" || t === "E") && !root.editing && root.view === "grid") root.beginEdit()
        else if ((t === "m" || t === "M") && !root.editing && root.view === "grid") root.openManage("")
        else if ((t === "a" || t === "A") && root.editing) root.view = "catalog"
        else if ((t === "s" || t === "S") && root.editing) root.saveEdit()
      }
      onCloseRequested: {
        // Esc walks back through the layout pages before it closes the panel.
        if (root.pageOpen) root.pageBack()
        else if (root.view === "size") root.view = "catalog"
        else if (root.view === "catalog") root.view = "grid"
        else if (root.view === "manage") root.view = "grid"
        else if (root.editing) root.cancelEdit()
        else root.close()
      }
    }

    // The grid fits without scrolling, but arrange mode adds the size
    // controls and the full list of sections that are not on the grid. Cap the
    // popup and scroll rather than clipping the last control off the screen.
    ScrollView {
      id: contentScroll
      anchors.fill: parent
      clip: true
      ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
      // Hidden, like every other OmaCentral page: a bar overlays content here.
      ScrollBar.vertical.policy: ScrollBar.AlwaysOff

    Column {
      id: deckContent
      width: contentScroll.availableWidth
      spacing: Style.space(10)

      // ---------------- header ----------------
      Item {
        width: parent.width
        height: Style.space(22)
        visible: !root.pageOpen && root.view === "grid"

        Text {
          id: deckTitle
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("deck.deck")
          color: Util.alpha(Color.foreground, 0.45)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.letterSpacing: 1.5
        }

        Rectangle {
          id: manageChip
          visible: !root.editing
          anchors.right: editChip.left
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          width: manageText.implicitWidth + Style.space(16)
          height: Style.space(20)
          radius: Style.cornerRadius
          color: manageMouse.containsMouse
            ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
          border.width: 1
          border.color: Util.alpha(Color.foreground, 0.32)

          Text {
            id: manageText
            anchors.centerIn: parent
            text: root.pendingCount > 0 ? "Sections •" : "Sections"
            color: root.pendingCount > 0 ? Color.accent : Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: manageMouse
            anchors.fill: parent
            anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openManage(root.statusBadges.installed > 0 ? "installed"
              : root.statusBadges.sources > 0 ? "share" : "")
          }
        }

        Rectangle {
          id: editChip
          visible: !root.editing
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: editText.implicitWidth + Style.space(16)
          height: Style.space(20)
          radius: Style.cornerRadius
          color: editMouse.containsMouse
            ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
          border.width: 1
          border.color: Util.alpha(Color.foreground, 0.32)

          Text {
            id: editText
            anchors.centerIn: parent
            text: strings.t("deck.edit")
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: editMouse
            anchors.fill: parent
            anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.beginEdit()
          }
        }

        Rectangle {
          id: saveChip
          visible: root.editing
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: saveText.implicitWidth + Style.space(16)
          height: Style.space(20)
          radius: Style.cornerRadius
          color: saveMouse.containsMouse
            ? Color.accent : Util.alpha(Color.accent, 0.85)
          border.width: 1
          border.color: Color.accent

          Text {
            id: saveText
            anchors.centerIn: parent
            text: strings.t("deck.save")
            color: Color.background
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: saveMouse
            anchors.fill: parent
            anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.saveEdit()
          }
        }

        Rectangle {
          id: cancelChip
          visible: root.editing
          anchors.right: saveChip.left
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          width: cancelText.implicitWidth + Style.space(16)
          height: Style.space(20)
          radius: Style.cornerRadius
          color: cancelMouse.containsMouse
            ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent"
          border.width: 1
          border.color: Util.alpha(Color.foreground, 0.32)

          Text {
            id: cancelText
            anchors.centerIn: parent
            text: strings.t("deck.cancel")
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: cancelMouse
            anchors.fill: parent
            anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.cancelEdit()
          }
        }

        Rectangle {
          id: addChip
          visible: root.editing
          anchors.right: cancelChip.left
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          width: addText.implicitWidth + Style.space(16)
          height: Style.space(20)
          radius: Style.cornerRadius
          color: addMouse.containsMouse
            ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
          border.width: 1
          border.color: Util.alpha(Color.foreground, 0.32)

          Text {
            id: addText
            anchors.centerIn: parent
            text: strings.t("deck.add")
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: addMouse
            anchors.fill: parent
            anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.view = "catalog"
              root.closePage()
            }
          }
        }
      }

      Rectangle {
        width: parent.width
        height: 1
        visible: !root.pageOpen && root.view === "grid"
        color: Util.alpha(Color.foreground, 0.1)
      }

      // ---------------- canvas rows ----------------
      Item {
        width: parent.width
        height: Style.space(22)
        visible: !root.pageOpen && root.view === "grid" && root.editing

        Text {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("deck.canvas")
          color: Util.alpha(Color.foreground, 0.45)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.letterSpacing: 1.5
        }

        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)

          Rectangle {
            width: addRowText.implicitWidth + Style.space(16)
            height: Style.space(20)
            radius: Style.cornerRadius
            color: addRowMouse.containsMouse
              ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
            border.width: 1
            border.color: Util.alpha(Color.accent, 0.45)

            Text {
              id: addRowText
              anchors.centerIn: parent
              text: strings.t("deck.1Row")
              color: Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: addRowMouse
              anchors.fill: parent
              anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setExtraRows(root.extraRows + 1)
            }
          }

          Rectangle {
            visible: root.extraRows > 0
            width: removeRowText.implicitWidth + Style.space(16)
            height: Style.space(20)
            radius: Style.cornerRadius
            color: removeRowMouse.containsMouse
              ? Util.alpha(Color.urgent, 0.12) : "transparent"
            border.width: 1
            border.color: Util.alpha(Color.foreground, 0.3)

            Text {
              id: removeRowText
              anchors.centerIn: parent
              text: strings.t("deck.1Row_849474")
              color: Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: removeRowMouse
              anchors.fill: parent
              anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setExtraRows(root.extraRows - 1)
            }
          }
        }
      }

      // ---------------- sections: install, update, remove ----------------
      Manage {
        id: manage
        width: parent.width
        visible: !root.pageOpen && root.view === "manage"
        pluginDir: root.pluginDir
        onBack: root.view = "grid"
        onRegistryChanged: root.reloadRegistry()
        onEditRequested: {
          root.view = "grid"
          root.beginEdit()
        }
        onVisibleChanged: if (visible) refresh()
      }

      // ---------------- grid ----------------
      // Absolute placement in a four-column cell grid. The host exists so the
      // drag ghost and the tiles share a coordinate space inside the scroll.
      Item {
        id: gridHost
        width: parent.width
        height: root.displayRows * root.gridUnit
          + Math.max(0, root.displayRows - 1) * root.gridGap
        visible: !root.pageOpen && root.view === "grid"

        // Every empty cell in the canvas is drawn in edit mode: the extra
        // rows, and the gaps left by free placement. The cells under a tile
        // stay hidden; the tile is the surface there.
        Repeater {
          model: root.editing ? root.displayRows * 4 : 0

          delegate: Rectangle {
            required property int index
            readonly property int cellCol: index % 4
            readonly property int cellRow: Math.floor(index / 4)
            visible: !root.cellOccupied(cellCol, cellRow)
            x: cellCol * (root.gridUnit + root.gridGap)
            y: cellRow * (root.gridUnit + root.gridGap)
            width: root.gridUnit
            height: root.gridUnit
            radius: Style.cornerRadius
            color: "transparent"
            border.width: 1
            border.color: Util.alpha(Color.foreground, 0.10)
          }
        }

        // The model is the registry, not the placements: a drag changes
        // positions, not the set of sections, so delegates (and their live
        // state) persist while the tiles move. Hidden sections still
        // instantiate here so their pages stay reachable.
        Repeater {
          model: root.registrySections

          delegate: Tile {
            required property var modelData
            readonly property var placement: root.placementById(modelData.id)

            visible: !!placement
            x: placement ? placement.col * (root.gridUnit + root.gridGap) : 0
            y: placement ? placement.row * (root.gridUnit + root.gridGap) : 0
            width: placement
              ? placement.span * root.gridUnit + Math.max(0, placement.span - 1) * root.gridGap
              : 0
            height: placement
              ? placement.rows * root.gridUnit + Math.max(0, placement.rows - 1) * root.gridGap
              : 0

            compact: !!placement && placement.span === 1 && placement.rows === 1
            span: placement ? placement.span : 2
            rowspan: placement ? placement.rows : 1
            editing: root.editing
            draggable: root.editing && !!placement
            removable: root.editing && !!placement
            keyboardFocused: root.cursorActive && root.view === "grid" && !root.pageOpen
              && root.cursorId === String(modelData.id)
            onHoveredChanged: if (hovered && placement) root.cursorId = String(modelData.id)

            onRemoveRequested: root.setShown(modelData.id, false)
            onDragStarted: function(px, py) {
              if (!placement) return
              var origin = mapToItem(gridHost, 0, 0)
              var p = mapToItem(gridHost, px, py)
              root.beginDrag(modelData.id, width, height, p.x, p.y,
                p.x - origin.x, p.y - origin.y)
            }
            onDragMoved: function(px, py) {
              var p = mapToItem(gridHost, px, py)
              root.moveDragAt(p.x, p.y)
            }
            onDragFinished: root.endDrag()

            Loader {
              id: sectionLoader
              source: root.resolvePath(modelData.file)
              onLoaded: root.registerSection(modelData.id, item)
              onStatusChanged: {
                if (status === Loader.Error)
                  console.warn("deck: failed to load section", modelData.id, sectionLoader.errorString)
              }
            }

            section: sectionLoader.item

            onToggled: {
              if (sectionLoader.item && sectionLoader.item.canToggle !== false
                  && typeof sectionLoader.item.toggle === "function")
                sectionLoader.item.toggle()
              else if (placement)
                root.openPage(placement)
            }

            onHeldLong: {
              if (!placement) return
              if (root.editing) {
                root.chooserId = String(modelData.id)
                root.view = "size"
              } else root.openPage(placement)
            }
            onPageRequested: function(sectionId) {
              var target = sectionId !== "" ? root.sectionById(sectionId) : placement
              if (target) root.openPage(target)
            }
          }
        }

        // The floating copy. The original stays in place at 25% so the grid
        // does not shift until the drop commits.
        Item {
          id: dragGhost
          visible: root.draggingId !== ""
          enabled: false
          z: 100
          width: root.dragW
          height: root.dragH
          x: root.dragX - root.dragGrabX
          y: root.dragY - root.dragGrabY

          Rectangle {
            anchors.fill: parent
            radius: Style.cornerRadius
            color: Util.alpha(Color.background, 0.92)
            border.width: 1
            border.color: Util.alpha(Color.accent, 0.55)
          }

          Tile {
            anchors.fill: parent
            section: root.sectionMap[root.draggingId]
            draggable: false
            removable: false
            compact: {
              var p = root.placementById(root.draggingId)
              return !!p && p.span === 1 && p.rows === 1
            }
            span: {
              var p = root.placementById(root.draggingId)
              return p ? p.span : 2
            }
            rowspan: {
              var p = root.placementById(root.draggingId)
              return p ? p.rows : 1
            }
          }
        }

        // The cell the tile will occupy. Red only if the target cannot be
        // made to fit at all, which is rare because overlapped tiles flow out.
        Rectangle {
          visible: root.draggingId !== "" && root.dragW > 0
          x: root.dropSlotX
          y: root.dropSlotY
          width: root.dropSlotW
          height: root.dropSlotH
          radius: Style.cornerRadius
          color: root.dropValid
            ? Util.alpha(Color.accent, 0.10)
            : Util.alpha(Color.urgent, 0.10)
          border.width: 2
          border.color: root.dropValid
            ? Util.alpha(Color.accent, 0.7)
            : Util.alpha(Color.urgent, 0.8)
          z: 110
        }
      }

      // ---------------- page: layout ----------------
      Item {
        width: parent.width
        height: Style.space(24)
        visible: !root.pageOpen && root.editing && root.view === "catalog"

        Rectangle {
          id: catalogBack
          width: Style.space(24)
          height: Style.space(24)
          radius: Style.cornerRadius
          color: catalogBackMouse.containsMouse
            ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent"
          border.width: 1
          border.color: Util.alpha(Color.foreground, Style.normalBorderAlpha)

          Text {
            anchors.centerIn: parent
            text: "←"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: catalogBackMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.view = "grid"
              root.chooserId = ""
            }
          }
        }

        Text {
          anchors.left: catalogBack.right
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("deck.addAControl")
          color: Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }

        Rectangle {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: doneText.implicitWidth + Style.space(16)
          height: Style.space(20)
          radius: Style.cornerRadius
          color: doneMouse.containsMouse
            ? Util.alpha(Color.accent, Style.hoverFillAlpha) : "transparent"
          border.width: 1
          border.color: Util.alpha(Color.accent, 0.45)

          Text {
            id: doneText
            anchors.centerIn: parent
            text: strings.t("deck.grid")
            color: Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: doneMouse
            anchors.fill: parent
            anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.view = "grid"
          }
        }
      }

      Column {
        id: onGridList
        width: parent.width
        spacing: Style.space(2)
        visible: !root.pageOpen && root.editing && root.view === "catalog"

        Item {
          width: parent.width
          height: Style.space(22)

          Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("deck.onTheGrid")
            color: Util.alpha(Color.foreground, 0.45)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.letterSpacing: 1.5
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: String(root.onGridEntries.length)
            color: Util.alpha(Color.foreground, 0.45)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        Repeater {
          model: root.onGridEntries

          delegate: CatalogRow {
            required property var modelData
            entry: modelData
            onGrid: true
            onSizeRequested: {
              root.chooserId = String(modelData.id)
              root.view = "size"
            }
            onRemoveRequested: root.setShown(modelData.id, false)
          }
        }
      }

      Column {
        id: availableList
        width: parent.width
        spacing: Style.space(2)
        visible: !root.pageOpen && root.editing && root.view === "catalog"

        Item {
          width: parent.width
          height: Style.space(22)

          Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("deck.available")
            color: Util.alpha(Color.foreground, 0.45)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.letterSpacing: 1.5
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: String(root.availableEntries.length)
            color: Util.alpha(Color.foreground, 0.45)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        Repeater {
          model: root.availableEntries

          delegate: CatalogRow {
            required property var modelData
            entry: modelData
            onGrid: false
            onSizeRequested: {
              root.chooserId = String(modelData.id)
              root.view = "size"
            }
            onInstallRequested: root.installSection(modelData.repo, modelData.pluginId,
              modelData.id, modelData.title, modelData.path)
          }
        }

        Text {
          visible: root.availableEntries.length === 0
          width: parent.width
          height: Style.space(22)
          verticalAlignment: Text.AlignVCenter
          leftPadding: Style.space(8)
          text: strings.t("deck.everythingIsOnTheGrid")
          color: Util.alpha(Color.foreground, 0.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      // ---------------- arrange: where more comes from ----------------
      // Edit only arranges what is installed. Getting sections and applying
      // presets live on the Sections page.
      Column {
        width: parent.width
        spacing: Style.space(4)
        visible: !root.pageOpen && root.editing && root.view === "catalog"

        Rectangle {
          width: parent.width
          height: 1
          color: Util.alpha(Color.foreground, 0.1)
        }

        Repeater {
          model: [
            { tab: "share", text: "More sections, presets, or a deck someone shared: Sections → Get & share" }
          ]

          delegate: Text {
            required property var modelData
            width: parent.width
            height: Style.space(22)
            verticalAlignment: Text.AlignVCenter
            text: modelData.text + "  →"
            color: moreMouse.containsMouse ? Color.accent : Util.alpha(Color.foreground, 0.55)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight

            MouseArea {
              id: moreMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openManage(modelData.tab)
            }
          }
        }
      }

      // ---------------- page: size ----------------
      //
      // Full previews, one per size, rendered with the real Tile and the
      // live section. The unit is the deck's own unit, so a 4x1 preview is
      // exactly what the 4x1 tile will look like, not an outline.
      Column {
        id: sizeView
        width: parent.width
        spacing: Style.space(8)
        visible: !root.pageOpen && root.editing && root.view === "size"

        readonly property var entry: root.catalogEntryById(root.chooserId)

        Item {
          width: parent.width
          height: Style.space(24)

          Rectangle {
            id: sizeBack
            width: Style.space(24)
            height: Style.space(24)
            radius: Style.cornerRadius
            color: sizeBackMouse.containsMouse
              ? Util.alpha(Color.foreground, Style.hoverFillAlpha) : "transparent"
            border.width: 1
            border.color: Util.alpha(Color.foreground, Style.normalBorderAlpha)

            Text {
              anchors.centerIn: parent
              text: "←"
              color: Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            MouseArea {
              id: sizeBackMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.view = "catalog"
            }
          }

          Text {
            anchors.left: sizeBack.right
            anchors.leftMargin: Style.space(8)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: sizeView.entry ? sizeView.entry.title : "Size"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideRight
          }
        }

        Repeater {
          model: root.sizeChoicesFor(sizeView.entry)

          delegate: Column {
            id: sizeOption
            required property var modelData

            readonly property var entry: sizeView.entry
            readonly property var sectionItem: entry ? root.sectionMap[String(entry.id)] : null
            // The deck's own gap and unit, so a preview is the size the tile
            // will actually be.
            readonly property real gap: root.gridGap
            readonly property real unit: Math.max(1, (sizeView.width - 3 * gap) / 4)
            readonly property real tileW: modelData.rows === 2
              ? 2 * unit + gap
              : modelData.span * unit + (modelData.span - 1) * gap
            readonly property real tileH: modelData.rows === 2 ? 2 * unit + gap : unit
            readonly property bool current: !!entry
              && entry.span === modelData.span && entry.rows === modelData.rows

            width: sizeView.width
            spacing: Style.space(3)

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: modelData.sub + "  ·  " + modelData.label
                + (sizeOption.current ? "  ·  current" : "")
              color: sizeOption.current ? Color.accent
                : Util.alpha(Color.foreground, 0.6)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: sizeOption.current
            }

            Item {
              width: sizeOption.tileW
              height: sizeOption.tileH

              Tile {
                anchors.fill: parent
                section: sizeOption.sectionItem
                span: sizeOption.modelData.span
                rowspan: sizeOption.modelData.rows
                compact: sizeOption.modelData.span === 1 && sizeOption.modelData.rows === 1
              }

              Rectangle {
                visible: sizeOption.current
                anchors.fill: parent
                radius: Style.cornerRadius
                color: "transparent"
                border.width: 2
                border.color: Util.alpha(Color.accent, 0.85)
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (!sizeOption.entry) return
                  root.applySize(sizeOption.entry.id, sizeOption.modelData.span,
                    sizeOption.modelData.rows)
                  root.view = "grid"
                  root.chooserId = ""
                  root.beginEdit()
                }
              }
            }
          }
        }

        Item {
          width: parent.width
          height: Style.space(24)

          Rectangle {
            visible: !!sizeView.entry && sizeView.entry.shown
            anchors.left: parent.left
            width: sizeRemoveText.implicitWidth + Style.space(16)
            height: Style.space(20)
            radius: Style.cornerRadius
            color: sizeRemoveMouse.containsMouse
              ? Util.alpha(Color.urgent, 0.12) : "transparent"
            border.width: 1
            border.color: Util.alpha(Color.urgent, 0.45)

            Text {
              id: sizeRemoveText
              anchors.centerIn: parent
              text: strings.t("deck.removeFromTheDeck")
              color: Color.urgent
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: sizeRemoveMouse
              anchors.fill: parent
              anchors.margins: -Style.space(3)   // 26 px target on a 20 px chip
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (sizeView.entry) root.setShown(sizeView.entry.id, false)
                root.view = "catalog"
                root.chooserId = ""
              }
            }
          }
        }
      }

      // ---------------- notice strip ----------------
      Item {
        width: parent.width
        height: Style.space(38)
        visible: !root.pageOpen && root.view === "grid" && root.notice !== null

        readonly property bool urgent: !!root.notice && root.notice.severity === "urgent"

        Rectangle {
          anchors.fill: parent
          color: Util.alpha(parent.urgent ? Color.urgent : Color.foreground, 0.05)
          border.width: 1
          border.color: Util.alpha(Color.foreground, 0.16)
        }

        Rectangle {
          width: 2
          height: parent.height
          color: parent.urgent ? Color.urgent : Util.alpha(Color.foreground, 0.34)
        }

        Text {
          id: noticeGlyph
          anchors.left: parent.left
          anchors.leftMargin: Style.space(9)
          anchors.verticalCenter: parent.verticalCenter
          text: parent.urgent ? "!" : "⚡"
          color: parent.urgent ? Color.urgent : Util.alpha(Color.foreground, 0.7)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Column {
          anchors.left: noticeGlyph.right
          anchors.leftMargin: Style.space(8)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(9)
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.notice ? String(root.notice.title) : ""
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            visible: !!root.notice && !!root.notice.detail
            textFormat: Text.PlainText
            text: root.notice ? String(root.notice.detail) : ""
            color: Util.alpha(Color.foreground, 0.55)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }
      }

      // ---------------- page ----------------
      Column {
        width: parent.width
        visible: root.pageOpen
        spacing: Style.space(10)

        // No anchors on Row children: Qt refuses them and lays out anyway.
        Row {
          width: parent.width
          height: Style.space(24)
          spacing: Style.space(8)

          Rectangle {
            width: Style.space(24)
            height: Style.space(24)
            radius: Style.cornerRadius
            color: backMouse.containsMouse
              ? Util.alpha(Color.foreground, Style.hoverFillAlpha)
              : "transparent"
            border.width: 1
            border.color: Util.alpha(Color.foreground, Style.normalBorderAlpha)

            Text {
              anchors.centerIn: parent
              text: "←"
              color: Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            MouseArea {
              id: backMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.pageBack()
            }
          }

          Text {
            height: parent.height
            verticalAlignment: Text.AlignVCenter
            textFormat: Text.PlainText
            text: root.pageTitle
            color: root.pageTrail.length > 0
              ? (titleMouse.containsMouse ? Color.accent : Util.alpha(Color.foreground, 0.6))
              : Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            font.bold: root.pageTrail.length === 0

            MouseArea {
              id: titleMouse
              anchors.fill: parent
              enabled: root.pageTrail.length > 0
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.pageGoTo(-1)
            }
          }

          Repeater {
            model: root.pageTrail

            delegate: Row {
              id: crumb
              required property var modelData
              required property int index
              readonly property bool last: index === root.pageTrail.length - 1
              height: Style.space(24)
              spacing: Style.space(8)

              Text {
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                text: "›"
                color: Util.alpha(Color.foreground, 0.4)
                font.family: Style.font.family
                font.pixelSize: Style.font.title
              }

              Text {
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                text: String(crumb.modelData)
                color: crumb.last ? Color.foreground
                  : (crumbMouse.containsMouse ? Color.accent : Util.alpha(Color.foreground, 0.6))
                font.family: Style.font.family
                font.pixelSize: Style.font.title
                font.bold: crumb.last

                MouseArea {
                  id: crumbMouse
                  anchors.fill: parent
                  enabled: !crumb.last
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.pageGoTo(crumb.index)
                }
              }
            }
          }
        }

        // Pages can be long (a network list, a device list, an equaliser). The
        // cap follows the room the screen leaves, not a fixed height, and a
        // thumb shows that there is more below.
        Item {
          width: parent.width
          height: pageScroll.height

          ScrollView {
            id: pageScroll
            // A gutter is reserved only while the page scrolls, for the position
            // mark; it overlays nothing, and a short page keeps its full width.
            width: parent.width - (root.pageScrolls ? Style.space(8) : 0)
            height: Math.min(pageLoader.item ? pageLoader.item.implicitHeight : 0, root.pageMaxHeight)
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            // No visible scrollbar: it overlays the right edge of the page
            // content (the display page's rate control and switches) and blocks
            // them. The view still scrolls by wheel and touch.
            ScrollBar.vertical.policy: ScrollBar.AlwaysOff

            Loader {
              id: pageLoader
              width: pageScroll.availableWidth
              source: root.pageSource
            // The page is a VIEW of the section, not a second copy of its state:
            // it is handed the live instance. Tile and page cannot disagree.
            onLoaded: {
              if (!item) return
              if ("section" in item) item.section = root.sectionMap[String(root.pageSectionId)]
              if ("host" in item) item.host = root.host
              // Sections from other repositories keep their logic in a `state`
              // object; the page is rendered by both OmaCentral and the standalone
              // widget, so it binds to `state` rather than to OmaCentral's wrapper.
              if ("state" in item) {
                var sec = root.sectionMap[String(root.pageSectionId)]
                item.state = sec && sec.state ? sec.state : sec
              }
            }
              onStatusChanged: {
                if (status === Loader.Error)
                  console.warn("deck: failed to load page", root.pageSource, pageLoader.errorString)
              }
            }
          }

          ScrollThumb {
            view: pageScroll
            anchors.right: parent.right
            anchors.rightMargin: 0
            anchors.top: parent.top
            anchors.bottom: parent.bottom
          }
        }
      }
    }
    }

    ScrollThumb {
      view: contentScroll
      anchors.right: parent.right
      anchors.rightMargin: 0
      anchors.top: parent.top
      anchors.bottom: parent.bottom
    }
  }

  onOpenedChanged: {
    if (opened) cursorActive = false
    if (!opened) {
      showHostNotice("")
      // Clicking out of edit mode discards the staged layout.
      if (editing) cancelEdit()
      closePage()
      view = "grid"
      chooserId = ""
      editing = false
    }
  }

  // ---- optional: open a section's stock Omarchy panel ---------------------
  //
  // Only used when a section declares no page. Resolve the bar-widget instance
  // whose window is on this screen, so multi-monitor navigation never follows
  // the globally focused output instead of the panel the user actually used.
  property string requestedStockId: ""
  function luaString(value) {
    return '"' + String(value).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"'
  }
  Process {
    id: stockFocusProc
    onExited: function(code) {
      var id = root.requestedStockId
      root.requestedStockId = ""
      if (code !== 0 || id === "") return
      root.close()
      // shell.summon deliberately chooses the focused monitor's live widget.
      // The confirmed focus-monitor dispatch above makes that this panel's screen.
      Quickshell.execDetached(["omarchy-shell", "shell", "summon", id, "{}"])
    }
  }

  function openStockById(id) {
    if (!panel.screen || stockFocusProc.running) return false
    requestedStockId = String(id || "")
    stockFocusProc.command = ["hyprctl", "eval",
      "hl.dispatch(hl.dsp.focus({ monitor = " + luaString(panel.screen.name) + " }))"]
    stockFocusProc.running = true
    return true
  }

  function openStock(section) {
    if (!section || !section.stockPanel) return
    openStockById(String(section.stockPanel))
  }
}
