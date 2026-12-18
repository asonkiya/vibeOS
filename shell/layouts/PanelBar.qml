import Quickshell
import QtQuick
import qs
import qs.modules

// Full-width bar on the top edge of every screen.
Variants {
  model: Quickshell.screens

  PanelWindow {
    required property var modelData
    screen: modelData
    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    color: Theme.base

    BarContent { anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 12 }
  }
}
