# Lid Awake

**Close the lid. Your agent keeps working on Omarchy.**

Lid Awake keeps an Omarchy laptop awake *and unlocked* with the lid shut: no
suspend, no lock screen, no screensaver.

Built for work you walk away from: an agent session, a build, a download. Shut
the lid, bag the laptop, open it an hour later: still running, still unlocked,
still exactly where you left it. Close the lid, come back to a finished job
instead of a lock screen.

Most lid plugins stop at suspend. This one also defeats the compositor's
lid-close lock and the idle timer. That is the difference between *the process survived*
and *you can still type into it*.

## Install

It comes with [OmaCentral](../../README.md) as a tile; the section installs its
`agent-mode` helper into `~/.local/bin` the first time it loads.

**Optional: also in the indicator cluster.**

```bash
bash ~/.local/share/omacentral/sections/lid-awake/install.sh
```

Concealed when off, revealed when you hover the indicators, ordered with the
rest of the group. `install.sh --uninstall` reverses it. Omarchy has no
extension point for third-party indicators, so this patches a clone of the
stock indicators plugin.

### One manual step

Omarchy's lid binding runs `omarchy-system-lid-close`, which locks. Nothing a
user-space inhibitor can do will stop a compositor binding, so point it at this
plugin instead:

```lua
-- ~/.config/hypr/bindings.lua
hl.unbind("switch:on:Lid Switch")
o.bind("switch:on:Lid Switch", nil,
  os.getenv("HOME") .. "/.local/bin/agent-mode lid-close", { locked = true })
```

Then check there's exactly **one** lid bind. A duplicate means a double lock:

```bash
hyprctl reload && hyprctl configerrors
hyprctl binds | grep -c 'switch:on:Lid Switch'   # must be 1
```

Skip this and the machine stays awake but still locks, which is precisely the
problem you installed it to avoid.

## In OmaCentral

One of [OmaCentral](../../README.md)'s default sections. OmaCentral installs it on its own into
`~/.local/share/omacentral/sections/lid-awake/`, from `sections/lid-awake/` in this repository, and
updates or removes it on its own from **Sections**. If it is not on the grid, press
**Edit → + Add** and pick Lid Awake.

## Use it

Click the laptop icon, or from a terminal:

```bash
agent-mode                       # toggle
agent-mode status                # {"enabled":false,...}
agent-mode on | off | toggle
agent-mode lid-close             # what the Hyprland binding calls
```

The bar updates from either side within a second. Flip it in a terminal and
watch the icon follow. No click needed.

## How it works

"Lid does nothing" is not one setting. Three separate things react to a lid
close, so three separate things have to be told not to:

| What | How |
|---|---|
| logind suspends on lid close | `systemd-inhibit` block on `handle-lid-switch:sleep:idle` |
| Hyprland locks on lid close | the binding above calls `agent-mode lid-close` |
| Idle screensaver (150 s) and lock (300 s) | `omarchy-toggle-idle stay-awake` |

**No root.** `man 5 logind.conf`: low-level inhibitor locks are honoured
regardless of `LidSwitchIgnoreInhibited`, so `HandleLidSwitch` stays at its
default and a plain user inhibitor still wins.

## Notes

- **The helper is the source of truth.** The widget never assumes a toggle
  worked; it re-reads. An inhibitor can be released by logind, by the helper, or
  by a logout, and a cached flag would keep showing "on".
- **State lives in `~/.local/state/agent-mode`, deliberately not under
  `~/.local/state/omarchy/indicators`.** The shell's idle service watches that
  directory and drops refreshes while its probe is in flight; writing there
  raced it and left `stayAwake=false` with the lock timer armed.
- **Your previous idle preference is restored.** Enabling Lid Awake records whether
  Omarchy's Stay Awake was already on. Turning it off returns to that state instead
  of unconditionally enabling idle locking. The saved value is in
  `~/.local/state/agent-mode/idle-before` only while the mode is active.
- **The OmaCentral page shows health, not just a toggle.** `agent-mode status` reports the
  live inhibitor, idle Stay Awake state, and whether the Hyprland lid binding is
  installed. The page shows all three and disables repeated toggles while one runs.
- **No dependencies beyond Omarchy.** `systemd-inhibit`, `loginctl`, and
  Omarchy's own helpers. No Python, no root, no extra packages.

## Requirements

Omarchy 4.x, `systemd-inhibit`, `loginctl`.

## Licence

Apache-2.0, as OmaCentral.
