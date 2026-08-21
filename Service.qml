import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string gestureFile: home + "/.config/hypr/touchpad-gestures.lua"
  readonly property string hyprlandLua: home + "/.config/hypr/hyprland.lua"
  readonly property string shellConfig: home + "/.config/omarchy/shell.json"

  GestureActions { id: gestureActions }

  readonly property string pluginId: "io.github.shashikanth171.touchpad-gestures"

  // Mirrors whether shell.json still references the plugin. The service only
  // exists while enabled, so this starts true and is corrected by the first
  // shell.json evaluation.
  property bool pluginActive: true

  // Set when revertHyprland() deletes the fragment behind gestureView's back;
  // the next enabled applySettings() must force-past FileView's write dedupe.
  property bool fragmentReverted: false

  SettingsStore {
    id: store
    onSettingsUpdated: root.applySettings()
  }

  function referencesPlugin(obj) {
    if (!obj || typeof obj !== "object") return false;
    if (obj.id === root.pluginId) return true;
    for (var k in obj) {
      var v = obj[k];
      if (v && typeof v === "object" && root.referencesPlugin(v)) return true;
    }
    return false;
  }

  // shell.json is the source of truth for enablement, and disabling splices
  // the reference out BEFORE the service is destroyed — but persistence can
  // lag destruction, so destruction-time checks race it. Watching the file
  // instead is race-free: inotify only fires once the write landed. This also
  // catches disable paths that never destroy the service.
  function syncEnabledState() {
    var cfg;
    try {
      cfg = JSON.parse(shellView.text());
    } catch (e) {
      return;
    }
    var disabled = Array.isArray(cfg.disabledPlugins) && cfg.disabledPlugins.indexOf(root.pluginId) !== -1;
    var active = !disabled && root.referencesPlugin(cfg);
    if (active === root.pluginActive) return;
    root.pluginActive = active;
    if (active) root.applySettings();
    else root.revertHyprland(false);
  }

  function applySettings() {
    if (!root.pluginActive) return;
    if (!store.settings.enabled) {
      root.fragmentReverted = true;
      root.revertHyprland(false);
      return;
    }
    // FileView.setText skips writes that match its cached content; after a
    // revert that cache still equals freshly generated Lua. Write "" first
    // (blockWrites makes this synchronous) so the real content differs.
    if (root.fragmentReverted) {
      root.fragmentReverted = false;
      gestureView.setText("");
    }
    gestureView.setText(gestureActions.generateLua(store.settings));
  }

  function ensureHyprlandInclude() {
    var content = hyprView.text();
    if (content.indexOf(root.pluginId) === -1) {
      if (content.length > 0 && content.charAt(content.length - 1) !== "\n") content += "\n";
      hyprView.setText(content + "-- " + root.pluginId + "\nrequire(\"hypr.touchpad-gestures\")\n");
    }
    root.reloadHyprland();
  }

  function reloadHyprland() {
    reloadProc.running = true;
  }

  // Reverts everything the plugin wrote outside its own directory: deletes the
  // generated fragment, strips the marker comment and require line from
  // hyprland.lua, reloads Hyprland. Runs detached so the job survives service
  // teardown; idempotent. Primary disable detection is the shell.json watcher
  // (unguarded); guarded mode is the destruction-time backup and skips while
  // shell.json still references the plugin id — a plain shell restart/reload,
  // where the fresh service instance regenerates everything. The guard reads
  // disk and persistence can lag destruction, so a skipped backup cleanup is
  // expected whenever the watcher already handled the disable.
  function revertHyprland(guarded) {
    root.fragmentReverted = true;
    var script = "";
    if (guarded) {
      script += "if [ -f \"$3\" ] && jq -e --arg id " + root.pluginId + " "
        + "'[ .. | objects | select(.id? == $id) ] | length > 0' \"$3\" >/dev/null 2>&1; then\n"
        + "  exit 0\n"
        + "fi\n";
    }
    script += "rm -f -- \"$1\"\n"
      + "if [ -f \"$2\" ]; then\n"
      + "  sed -i \"/^-- io\\.github\\.shashikanth171\\.touchpad-gestures$/d\" \"$2\"\n"
      + "  sed -i \"/^require(\\\"hypr\\.touchpad-gestures\\\")$/d\" \"$2\"\n"
      + "fi\n"
      + "hyprctl reload >/dev/null 2>&1 &\n";
    Quickshell.execDetached([
      "bash", "-c",
      script,
      "touchpad-gestures-cleanup",
      root.gestureFile,
      root.hyprlandLua,
      root.shellConfig
    ]);
  }

  Component.onDestruction: root.revertHyprland(true)

  FileView {
    id: shellView
    path: root.shellConfig
    preload: true
    watchChanges: true
    blockAllReads: true
    printErrors: false
    onLoaded: root.syncEnabledState()
    onFileChanged: shellView.reload()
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
    // revertHyprland edits this file behind our back; stay fresh so a later
    // ensureHyprlandInclude() sees the require line is really gone.
    watchChanges: true
    onFileChanged: hyprView.reload()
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