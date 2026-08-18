# Agents.md — Omarchy Touchpad Gestures Plugin

## Project Overview

A Quattro/Quickshell plugin that provides a configurable interface for **3-finger touchpad gestures** on Omarchy. The plugin configures Hyprland's native gesture engine via a generated Lua fragment. No custom gesture recognizer, no libinput daemon.

**Plugin ID:** `community.touchpad-gestures`
**Installed at:** `~/.config/omarchy/plugins/community.touchpad-gestures/`
**Status:** Working end-to-end (verified on Hyprland 0.56.2).

---

## File Layout

```
<repo>/ (= installed plugin dir)
├── manifest.json        # kinds: service, panel, bar-widget
├── Service.qml          # watches settings, generates Lua, reloads Hyprland
├── GestureActions.qml   # action registry + Lua code generation
├── Panel.qml            # settings UI (BorderSurface card, 4 dropdowns)
├── BarWidget.qml        # bar gear button (\ueb52) that toggles the panel
├── README.md
└── AGENTS.md

~/.config/omarchy/touchpad-gestures/settings.json   # user settings (OUTSIDE plugin dir!)
~/.config/hypr/touchpad-gestures.lua                # generated fragment (do not edit)
```

Settings live OUTSIDE the plugin dir: writing inside the plugin dir triggers the shell's `Local plugin changed` watcher, which reloads and tears down the panel mid-use.

---

## Data Flow

```
Panel dropdown change → settings.json (outside plugin dir)
        ↓
Service.qml 5s watcher detects change → GestureActions.generateLua()
        ↓
Write ~/.config/hypr/touchpad-gestures.lua
        ↓
require("hypr.touchpad-gestures") in ~/.config/hypr/hyprland.lua (appended once)
        ↓
hyprctl reload → hl.gesture() bindings active
```

---

## Action Registry (GestureActions.qml)

Every generated action MUST wrap the dispatcher in `hl.dispatch(...)` inside a function (see API rules below).

| Action ID | Label | Generated action body |
|-----------|-------|----------------------|
| `none` | None | (no gesture emitted) |
| `workspace_prev` | Previous workspace | `hl.dispatch(hl.dsp.focus({ workspace = "e-1" }))` |
| `workspace_next` | Next workspace | `hl.dispatch(hl.dsp.focus({ workspace = "e+1" }))` |
| `focus_left` | Focus left | `hl.dispatch(hl.dsp.focus({ direction = "l" }))` |
| `focus_right` | Focus right | `hl.dispatch(hl.dsp.focus({ direction = "r" }))` |
| `focus_up` | Focus up | `hl.dispatch(hl.dsp.focus({ direction = "u" }))` |
| `focus_down` | Focus down | `hl.dispatch(hl.dsp.focus({ direction = "d" }))` |
| `cycle_next` | Cycle next window | `hl.dispatch(hl.dsp.window.cycle_next())` |
| `cycle_prev` | Cycle previous window | `hl.dispatch(hl.dsp.window.cycle_next({ next = false }))` |

Full generated line shape:
```lua
hl.gesture({ fingers = 3, direction = "up", action = function() hl.dispatch(hl.dsp.focus({ workspace = "e-1" })) end })
```

### Default Configuration
```json
{
  "enabled": true,
  "up": "workspace_prev",
  "down": "workspace_next",
  "left": "cycle_prev",
  "right": "cycle_next"
}
```
Left/right mirror Omarchy's own ALT+TAB / ALT+SHIFT+TAB bindings (`tiling.lua:44-45`).

---

## Hyprland 0.56 Lua API — Verified Rules

Hard-won findings (Hyprland 0.56.2, Lua-first config). Violating any of these makes gestures silently do nothing:

1. **`hyprctl dispatch <dispatcher-string>` is broken in 0.56.** It wraps the string as `return hl.dispatch(workspace e+1)` → Lua parse error. Never generate `hl.exec_cmd("hyprctl dispatch ...")`. Use `hl.dsp.*` callables.
2. **`hl.gesture` `action` must be a function (or string)** — passing a bare dispatcher object fails config load: `field "action": string type requires a string`.
3. **Inside the action lambda, wrap with `hl.dispatch(...)`.** `hl.dsp.focus({...})` only *constructs* a dispatcher object; without `hl.dispatch()` it is never executed (this is why `o.bind` can pass the call directly but gesture lambdas cannot).
4. **Dispatch is synchronous.** After `hl.dispatch(hl.dsp.focus({ workspace = "e+1" }))`, `hl.get_active_workspace().name` immediately reflects the new workspace.
5. **`hl.exec_cmd(cmd)`** runs a shell command; fine as an escape hatch.

### Verified working dispatchers
- `hl.dsp.focus({ workspace = "e+1" | "e-1" | "previous" | "<name>" })`
- `hl.dsp.focus({ direction = "l" | "r" | "u" | "d" })` (movefocus)
- `hl.dsp.window.cycle_next()` / `hl.dsp.window.cycle_next({ next = false })`
- `hl.dsp.window.move({ workspace = ..., follow = false })`, `hl.dsp.workspace.toggle_special("scratchpad")` (from Omarchy bindings)

### Useful API surface (probed at runtime)
- `hl.get_active_workspace()` → userdata with `.name`, `.id`, `.monitor`; also `get_workspace`, `get_workspaces`, `get_last_workspace`, `get_workspace_windows`
- `hl.notification.create({ title = ..., text = ..., timeout = ms })` — works from gesture actions
- `hl.timer(function() ... end, { type = "oneshot" | "repeat", timeout = ms })`
- `hl.dsp.workspace.rename` / `change_id` exist (untested)
- `hl.bind`, `hl.on`, `hl.get_active_window`, `hl.is_key_down`
- Probe technique: write top-level Lua into the fragment, `hyprctl reload`, have it `hl.exec_cmd("echo ... > /tmp/...")`; check `hyprctl configerrors`

---

## Plugin Enablement Model (critical)

- A **bar-widget plugin is enabled by its entry in `shell.json` → `bar.layout.*`**, NOT `plugins[]` (`listPlugins` computes `enabled = inBar(id)` for bar-widgets). This plugin lives only in `bar.layout.right`.
- `findEntryLocation` checks `bar.layout` before `plugins[]`, so service + panel still load. Keeping a `plugins[]` entry too is harmful: `omarchy plugin disable` removes only the bar entry, leaving the plugin enabled.
- **Gotcha:** `enablePlugin`/`putBarWidget` silently no-op when a `plugins[]` entry already exists. Direct shell.json edit is the supported move path (the shell watches shell.json and reloads).
- **IPC gotcha:** `omarchy-shell shell call <id> <method> <arg>` routes via `panelLoaders[id]` — only works while the panel is OPEN (returns `unknown` otherwise). `resetSettings` needs an explicit empty arg.
- Bar widget pattern: `WidgetButton` with `onPressed: root.bar.run("omarchy-shell shell toggle community.touchpad-gestures")` (same as menu plugin). Icon `\ueb52` = cod-settings sliders, CaskaydiaMono Nerd Font (the `omarchy` icon font has no settings glyph).

## Operating Rules

- **After ANY plugin QML change: sync to installed dir, then `omarchy restart shell`.** Mid-process reloads keep stale in-memory compiled QML (causes blank panels, phantom load errors like `File name case mismatch`).
- Verify panel painting with a full-screen `grim` capture (physical = logical × 1.25 on eDP-1); panel layer namespace `omarchy-touchpad-gestures`, count via `hyprctl layers | grep -c touchpad`.
- Quickshell logs: `~/.local/state/quickshell/log.log` and `/run/user/1000/quickshell/by-id/<id>/log.log`.
- The service regenerates Lua only on settings change (watcher); startup `loadSettings` does not rewrite the fragment.

---

## How to Test

```bash
# 1. Open panel (bar gear button, or:)
omarchy-shell shell summon community.touchpad-gestures

# 2. Change a setting in the panel, then within ~5s:
cat ~/.config/omarchy/touchpad-gestures/settings.json
cat ~/.config/hypr/touchpad-gestures.lua
hyprctl configerrors   # must stay empty

# 3. Physical 3-finger swipes: up/down switch workspaces, left/right cycle windows
# 4. 2-finger scroll must remain unaffected
```

## Commands Reference

```bash
omarchy plugin enable/disable/list community.touchpad-gestures
omarchy-shell shell rescanPlugins
omarchy-shell shell summon community.touchpad-gestures '{}'
omarchy-shell shell toggle community.touchpad-gestures
omarchy-shell shell listPlugins
hyprctl reload && hyprctl configerrors
```

---

## Limitations / Out of Scope

- Only 3-finger up/down/left/right. No corner, diagonal, 4-finger, 2-finger, custom commands, profiles.
- Notifications on gesture actions and workspace naming are **out of scope** for this plugin (see ideas below).

## Future Plugin Ideas (noted, out of scope here)

1. **Workspace window indicator** — bar widget showing indicators (dots/icons) for windows on the active workspace, so maximized/fullscreen users know more windows exist. Related precedent: `omarchy.workspaces` widget.
2. **Workspace enhance features** — configurable workspace names + notification on workspace switch showing the workspace name. Verified building blocks: `hl.get_active_workspace().name` (synchronous after dispatch), `hl.notification.create({...})`, `hl.timer(fn, { type = "oneshot", timeout = ms })`, `hl.dsp.workspace.rename`/`change_id` (untested).
3. **Tweaks hub (Tier 1)** — a panel plugin listing all plugins from `pluginRegistry` (`listPlugins` gives id/name/kinds/enabled/canDisable) with enable/disable toggles and a "Configure" button that summons any plugin declaring kind `panel` — solving discoverability for plugins without a bar widget. Tier 2 (auto-rendered settings) needs a manifest settings-schema convention.
