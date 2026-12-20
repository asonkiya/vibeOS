import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import qs

// The app switcher's panel: a row of app icons, the selected one framed and
// named. Shown while Super is held after Super+Tab (see SwitcherState).
LazyLoader {
  active: SwitcherState.open

  PanelWindow {
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "vibeos-switcher"
    color: "transparent"
    mask: Region { item: card }

    Rectangle {
      id: card
      anchors.centerIn: parent
      visible: SwitcherState.shown
      width: Math.min(row.implicitWidth + 2 * Theme.switcherPad, parent.width - 40)
      height: Theme.switcherIcon + 16 + 2 * Theme.switcherPad + 30
      radius: 24
      color: Qt.alpha(Theme.base, 0.62)
      border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
      clip: true

      Row {
        id: row
        anchors { top: parent.top; topMargin: Theme.switcherPad; horizontalCenter: parent.horizontalCenter }
        spacing: 8
        Repeater {
          model: SwitcherState.apps
          Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool selected: index === SwitcherState.index
            width: Theme.switcherIcon + 16; height: Theme.switcherIcon + 16

            Rectangle {
              anchors.fill: parent
              radius: 16
              color: cell.selected ? Qt.alpha(Theme.text, 0.16) : "transparent"
              border { color: cell.selected ? Qt.alpha(Theme.text, 0.22) : "transparent"; width: 1 }
            }
            IconImage {
              id: icon
              anchors.centerIn: parent
              implicitSize: Theme.switcherIcon
              source: cell.modelData.entry ? Quickshell.iconPath(cell.modelData.entry.icon, true) : ""
              visible: status === Image.Ready
            }
            Rectangle {
              anchors.centerIn: parent
              width: Theme.switcherIcon; height: width; radius: width / 4.5
              visible: !icon.visible
              color: Theme.overlay
              Text {
                anchors.centerIn: parent
                text: (cell.modelData.entry ? cell.modelData.entry.name : cell.modelData.id)[0].toUpperCase()
                color: Theme.text
                font { family: Theme.uiFont; pixelSize: parent.height * 0.45; bold: true }
              }
            }
            MouseArea { anchors.fill: parent; onClicked: SwitcherState.pick(cell.index) }
          }
        }
      }
      Text {
        anchors { bottom: parent.bottom; bottomMargin: Theme.switcherPad; horizontalCenter: parent.horizontalCenter }
        readonly property var app: SwitcherState.apps[SwitcherState.index]
        text: app ? (app.entry ? app.entry.name : app.id) + (app.windows.length > 1 ? `  ·  ${app.windows.length} windows` : "") : ""
        color: Theme.text
        font { family: Theme.uiFont; pixelSize: Theme.fontSize; weight: Font.Medium }
      }
    }
  }
}
