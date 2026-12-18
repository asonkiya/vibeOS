import Quickshell
import QtQuick
import qs
import qs.modules

// The same content as PanelBar, as a pill floating over windows.
Variants {
  model: Quickshell.screens

  PanelWindow {
    required property var modelData
    screen: modelData
    anchors.top: true
    margins.top: 14
    exclusiveZone: 0
    implicitWidth: content.implicitWidth + 28
    implicitHeight: Theme.barHeight + 4
    color: "transparent"

    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: Theme.base
      border.color: Theme.overlay
      border.width: 1

      BarContent {
        id: content
        anchors.fill: parent
        anchors.leftMargin: 14; anchors.rightMargin: 14
      }
    }
  }
}
