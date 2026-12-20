import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import qs
import qs.system

// Status icons apps put in the menu bar (StatusNotifierItem: Discord, Slack,
// Tailscale, ...). Click activates the app; right-click (or click, for
// menu-only items) opens its menu in the shell's macOS menu style.
Row {
  id: tray
  spacing: 4
  visible: SystemTray.items.values.length > 0

  Repeater {
    model: SystemTray.items
    Rectangle {
      id: slot
      required property SystemTrayItem modelData
      anchors.verticalCenter: parent.verticalCenter
      width: 24; height: 22; radius: 5
      color: hit.containsMouse || menu.open ? Qt.alpha(Theme.text, 0.12) : "transparent"

      IconImage {
        anchors.centerIn: parent
        implicitSize: 15
        source: slot.modelData.icon
      }

      QsMenuOpener { id: opener; menu: slot.modelData.menu }
      Menu {
        id: menu
        anchorItem: slot
        items: opener.children.values.map(e => e.isSeparator ? { separator: true }
                 : { label: e.text.replace(/_/g, ""), enabled: e.enabled, action: () => e.triggered() })
      }

      MouseArea {
        id: hit
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: m => {
          const it = slot.modelData;
          if (m.button === Qt.MiddleButton) it.secondaryActivate();
          else if (m.button === Qt.RightButton || it.onlyMenu) { if (it.hasMenu) menu.open = !menu.open; }
          else it.activate();
        }
        onWheel: w => slot.modelData.scroll(w.angleDelta.y, false)
      }
    }
  }
}
