import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string gestureFile: home + "/.config/hypr/touchpad-gestures.lua"
  readonly property string hyprlandLua: home + "/.config/hypr/hyprland.lua"
  readonly property string settingsFile: home + "/.config/omarchy/touchpad-gestures/settings.json"

  property var settings: ({
    enabled: true,
    up: "workspace_prev",
    down: "workspace_next",
    left: "cycle_prev",
    right: "cycle_next"
  })
  property bool loaded: false
  property bool loadFailed: false

  readonly property var defaults: ({
    enabled: true,
    up: "workspace_prev",
    down: "workspace_next",
    left: "cycle_prev",
    right: "cycle_next"
  })

  GestureActions { id: gestureActions }

  Timer {
    id: watchTimer
    interval: 5000
    repeat: true
    running: false
    onTriggered: root.watchSettings()
  }

  Component.onCompleted: root.loadSettings()

  function shQuote(s) {
    return "'" + String(s).replace(/'/g, "'\\''") + "'";
  }

  function writeFileWith(proc, path, contents) {
    var dir = String(path).replace(/\/[^\/]*$/, "");
    proc.command = ["sh", "-c",
      "mkdir -p " + root.shQuote(dir) + " && cat > " + root.shQuote(path) + " << 'OMARCHYEOF'\n" + contents + "\nOMARCHYEOF"];
    proc.running = true;
  }

  function loadSettings() {
    loadSettingsProc.running = true;
  }

  function mergeSettings(obj) {
    var s = {};
    s.enabled = (obj.enabled !== undefined) ? obj.enabled : root.defaults.enabled;
    s.up = (obj.up !== undefined) ? obj.up : root.defaults.up;
    s.down = (obj.down !== undefined) ? obj.down : root.defaults.down;
    s.left = (obj.left !== undefined) ? obj.left : root.defaults.left;
    s.right = (obj.right !== undefined) ? obj.right : root.defaults.right;
    return s;
  }

  function persistSettings() {
    root.writeFileWith(persistProc, root.settingsFile, JSON.stringify(root.settings, null, 2));
  }

  function applySettings() {
    var lua = gestureActions.generateLua(root.settings);
    root.writeFileWith(applyProc, root.gestureFile, lua);
  }

  function watchSettings() {
    if (!root.loaded) return;
    watchSettingsProc.running = true;
  }

  function finalizeLoad() {
    if (root.loadFailed) {
      root.settings = root.defaults;
      root.persistSettings();
    }
    root.applySettings();
    root.loaded = true;
    watchTimer.running = true;
  }

  function ensureHyprlandInclude() {
    appendIncludeProc.command = ["sh", "-c",
      "printf '\\n-- community.touchpad-gestures\\nrequire(\"hypr.touchpad-gestures\")\\n' >> " + root.shQuote(root.hyprlandLua)];
    ensureIncludeProc.running = true;
  }

  function reloadHyprland() {
    reloadProc.running = true;
  }

  Process {
    id: loadSettingsProc
    command: ["cat", root.settingsFile]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var obj = JSON.parse(String(text || ""));
          root.settings = root.mergeSettings(obj);
          root.loadFailed = false;
        } catch (e) {
          root.loadFailed = true;
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.loadFailed = true;
      root.finalizeLoad();
    }
  }

  Process {
    id: watchSettingsProc
    command: ["cat", root.settingsFile]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var obj = JSON.parse(String(text || ""));
          var merged = root.mergeSettings(obj);
          var changed = false;
          if (merged.enabled !== root.settings.enabled) changed = true;
          if (merged.up !== root.settings.up) changed = true;
          if (merged.down !== root.settings.down) changed = true;
          if (merged.left !== root.settings.left) changed = true;
          if (merged.right !== root.settings.right) changed = true;
          if (changed) {
            root.settings = merged;
            root.applySettings();
          }
        } catch (e) {
          // ignore parse errors during watch
        }
      }
    }
  }

  Process {
    id: persistProc
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("TouchpadGestures: failed to save settings");
    }
  }

  Process {
    id: applyProc
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.ensureHyprlandInclude();
        root.reloadHyprland();
      } else {
        console.warn("TouchpadGestures: failed to write gesture file");
      }
    }
  }

  Process {
    id: ensureIncludeProc
    command: ["grep", "-q", "community.touchpad-gestures", root.hyprlandLua]
    onExited: function(exitCode) {
      if (exitCode === 0) return;
      appendIncludeProc.running = true;
    }
  }

  Process {
    id: appendIncludeProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("TouchpadGestures: could not append require to hyprland.lua");
      }
    }
  }

  Process {
    id: reloadProc
    command: ["hyprctl", "reload"]
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("TouchpadGestures: hyprctl reload failed");
      }
    }
  }
}
