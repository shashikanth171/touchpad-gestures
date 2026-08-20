import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string settingsDir: home + "/.config/omarchy/touchpad-gestures"
  readonly property string settingsFile: settingsDir + "/settings.json"

  readonly property var defaults: ({
    enabled: true,
    up: "workspace_prev",
    down: "workspace_next",
    left: "cycle_prev",
    right: "cycle_next"
  })

  property var settings: ({})
  property bool loaded: false
  property bool loadFailed: false
  property bool pendingSave: false
  property bool dirsReady: false

  signal settingsUpdated(var newSettings)

  FileView {
    id: settingsView
    path: root.settingsFile
    preload: true
    watchChanges: true
    blockAllReads: true
    printErrors: false
    onLoaded: root.handleText(settingsView.text())
    onLoadFailed: root.handleLoadFailure()
    onFileChanged: {
      if (root.loaded) settingsView.reload()
    }
  }

  Timer {
    id: saveTimer
    interval: 300
    repeat: false
    onTriggered: root.writeSettings()
  }

  Process {
    id: mkdirProc
    command: ["mkdir", "-p", root.settingsDir]
    onExited: {
      root.dirsReady = true;
      if (root.pendingSave) {
        root.pendingSave = false;
        root.writeSettings();
      }
    }
  }

  Component.onCompleted: mkdirProc.running = true

  function mergeSettings(obj) {
    var s = {};
    s.enabled = (obj.enabled !== undefined) ? obj.enabled : root.defaults.enabled;
    s.up = (obj.up !== undefined) ? obj.up : root.defaults.up;
    s.down = (obj.down !== undefined) ? obj.down : root.defaults.down;
    s.left = (obj.left !== undefined) ? obj.left : root.defaults.left;
    s.right = (obj.right !== undefined) ? obj.right : root.defaults.right;
    return s;
  }

  function handleText(text) {
    var obj;
    var merged;
    try {
      obj = JSON.parse(String(text || ""));
      merged = root.mergeSettings(obj);
      root.loadFailed = false;
    } catch (e) {
      merged = root.mergeSettings({});
      root.loadFailed = true;
    }
    var changed = !root.loaded || !root.settingsEqual(root.settings, merged);
    root.settings = merged;
    root.loaded = true;
    if (changed) root.settingsUpdated(root.settings);
  }

  function handleLoadFailure() {
    root.settings = root.mergeSettings({});
    root.loadFailed = true;
    root.loaded = true;
    root.settingsUpdated(root.settings);
    root.save();
  }

  function settingsEqual(a, b) {
    return a.enabled === b.enabled && a.up === b.up && a.down === b.down && a.left === b.left && a.right === b.right;
  }

  function updateSetting(key, value) {
    var next = {};
    for (var k in root.settings) next[k] = root.settings[k];
    next[key] = value;
    root.settings = next;
    root.save();
  }

  function resetSettings() {
    root.settings = root.mergeSettings({});
    root.save();
  }

  function save() {
    saveTimer.restart();
  }

  function writeSettings() {
    if (!root.dirsReady) {
      root.pendingSave = true;
      if (!mkdirProc.running) mkdirProc.running = true;
      return;
    }
    settingsView.setText(JSON.stringify(root.settings, null, 2));
  }
}