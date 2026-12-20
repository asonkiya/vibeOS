import Quickshell
import Quickshell.Hyprland
import QtQuick
import qs

// A dropdown/context menu as a real popup, anchored to an item: macOS menu
// styling, closes on a pick or a click anywhere else.
//   Menu { id: m; anchorItem: someItem; above: true
//          items: [{ label, shortcut?, action: () => ... } | { separator: true }] }
//   m.open = true
PopupWindow {
  id: menu
  property Item anchorItem
  property bool above: false           // open upwards (from the dock)
  property var items: []
  property bool open: false

  visible: open
  anchor.item: anchorItem
  anchor.rect.y: above ? -implicitHeight - 6 : (anchorItem ? anchorItem.height + 4 : 0)
  anchor.rect.x: above && anchorItem ? (anchorItem.width - implicitWidth) / 2 : 0
  // As wide as the longest row (label + shortcut), within reason.
  implicitWidth: Math.min(420, Math.max(180, measure.widest + 50))
  Item {
    id: measure
    visible: false
    property real widest: 0
    Repeater {
      model: menu.items
      Text {
        required property var modelData
        text: (modelData.label || "") + (modelData.shortcut ? "      " + modelData.shortcut : "")
        font { family: Theme.uiFont; pixelSize: Theme.fontSize }
        onImplicitWidthChanged: measure.widest = Math.max(measure.widest, implicitWidth)
        Component.onCompleted: measure.widest = Math.max(measure.widest, implicitWidth)
      }
    }
  }
  implicitHeight: col.implicitHeight + 10
  color: "transparent"

  HyprlandFocusGrab {
    windows: [menu]
    active: menu.open
    onCleared: menu.open = false
  }

  Rectangle {
    anchors.fill: parent
    radius: 9
    color: Qt.alpha(Theme.base, 0.92)
    border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
    Column {
      id: col
      x: 5; y: 5; width: parent.width - 10
      Repeater {
        model: menu.items
        Loader {
          required property var modelData
          width: col.width
          sourceComponent: modelData.separator ? sep : row
          Component { id: sep; MenuSeparator {} }
          Component {
            id: row
            MenuItem {
              label: modelData.label
              shortcut: modelData.shortcut || ""
              enabled: modelData.enabled !== false
              opacity: enabled ? 1 : 0.4
              onTriggered: { menu.open = false; if (modelData.action) modelData.action(); }
            }
          }
        }
      }
    }
  }
}
