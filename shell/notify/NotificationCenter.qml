import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import qs

// The Notification Center: opens from the clock (or Super+N) on the right,
// under the bar. Today's date and a calendar on top, then notifications
// grouped by app, newest first. Click outside or Escape closes it.
LazyLoader {
  active: Notifications.centerOpen

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "vibeos-center"
    color: "transparent"

    MouseArea { anchors.fill: parent; onClicked: Notifications.centerOpen = false }

    Rectangle {
      id: panel
      anchors { top: parent.top; right: parent.right; bottom: parent.bottom; margins: Theme.panelInset }
      width: Theme.notifyWidth + 24
      radius: 20
      color: Qt.alpha(Theme.base, Theme.panelAlpha)
      border { color: Qt.alpha(Theme.text, 0.12); width: 1 }
      focus: true
      Keys.onEscapePressed: Notifications.centerOpen = false
      MouseArea { anchors.fill: parent }        // clicks inside stay inside
      // Slide in from the right.
      transform: Translate { id: slide; x: Theme.notifyWidth }
      Component.onCompleted: slideIn.start()
      NumberAnimation { id: slideIn; target: slide; property: "x"; to: 0; duration: 240; easing.type: Easing.OutCubic }

      Flickable {
        anchors { fill: parent; margins: 12 }
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: col
          width: parent.width
          spacing: 12

          Column {
            width: parent.width
            spacing: 0
            Text {
              text: Qt.formatDate(new Date(), "dddd")
              color: Theme.urgent
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold; capitalization: Font.AllUppercase }
            }
            Text {
              text: Qt.formatDate(new Date(), "d MMMM")
              color: Theme.text
              font { family: Theme.uiFont; pixelSize: 26; weight: Font.Bold }
            }
          }

          Rectangle {
            width: parent.width; height: calendar.implicitHeight + 24
            radius: 16
            color: Qt.alpha(Theme.surface, 0.6)
            Calendar { id: calendar; x: 12; y: 12; width: parent.width - 24 }
          }

          Item {
            width: parent.width; height: 24
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: Notifications.history.length ? "Notifications" : "No notifications"
              color: Theme.subtext
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold }
            }
            Rectangle {
              visible: Notifications.history.length > 0
              anchors { right: parent.right; verticalCenter: parent.verticalCenter }
              width: clear.implicitWidth + 16; height: 22; radius: 11
              color: ch.hovered ? Qt.alpha(Theme.text, 0.18) : Qt.alpha(Theme.text, 0.10)
              Text { id: clear; anchors.centerIn: parent; text: "Clear all"; color: Theme.text; font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 } }
              HoverHandler { id: ch }
              TapHandler { onTapped: Notifications.clearAll() }
            }
          }

          Repeater {
            model: Notifications.groups
            Column {
              required property var modelData
              width: col.width
              spacing: 6
              Text {
                visible: modelData.items.length > 1
                text: `${modelData.app}  ·  ${modelData.items.length}`
                color: Theme.subtext
                font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2; weight: Font.Medium }
              }
              Repeater {
                model: modelData.items
                NotificationCard {
                  required property var modelData
                  n: modelData
                  width: col.width
                }
              }
            }
          }
        }
      }
    }
  }
}
