import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Ui
import qs.Commons

Item {
  id: root

  property bool opened: false

  SettingsStore { id: store }
  GestureActions { id: gestureActions }

  // ------------------------------------------------------------------ lifecycle

  function open(payloadJson) {
    root.opened = true;
  }

  function close() {
    root.opened = false;
  }

  function toggle() {
    root.opened ? root.close() : root.open("");
  }

  function getSettings() {
    return JSON.stringify(store.settings);
  }

  function setSetting(arg) {
    var s = String(arg || "");
    if (s.charAt(0) === "{") {
      try {
        var obj = JSON.parse(s);
        for (var k in obj) store.updateSetting(k, obj[k]);
        return "ok";
      } catch (e) {
        return "invalid";
      }
    }
    var key = "";
    var value = "";
    if (s.indexOf("=") !== -1) {
      key = s.substring(0, s.indexOf("="));
      value = s.substring(s.indexOf("=") + 1);
    } else {
      key = s;
    }
    if (!key) return "invalid";
    if (key === "enabled") store.updateSetting("enabled", value === "true" || value === "1" || value === true);
    else store.updateSetting(key, value);
    return "ok";
  }

  IpcHandler {
    target: "io.github.shashikanth171.touchpad-gestures"

    function open(payloadJson: string): string {
      root.open(payloadJson)
      return "ok"
    }
    function close(): string { root.close(); return "ok" }
    function toggle(): string { root.toggle(); return "ok" }
    function state(): string { return root.opened ? "open" : "closed" }
    function getSettings(): string { return root.getSettings() }
    function setSetting(key: string, value: string): string {
      if (key === "enabled") store.updateSetting("enabled", value === "true" || value === "1")
      else store.updateSetting(key, value)
      return "ok"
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
            checked: store.settings.enabled === true
            onClicked: store.updateSetting("enabled", !(store.settings.enabled === true))
          }

          Text {
            text: "3-Finger Gestures"
            font.pixelSize: Style.font.body
            font.bold: true
            color: Color.foreground
            visible: store.settings.enabled !== false
          }

          Column {
            width: parent.width
            spacing: Style.spacing.rowGap
            visible: store.settings.enabled !== false

            Dropdown {
              id: upCombo
              width: parent.width
              label: "Swipe Up"
              options: gestureActions.actions.map(function(a) { return { value: a.actionId, label: a.label }; })
              value: store.loaded ? store.settings.up : ""
              onChanged: function(v) {
                if (store.loaded) store.updateSetting("up", v);
              }
            }

            Dropdown {
              id: downCombo
              width: parent.width
              label: "Swipe Down"
              options: gestureActions.actions.map(function(a) { return { value: a.actionId, label: a.label }; })
              value: store.loaded ? store.settings.down : ""
              onChanged: function(v) {
                if (store.loaded) store.updateSetting("down", v);
              }
            }

            Dropdown {
              id: leftCombo
              width: parent.width
              label: "Swipe Left"
              options: gestureActions.actions.map(function(a) { return { value: a.actionId, label: a.label }; })
              value: store.loaded ? store.settings.left : ""
              onChanged: function(v) {
                if (store.loaded) store.updateSetting("left", v);
              }
            }

            Dropdown {
              id: rightCombo
              width: parent.width
              label: "Swipe Right"
              options: gestureActions.actions.map(function(a) { return { value: a.actionId, label: a.label }; })
              value: store.loaded ? store.settings.right : ""
              onChanged: function(v) {
                if (store.loaded) store.updateSetting("right", v);
              }
            }
          }

          Text {
            text: "Two-finger gestures are intentionally not handled by this plugin and remain available for normal touchpad behavior."
            color: Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.6)
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
            width: parent.width
            visible: store.settings.enabled !== false
          }

          Row {
            spacing: Style.spacing.controlGap
            anchors.right: parent.right

            Button {
              text: "Reset to Defaults"
              bordered: true
              onClicked: store.resetSettings()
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