# Changelog

## 0.6.3

**Deck is now OmaCentral.** Paths and names follow: installed under `~/.local/share/omacentral/sections/display/`, from `mutex-solutions/omacentral`.

## 0.6.2

- The footer reads **Saved by Omarchy**; the longer copy was cut off beside the
  Omarchy monitor settings button.
- **Re-detect** shows on the hovered monitor row (or while it runs) instead of on
  every row.
- With two or more displays the header no longer repeats the mode the Displays
  list shows; it says how many there are.
- Chips are at least 26 px wide, with a 26 px hit area, so the layout's − and +
  are no longer slivers.

## 0.6.1

- **Built-in panels offer scaled resolutions.** A laptop panel's EDID usually
  lists only its native mode (the XPS 13: just 2560x1600), so the Resolution
  row was hidden, as in Omarchy's own monitor panel. The GPU's scaler drives
  smaller sizes fine: on the XPS 13 (xe), 1920x1200@120 and 1680x1050@60
  applied as asked. For eDP/LVDS/DSI outputs Display now adds the common sizes
  of the same shape below native (down to 720p), labelled "scaled", at the
  native rate. They are applied with a live rule and saved with
  omarchy-hyprland-monitor-persist, like other modes the panel does not
  advertise. External monitors are unchanged.

## 0.6.0

**Omarchy keeps the settings.** Omarchy 4.6's monitor panel saves mode, scale,
rotation and position per physical monitor and re-applies them on load and on
hotplug. Display saved the same things in its own files, and Omarchy's applied
last, so the two disagreed. Display now changes monitors through Omarchy's own
helpers:

- Resolution and rate: `omarchy-hyprland-monitor-resolution`. A mode the
  monitor does not advertise (the XPS 13's 60 Hz, a kernel-only resolution) is
  applied live and saved with `omarchy-hyprland-monitor-persist`.
- Scale: `omarchy-hyprland-monitor-scaling`.
- Arrangement: `omarchy-hyprland-monitor-layout` (every position in one eval).
- Mirroring an external onto the laptop panel:
  `omarchy-hyprland-monitor-internal-mirror`. Other mirrors and switching an
  output off stay live-only.
- The helpers run one at a time, like the stock panel's queue; a helper's
  error is shown on the page.
- **Omarchy monitor settings** opens Omarchy's panel on the same screen.
- **Removed:** `~/.config/deck/monitors.json` / `monitors.lua`, the Hyprland
  applier `hypr/monitors.lua`, its `monitor.added` re-apply (Omarchy re-applies
  on arrival), the stale-applier regeneration, and the auto-save of changes
  made by other tools. **Positions per set of monitors are dropped**: Omarchy
  keeps one position per monitor.

## 0.5.0

- Custom tile navigation now stays inside the originating Deck panel rather than
  using global IPC, so opening the page cannot jump to another monitor.

- Resolution, refresh rate and scale controls are available on a single-monitor
  machine; the multi-monitor layout canvas collapses away when it is not useful.
- The last enabled output cannot be turned off from the page. Action errors are
  shown instead of failing silently.
- Fast brightness drags queue the latest value instead of dropping the final
  setting while the helper is running. Scale labels no longer show trailing zeroes.
- Deck's monitor applier reconciles `GDK_SCALE` from the active monitors, keeping
  the existing per-monitor and hotplug rules rather than invoking a competing
  focused-monitor config writer.
- Animations honor reduced motion, and the UI ships an English translation
  catalog with live language bindings.

## 0.4.1

- Holding the large tile shows Deck's progress hairline, like every other tile (needs Deck 0.10.5).

## 0.4.0

Saved settings follow the monitor, not the port.

- **Mode and scale are saved per monitor**, keyed on the EDID description (make,
  model, serial) and written as `desc:` rules, instead of per connector name.
  The same monitor on another port or dock gets its own settings back.
- **Positions are saved per set of monitors.** A layout applies only when
  exactly the monitors it was arranged with are enabled; any other combination
  gets `auto` placement instead of two screens saved at `0x0` overlapping.
  `hypr/monitors.lua` re-applies the matching layout on `monitor.added` and
  `monitor.removed`, because a hotplug does not re-run the config.
- The record (`~/.config/deck/monitors.json`) keeps monitors that are not
  plugged in. The generated `~/.config/deck/monitors.lua` is data only and calls
  the plugin's `hypr/monitors.lua`. It now goes at the **end** of
  `monitors.lua`, guarded by `io.open`; see the README.
- **Disabled and mirrored outputs are no longer saved.** A saved `disabled = true`
  would have left a clamshell-disabled laptop panel black when the lid opened
  undocked.
- **The mode is saved explicitly.** Hyprland reads a monitor's mode list only at
  connect, and a reload does not re-read it. An ASUS XG27UCG behind an OWC
  Thunderbolt 3 dock came up with a list that stopped at 1440p while the kernel
  had 4K. `"preferred"` kept choosing 1440p; an explicit `3840x2160@60` is
  accepted as a custom mode.
- **The Resolution picker also offers the kernel's resolutions** from sysfs, at
  60 Hz, so a monitor in that state can still be set to its real resolution.
- **Changes made by any tool are saved**, not only the page's own: Omarchy's
  display panel, its scale keys, `hyprctl eval`. Before, a scale set from
  Omarchy's panel was overwritten by the older saved value on the next replug.
  A change counts only while the same monitors have been connected for 8 s, so
  the fallback mode Hyprland shows right after a plug-in is never saved as a
  choice.
- Hyprland's `monitoradded`/`monitorremoved` events also restart that 8 s
  window. The 3 s poll alone can miss a disconnect shorter than itself, such as
  a re-detect.
- Starting up no longer `touch`es existing files. Omarchy builds a new bar per
  screen on every replug, and the moved mtime looked like a save.
- **Re-detect** per external monitor: a software unplug and replug (connector
  forced off, then back to `detect`) through `pkexec`, so Hyprland reads the
  full mode list again. The root half (`system/`) is installed once by
  `scripts/install-redetect.sh`; the button is hidden without it. DDC
  standby-and-wake was tried and rejected: the wake cannot reach a monitor whose
  link has dropped.
- **Apply no longer touches disabled or mirrored outputs.** It sent every
  monitor as an anchor, which could switch a clamshell-disabled laptop panel
  back on and, through `mirror = ""`, end a mirror.

## 0.3.24

- The 4x1 tile glyph uses Deck's fixed icon cell and the section's own icon, and
  is accent coloured only when the tile is active.
- The tile and page use a monitor glyph from the same icon set as the other
  Deck tiles.
- The Text size header no longer repeats the value shown in its row, and the
  rules around the Displays and Brightness sections are hidden with them, so a
  single-monitor machine no longer shows two rules a few pixels apart.

## 0.3.23

- A hold on the 4x1 Display tile opens the display page, matching the host gesture on non-custom tiles.

## 0.3.22

- **Apply sends the whole arrangement in one eval.** It used to apply only the
  monitor that was moved. Moving one output next to another can make Hyprland
  shift the other out of the way, so the applied layout did not match the
  preview: the staged monitor landed, the anchor was pushed aside, and the
  page saved the corner arrangement instead of the centred one.
- The staged monitors are now followed by every anchor's final position in a
  single `hl.monitor` script. Verified from the corner layout: one eval with
  eDP-1 at 8320x1080 then DP-1 at 8000x0 produced the centred, flush-below
  arrangement.

## 0.3.21

- The Deck tile is neutral: a display has no on/off state, so it no longer
  takes the selected fill that a toggleable section uses.

## 0.3.20

- A **4x1 tile** (`tileFull`) lists each monitor with its resolution and
  refresh rate, which the 2x1 summary cannot. A tap opens the display page.

## 0.3.19

- **Window management moved out.** Moving a window and swapping screens now
  live in the Sessions section, where they belong with workspaces. The Display
  page is arrangement, resolution, refresh rate, scale, brightness and text
  size. The active-window probe and actions were removed from this plugin too.

## 0.3.18

Resolution, scale, text size, and per-monitor brightness, reusing Omarchy's
own helpers.

- **Brightness** now goes through `omarchy-brightness-display --monitor`:
  internal backlight, Apple displays and DDC/CI externally. The ASUS answers
  and accepts DDC, so the slider controls the screen it is attached to,
  including when an external display is selected. The section hides when the
  helper reports nothing controllable.
- **Resolution** picker from `availableModes`, grouped and labelled by common
  aspect ratio. Selecting applies the highest rate at that resolution
  immediately. Modes below 720p and odd aspects are filtered out; the current
  resolution is always present.
- **Scale** presets (`1, 1.25, 1.6, 2, 3, 4`) cleaned with the same gcd rule as
  `omarchy-hyprland-monitor-scaling`, applied immediately.
- **Text size** stops (9–20 px) through `omarchy-display-text-size`, which
  scales the shell, GTK and terminals together.
- The rate list uses the selected resolution; rates remain immediate.

Verified: DP-1 listed 8 resolutions (16:9, 4:3, 5:4), 6 scales and DDC
brightness 100; eDP-1 listed its single resolution, 6 scales and internal
brightness 100; current resolution, scale and text size re-applied without
error.

## 0.3.17

- Duplicate rate entry fixed. When the internal panel was already at 60 Hz,
  the current-mode entry added 60 and did not mark it as seen, so the internal
  60 Hz fallback added a second 60. The current entry now marks its rate seen;
  eDP-1 lists 60 and 120 once each.

## 0.3.16

- The confirmation row says **Pending changes** before Apply/Cancel, so a
  staged layout is named in the UI rather than implied by two buttons.

## 0.3.15

Refresh rates apply when chosen.

- A selected rate now applies immediately. It was staged, and the Apply row
  lives with the layout controls below Brightness, so from the rate dropdown
  the confirmation was off-screen and the choice looked like it did nothing.
- The rate rule uses the display's **live** position, so applying a rate can
  never also apply a staged, unconfirmed position.
- The rate control is hidden for a mirrored output, which has no independent
  rate to set.

Verified: applying 60 put eDP-1 at 60 Hz and the label followed; applying 120
restored 120.002.

## 0.3.14

Refresh rates that actually apply, and brightness on the right display.

- `availableModes` reports `WxH@RHz`, but `hl.monitor` wants `WxH@R`. Passing
  the Hz form back was silently rejected, which is why choosing a rate did
  nothing. The mode strings are normalised before they reach Hyprland.
- The XPS 13 internal panel advertises only `2560x1600@120`, so the dropdown
  had one entry. The native `2560x1600@60` mode is accepted but not
  advertised; internal panels (`eDP`, `LVDS`, `DSI`) now get a 60 Hz fallback
  at their current resolution.
- **Brightness follows the selected display.** It is shown only for an
  internal display, because brightnessctl addresses the laptop backlight and
  would move the wrong screen when an external monitor is selected.

Verified: eDP-1 lists 60 and 120 Hz; applying 60 put the live rate at 60 and
restoring 120 brought it back; DP-1 (external) hides Brightness and lists its
12 rates.

## 0.3.13

Section order by what is used most.

- **Displays** (selection, refresh rate, mirror) comes first, directly under
  the hero.
- **Brightness** follows.
- **Layout** (the drag preview and its controls) is below both, since
  selecting a monitor and setting its rate is the common action.
- **Windows** is last.
- Mirror moved inside the Displays section, next to the monitor it targets.

## 0.3.12

- The standalone panel's scrollbar is hidden. It overlaid the right edge of
  the page and blocked the controls there. Wheel and touch scrolling remain.

## 0.3.11

Control layout in the preview footer.

- The zoom controls (`Fit`, `−`, `+`) are pinned to the right edge as one
  row. Fit is inserted to the left of the zoom buttons, so showing it never
  shifts them.
- The view controls sit directly under the preview and do not move when a
  pending edit appears.
- **Apply / Cancel** have their own line below the view controls.

## 0.3.10

Collapsible sections and a real refresh-rate picker.

- **Sections are collapsible** from their header; Displays, Windows and
  Brightness each carry a chevron. The layout preview stays open.
- **Refresh rate** for the selected display, read from the compositor's
  `availableModes` at the current resolution. DP-1 advertises 12 rates here,
  including 59.94 and 159.98. The mode in use is included even when the panel
  does not advertise it, so a custom 60 Hz mode is not invisible.
- A rate choice is **staged** like a position; Apply applies mode and position
  in one `hl.monitor` rule, Cancel discards it. Selecting a monitor resets the
  open rate list.
- The Displays list shows the staged rate for a display until it is applied or
  cancelled.

## 0.3.9

Fit and refit behaviour.

- An **invalid staged layout no longer moves the view**. The fit follows the
  live arrangement plus a staged position only when the staged layout is
  valid; a detached placement cannot drag the preview out to chase it.
- Refits are **animated** (160 ms). The first fit on opening the page is not
  animated, so the panel does not zoom out from an empty preview.
- The transient overflow pan now **animates back** when a drop settles; it
  used to snap back instantly.
- A staged drop no longer waits for the state settle. Staging changes nothing
  live, so the bindings reapply the staged position immediately and the fit
  updates at once. Only Apply holds the preview, because only Apply changes
  the live state.
- Pending entries are pruned when their display disappears (unplugged,
  disabled or mirrored), so a staged position cannot be applied to a screen
  that is gone.
- The state poll is 3 s instead of 5 s.

## 0.3.8

Zoom, and exact proportions.

- **Wheel over the preview to zoom**, about the pointer. The `−` / `+` chips
  zoom about the centre. **Fit** resets zoom and pan.
- One `scale` now drives the transform, the rectangle sizes and the snap
  limits. Previously the drawn rectangles had a 16x12 px floor, so at small
  scales the visual edges no longer matched the logical positions the snap
  and guides used. That was the inaccurate snapping and wrong-looking
  proportions.
- Zoom is clamped to 0.25x .. 6x.

## 0.3.7

Staged edits and a draggable preview.

- **Drops are staged, not applied.** A drag records the target position in a
  pending overlay; the live monitors are untouched until **Apply**. Multiple
  displays can be staged before applying. **Cancel** discards them all.
- The pending overlay feeds the geometry, the snap candidates and the
  validity check, so the preview and the invalid-layout strip describe what
  Apply would do, not the old arrangement.
- Apply holds the preview in place until the compositor reports the new
  positions, then drops the staged copy, so there is no frame where the
  preview falls back to the old state.
- **Drag the empty part of the preview to pan it**; **Fit** resets the pan.
  The automatic overflow pan remains separate and resets on drop.
- The Apply label becomes **Apply anyway** when the staged layout is invalid.

## 0.3.6

Overflow: a drag is no longer stopped by the edge of the preview.

The preview was clamped to its own bounds, so a display could not reach a
snap position that lay outside the fitted view. The bottom placements were
the visible casualty: the display hit the bottom of the preview before it
could reach the bottom edge or the bottom corners of another display.

When a dragged display reaches an edge, the view now pans by the amount the
display would have overflowed, and the display stays at the edge while its
world position keeps following the pointer. The pan is reset and the view
refitted when the drag settles. The preview is clipped so the panned
arrangement cannot draw over the rest of the panel.

Verified in the running shell with the in-page hook: dragging to the bottom
placement panned by 12 px and dropped at the exact bottom edge; dragging to
the bottom-right corner panned by 12 px and dropped at exactly
`(-5199, 255)` with `corner · flush right → DP-1 · flush below → DP-1` and
both guides.

## 0.3.5

The real cause of the display jumping to the top-left when a drag started.

The x and y of each monitor were held by a `Binding` that is switched off while
dragging. `Binding` defaults to restoring the value the property had before
the binding was applied, which is 0. So the moment `dragging` became true, x
and y snapped to 0,0, and the pointer delta was then applied from there. The
snap and the guides were correct; the item they were computed for was in the
wrong place.

`restoreMode: Binding.RestoreNone` keeps the current position when the binding
is disabled. Verified with a real synthetic drag injected through Hyprland's
Lua API: the press logged the item at (149,29), and the first movement logged
(149,29) rather than (0,0); the preview followed the pointer and the status
updated.

## 0.3.4

The drag was being destroyed by the state poll.

The monitor state replaces its array on every poll, even when nothing moved.
That array was fed straight into the Repeater, so every five seconds, and
after every action, every delegate was destroyed and recreated. Mid-drag this
removed the item under the pointer and recreated the monitors at 0,0, while
the guides stayed at their old coordinates. That is the "moving around the
viewport" behaviour.

The canvas now keeps a snapshot of the arrangement. It is compared by value
and only replaced when something actually changed, and it is never replaced
while a drag is running; a deferred sync is applied when the drag settles.

Verified in the running shell by starting a simulated drag and forcing a
state refresh mid-drag: the same delegate survived, `dragging` stayed true,
and the guides and status were unchanged.

## 0.3.3

Fix the drag itself, which 0.3.2 got wrong in two places.

- **The Deck page lives inside a ScrollView, and its flickable stole the
  drag** as soon as the pointer moved. The display never followed the pointer.
  The monitor MouseArea now sets `preventStealing`, and so does the brightness
  slider.
- **Qt's `drag.target` was replaced with explicit pointer-delta movement.**
  The built-in drag moves the item from the pointer delta, and depending on
  handler ordering it could overwrite the snapped position after `moveDrag`
  had computed it. The pointer delta is applied, the snap is computed, and the
  snapped position is what stays.
- Verified in the running shell with a simulated drag: the item moves to the
  snapped position, both guides render, and the status reports
  `corner · flush right → DP-1 · bottom edges → DP-1` with the exact drop
  coordinates.

## 0.3.2

The free-drag interaction from the Deck mock, ported into the panel.

- **Complete-placement snapping** replaces the per-axis snap. A candidate is a
  whole placement relative to another display, so a snap always produces a
  touching layout instead of aligning an edge at a distance.
- **Tolerances**: edge 12 screen px, corner 8, centre line 5. A corner is two
  edge-type alignments; a centred line uses its own tighter limit so it cannot
  steal an edge connection on displays of different sizes.
- **Corner to corner**, including the diagonal placement where two corners
  meet. Corner contact counts as attached.
- **Guides** at the matched lines and a marker where they cross, plus a status
  row with the alignment and the exact coordinates.
- **Hysteresis**: hold 1.5x for 160 ms, with a timer so a held snap releases
  even if the pointer stops moving. A shaky hand cannot knock it loose.
- **Minimum overlap** at the ends of an edge, so the strip just past an edge
  still connects instead of doing nothing.
- **Invalid layout** strip: a display that shares no edge or corner, or an
  overlap, is reported rather than silently accepted.
- The eight preset boxes are gone; dragging with guides is the whole
  placement control.
- Preview fit reserves half a display of drag room on each side, which suits
  the narrow panel.

## 0.3.1

Free placement.

- **Drag any display** in the layout preview and drop it anywhere. The drop is
  sent as an exact logical-pixel position, so this is not limited to the eight
  presets.
- Snapping: within about 8 screen pixels of another screen's edge or centre
  line, the drop aligns to it; elsewhere it lands exactly where released.
- A dragged screen that overlaps another is outlined in the urgent colour.
  Hyprland accepts overlaps at runtime, so this warns rather than blocks; a
  drop still applies.
- The preview is taller, so a drag resolves to a finer logical position (the
  scale is set by the shortest axis).
- Boxes remain for exact edge and corner presets. Click-without-drag selects a
  screen.
- The preview no longer fights the drag: position bindings are suspended while
  dragging and re-applied from what Hyprland reports after the round trip.

## 0.3.0

Spatial placement and windows.

- **Eight placement boxes** around the reference monitor replace the four
  Left / Right / Above / Below buttons: four edge boxes and four corners.
  Edge boxes centre the target on the edge, corner boxes place it diagonally
  outside the corner. A box a monitor already occupies is not drawn.
- **Move** sends the focused window to the other monitor, through the
  workspace that monitor is showing.
- **Swap screens** swaps the two monitors' active workspaces, moving every
  window between them at once. Hyprland has no primary-output flag, so this is
  the practical primary/secondary control.
- Window actions do not rewrite the layout file: they do not change the
  arrangement.
- `hl.dsp.*` calls are dispatchers and must be run through `hl.dispatch()`
  after being constructed. `hl.monitor()` rules are applied directly. That
  difference is why the two paths look different in `State.qml`.

## 0.2.0

Multi-monitor arrangement.

- **Layout preview** to scale, in scaled logical pixels, with every enabled
  output drawn where Hyprland has it. Click a monitor to select it.
- **Position** moves the selected monitor left, right, above or below the
  others through Hyprland's `auto-*` positions, so the geometry is computed by
  the compositor instead of assumed by the plugin.
- **Displays** list: mode and refresh per output, plus an on/off switch.
- **Mirror** the selected output onto another one.
- The arrangement is written to `~/.config/deck/monitors.lua` after every
  change. Hyprland forgets a live rule on reload, so this file is the way to
  keep it; the README shows the one-line `dofile` to add to `monitors.lua`.
- A tap on a Deck tile with no toggle now opens the page instead of doing
  nothing. Display uses this: it has no single on/off.

## 0.1.0

First release.

- Standalone Omarchy bar widget and Deck section: brightness and refresh rate.
- Brightness through brightnessctl; refresh through Hyprland's monitor command,
  with the 60 Hz option offered only when the display actually advertises one.
- No helper script: state is read from brightnessctl and hyprctl directly.
