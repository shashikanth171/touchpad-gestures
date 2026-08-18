import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Ui
import qs.Commons

Item {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string settingsFile: home + "/.config/omarchy/touchpad-gestures/settings.json"

  readonly property var defaults: ({
    enabled: true,
    up: "workspace_prev",
    down: "workspace_next",
    left: "cycle_prev",
    right: "cycle_next"
  })

  property var gestureSettings: ({})
  property bool loaded: false
  property bool opened: false

  GestureActions { id: gestureActions }

  // ------------------------------------------------------------------ lifecycle

  function open(payloadJson) {
    root.loadSettings();
    root.opened = true;
  }

  function close() {
    root.opened = false;
  }

  function shQuote(s) {
    return "'" + String(s).replace(/'/g, "'\\''") + "'";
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

  function saveSettings() {
    var json = JSON.stringify(root.gestureSettings, null, 2);
    var dir = root.settingsFile.replace(/\/[^\/]*$/, "");
    saveProc.command = ["sh", "-c",
      "mkdir -p " + root.shQuote(dir) + " && cat > " + root.shQuote(root.settingsFile) + " << 'OMARCHYEOF'\n" + json + "\nOMARCHYEOF"];
    saveProc.running = true;
  }

  function updateSetting(key, value) {
    var next = root.gestureSettings;
    next[key] = value;
    root.gestureSettings = next;
    root.saveSettings();
  }

  function resetSettings() {
    root.gestureSettings = {
      enabled: root.defaults.enabled,
      up: root.defaults.up,
      down: root.defaults.down,
      left: root.defaults.left,
      right: root.defaults.right
    };
    root.saveSettings();
  }

  function toggle() {
    root.opened ? root.close() : root.open("");
  }

  function getSettings() {
    return JSON.stringify(root.gestureSettings);
  }

  function setSetting(arg) {
    var key = "";
    var value = "";
    var s = String(arg || "");
    if (s.charAt(0) === "{") {
      try {
        var obj = JSON.parse(s);
        for (var k in obj) { key = k; value = obj[k]; break; }
      } catch (e) {
        return "invalid";
      }
    } else if (s.indexOf("=") !== -1) {
      key = s.substring(0, s.indexOf("="));
      value = s.substring(s.indexOf("=") + 1);
    } else {
      key = s;
    }
    if (!key) return "invalid";
    if (key === "enabled") root.updateSetting("enabled", value === "true" || value === "1" || value === true);
    else root.updateSetting(key, value);
    return "ok";
  }

  IpcHandler {
    target: "community.touchpad-gestures"

    function open(payloadJson: string): string {
      root.open(payloadJson)
      return "ok"
    }
    function close(): string { root.close(); return "ok" }
    function toggle(): string { root.toggle(); return "ok" }
    function state(): string { return root.opened ? "open" : "closed" }
    function getSettings(): string { return root.getSettings() }
    function setSetting(key: string, value: string): string {
      if (key === "enabled") root.updateSetting("enabled", value === "true" || value === "1")
      else root.updateSetting(key, value)
      return "ok"
    }
  }

  Process {
    id: loadSettingsProc
    command: ["cat", root.settingsFile]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var obj = JSON.parse(String(text || ""));
          root.gestureSettings = root.mergeSettings(obj);
        } catch (e) {
          root.gestureSettings = root.defaults;
        }
        root.loaded = true;
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.gestureSettings = root.defaults;
        root.loaded = true;
      }
    }
  }

  Process {
    id: saveProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("TouchpadGestures: failed to save settings");
      }
    }
  }

  // ------------------------------------------------------------------ window

  PanelWindow {
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-touchpad-gestures"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, 0.5)

      MouseArea {
        anchors.fill: parent
        onClicked: root.close()
      }
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true

      Keys.onEscapePressed: root.close()

      BorderSurface {
        id: card
        anchors.centerIn: parent
        width: Math.min(Style.space(420), parent.width - Style.space(32))
        implicitHeight: content.implicitHeight + card.contentTopInset + card.contentBottomInset
        padding: Style.spacing.panelPadding
        color: Util.alpha(Color.background, 0.97)
        radius: Style.cornerRadius
        borderSpec: Border.surfaceSpec("popups", "border", Color.popups.border, Math.max(1, Style.space(2)))

        MouseArea {
          anchors.fill: parent
          onClicked: {}
        }

        Column {
          id: content
          x: card.contentLeftInset
          y: card.contentTopInset
          width: parent.width - card.contentLeftInset - card.contentRightInset
          spacing: Style.spacing.panelGap

          Text {
            text: "Touchpad Gestures"
            font.pixelSize: Style.font.subtitle
            font.bold: true
            color: Color.foreground
          }

          Toggle {
            width: parent.width
            label: "Enable 3-Finger Gestures"
            checked: root.gestureSettings.enabled === true
            onClicked: root.updateSetting("enabled", !(root.gestureSettings.enabled === true))
          }

          Text {
            text: "3-Finger Gestures"
            font.pixelSize: Style.font.body
            font.bold: true
            color: Color.foreground
            visible: root.gestureSettings.enabled !== false
          }

          Column {
            width: parent.width
            spacing: Style.spacing.rowGap
            visible: root.gestureSettings.enabled !== false

            Dropdown {
              id: upCombo
              width: parent.width
              label: "Swipe Up"
              options: gestureActions.actions.map(function(a) { return { value: a.actionId, label: a.label }; })
              value: root.loaded ? root.gestureSettings.up : ""
              onChanged: function(v) {
                if (root.loaded) root.updateSetting("up", v);
              }
            }

            Dropdown {
              id: downCombo
              width: parent.width
              label: "Swipe Down"
              options: gestureActions.actions.map(function(a) { return { value: a.actionId, label: a.label }; })
              value: root.loaded ? root.gestureSettings.down : ""
              onChanged: function(v) {
                if (root.loaded) root.updateSetting("down", v);
              }
            }

            Dropdown {
              id: leftCombo
              width: parent.width
              label: "Swipe Left"
              options: gestureActions.actions.map(function(a) { return { value: a.actionId, label: a.label }; })
              value: root.loaded ? root.gestureSettings.left : ""
              onChanged: function(v) {
                if (root.loaded) root.updateSetting("left", v);
              }
            }

            Dropdown {
              id: rightCombo
              width: parent.width
              label: "Swipe Right"
              options: gestureActions.actions.map(function(a) { return { value: a.actionId, label: a.label }; })
              value: root.loaded ? root.gestureSettings.right : ""
              onChanged: function(v) {
                if (root.loaded) root.updateSetting("right", v);
              }
            }
          }

          Text {
            text: "Two-finger gestures are intentionally not handled by this plugin and remain available for normal touchpad behavior."
            color: Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.6)
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
            width: parent.width
            visible: root.gestureSettings.enabled !== false
          }

          Row {
            spacing: Style.spacing.controlGap
            anchors.right: parent.right

            Button {
              text: "Reset to Defaults"
              bordered: true
              onClicked: root.resetSettings()
            }

            Button {
              text: "Close"
              bordered: true
              onClicked: root.close()
            }
          }
        }
      }
    }
  }
}
