import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import qs.modules
import qs.vibe

// Full-width bar on the top edge of every screen.
Variants {
  model: Quickshell.screens

  PanelWindow {
    required property var modelData
    screen: modelData
    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    WlrLayershell.namespace: "vibeos-bar"
    color: Theme.barColor
    Component.onCompleted: PickState.register("vibeos-bar", this)

    Loader {
      anchors { fill: parent; leftMargin: 8; rightMargin: 12 }
      sourceComponent: Config.look === "mac" ? macBar : vibeBar
    }
    Component { id: macBar; MacBarContent {} }
    Component { id: vibeBar; BarContent {} }
  }
}
