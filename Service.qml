import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string gestureFile: home + "/.config/hypr/touchpad-gestures.lua"
  readonly property string hyprlandLua: home + "/.config/hypr/hyprland.lua"

  GestureActions { id: gestureActions }

  SettingsStore {
    id: store
    onSettingsUpdated: root.applySettings()
  }

  function applySettings() {
    gestureView.setText(gestureActions.generateLua(store.settings));
  }

  function ensureHyprlandInclude() {
    var content = hyprView.text();
    if (content.indexOf("io.github.shashikanth171.touchpad-gestures") === -1) {
      if (content.length > 0 && content.charAt(content.length - 1) !== "\n") content += "\n";
      hyprView.setText(content + "-- io.github.shashikanth171.touchpad-gestures\nrequire(\"hypr.touchpad-gestures\")\n");
    }
    root.reloadHyprland();
  }

  function reloadHyprland() {
    reloadProc.running = true;
  }

  FileView {
    id: gestureView
    path: root.gestureFile
    blockWrites: true
    onSaved: root.ensureHyprlandInclude()
    onSaveFailed: console.warn("TouchpadGestures: failed to write gesture file")
  }

  FileView {
    id: hyprView
    path: root.hyprlandLua
    blockAllReads: true
    blockWrites: true
    onSaveFailed: console.warn("TouchpadGestures: could not append require to hyprland.lua")
  }

  Process {
    id: reloadProc
    command: ["hyprctl", "reload"]
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("TouchpadGestures: hyprctl reload failed");
        return;
      }
      errorsProc.running = true;
    }
  }

  Process {
    id: errorsProc
    command: ["hyprctl", "configerrors"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var out = String(text || "").trim();
        if (out.length > 0) {
          console.warn("TouchpadGestures: Hyprland reported config errors:\n" + out);
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("TouchpadGestures: hyprctl configerrors exited with code " + exitCode);
      }
    }
  }
}