import QtQuick
import qs.Ui

BarWidget {
  id: root
  moduleName: "community.touchpad-gestures"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\uDB83\uDEAC"
    fontFamily: "CaskaydiaMono Nerd Font"
    horizontalMargin: 7.5
    tooltipText: "Touchpad Gestures"
    onPressed: function(button) {
      if (!root.bar) return
      root.bar.run("omarchy-shell shell toggle community.touchpad-gestures")
    }
  }
}
