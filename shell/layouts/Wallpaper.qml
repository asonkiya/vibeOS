import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// The desktop background on every screen: the theme's own sky and timber
// (wallpaper-day.svg / wallpaper-night.svg, drawn by design/apply from the
// palette, cross-fading with Theme.day), or Config.wallpaper when one is set.
Variants {
  model: Quickshell.screens

  PanelWindow {
    id: win
    required property var modelData
    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "vibeos-wallpaper"
    color: Theme.base

    Repeater {
      model: ["night", "day"]
      Image {
        required property string modelData
        anchors.fill: parent
        source: Qt.resolvedUrl("wallpaper-" + modelData + ".svg")
        sourceSize: Qt.size(win.width, win.height)
        fillMode: Image.PreserveAspectCrop
        opacity: modelData === "night" || Theme.day ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 1200; easing.type: Easing.InOutQuad } }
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
