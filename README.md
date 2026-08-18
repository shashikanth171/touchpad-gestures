# Omarchy Touchpad Gestures

A Quattro/Quickshell plugin that provides a configurable interface for **3-finger touchpad gestures** on Omarchy. It configures Hyprland's native gesture engine — no custom recognizer, no libinput daemon.

## Installation

```bash
mkdir -p ~/.config/omarchy/plugins/community.touchpad-gestures
cp /path/to/plugin/* ~/.config/omarchy/plugins/community.touchpad-gestures/
omarchy-shell shell rescanPlugins
omarchy plugin enable community.touchpad-gestures
```

## Enable / Disable

```bash
omarchy plugin enable community.touchpad-gestures
omarchy plugin disable community.touchpad-gestures
```

Because the plugin ships a bar widget, enablement is its place in `bar.layout` in `~/.config/omarchy/shell.json` (the `enable`/`disable` commands manage this for you).

## Configuration

Press the **gear button** in the bar's right region, or:

```bash
omarchy-shell shell summon community.touchpad-gestures
```

Configure each 3-finger directional gesture independently.

## Defaults

| Gesture              | Default action                              |
| -------------------- | ------------------------------------------- |
| 3-finger swipe up    | Previous workspace                          |
| 3-finger swipe down  | Next workspace                              |
| 3-finger swipe left  | Cycle previous window (like Alt+Shift+Tab)  |
| 3-finger swipe right | Cycle next window (like Alt+Tab)            |

Available actions: None, Previous/Next workspace, Focus left/right/up/down, Cycle next/previous window.

## How It Works

1. The panel persists changes to `~/.config/omarchy/touchpad-gestures/settings.json`.
2. The service watches that file and generates `~/.config/hypr/touchpad-gestures.lua`.
3. On first enable, it appends `require("hypr.touchpad-gestures")` to `~/.config/hypr/hyprland.lua`.
4. Hyprland loads the fragment and registers native `hl.gesture()` bindings.
5. Changing a gesture rewrites the fragment and reloads Hyprland.

> Note: the settings file lives **outside** the plugin directory so writing it does
> not trigger the shell's plugin-dir file watcher (which would reload and tear
> down the panel mid-use).

## 2-Finger Behavior

Two-finger gestures are intentionally **not** handled by this plugin. Normal 2-finger scrolling and pinch continue to work normally.

## Limitations

- Only 3-finger directional gestures (up, down, left, right).
- No corner, diagonal, or 4-finger gestures.
- No 2-finger customization.

## Files

```
~/.config/omarchy/plugins/community.touchpad-gestures/
├── manifest.json
├── Service.qml          # watches settings, writes Lua fragment, reloads Hyprland
├── Panel.qml            # settings panel (summoned via IPC)
├── GestureActions.qml   # action registry + Lua code generation
└── BarWidget.qml        # bar gear button that toggles the panel

~/.config/omarchy/touchpad-gestures/settings.json   # user settings (persisted)
~/.config/hypr/touchpad-gestures.lua                # generated (do not edit)
```

## Uninstall

```bash
omarchy plugin remove community.touchpad-gestures
```

The generated Lua fragment and `require` line in `hyprland.lua` are left in place for manual cleanup.
