import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// Notification banners in the top-right corner, newest on top. Each leaves
// after Theme.notifyBannerMs (critical ones stay); hovering holds them all.
PanelWindow {
  id: win
  screen: Quickshell.screens[0]
  anchors { top: true; right: true }
  margins { top: Theme.panelInset - 6; right: Theme.panelInset - 6 }
  exclusiveZone: 0
  implicitWidth: Theme.notifyWidth + 12
  implicitHeight: Math.max(1, stack.implicitHeight + 12)
  visible: Notifications.banners.length > 0
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "vibeos-notifications"
  color: "transparent"

  HoverHandler { id: hold }

  Column {
    id: stack
    x: 6; y: 6
    width: Theme.notifyWidth
    spacing: 8
    Repeater {
      model: Notifications.banners
      NotificationCard {
        id: card
        required property var modelData
        n: modelData.n
        width: stack.width
        // Slide in from the right.
        x: shown ? 0 : Theme.notifyWidth + 20
        property bool shown: false
        Component.onCompleted: shown = true
        Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Timer {
          interval: Theme.notifyBannerMs
          running: !hold.hovered && card.n.urgency !== 2   // 2 = Critical
          onTriggered: Notifications.unbanner(card.n)
        }
      }
    }
  }
}
