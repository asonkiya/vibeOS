import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// The desktop background on every screen: Config.wallpaper, or a gradient in
// the theme's colours when that's empty or won't load.
Variants {
  model: Quickshell.screens

  PanelWindow {
    required property var modelData
    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "vibeos-wallpaper"
    color: Theme.base

    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0; color: Theme.base }
        GradientStop { position: 1; color: Qt.darker(Theme.surface, 1.2) }
      }
    }
    Image {
      anchors.fill: parent
      source: Config.wallpaper ? "file://" + Config.wallpaper : ""
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      opacity: status === Image.Ready ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: 300 } }
    }
  }
}
