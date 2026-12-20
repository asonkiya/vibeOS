import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// The confirmation for restart, shut down and log out, macOS-style: it goes
// ahead by itself after Theme.confirmSeconds unless cancelled.
LazyLoader {
  active: SystemState.confirming !== ""

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-confirm"
    color: Qt.rgba(0, 0, 0, 0.35)
    readonly property var action: SystemState.actions[SystemState.confirming]
    property int left: Theme.confirmSeconds
    Timer { interval: 1000; repeat: true; running: true
            onTriggered: if (--win.left <= 0) SystemState.run(SystemState.confirming) }

    Rectangle {
      anchors.centerIn: parent
      width: 300; height: col.implicitHeight + 36
      radius: 14
      color: Qt.alpha(Theme.base, 0.94)
      border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
      focus: true
      Keys.onEscapePressed: SystemState.confirming = ""
      Keys.onReturnPressed: SystemState.run(SystemState.confirming)
      Column {
        id: col
        x: 18; y: 18; width: parent.width - 36
        spacing: 10
        Text {
          width: parent.width
          text: win.action ? win.action.ask : ""
          wrapMode: Text.Wrap
          horizontalAlignment: Text.AlignHCenter
          color: Theme.text
          font { family: Theme.uiFont; pixelSize: Theme.fontSize + 1; weight: Font.DemiBold }
        }
        Text {
          width: parent.width
          text: `If you do nothing, it will happen automatically in ${win.left} seconds.`
          wrapMode: Text.Wrap
          horizontalAlignment: Text.AlignHCenter
          color: Theme.subtext
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
        }
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 8
          Repeater {
            model: [["Cancel", false], [win.action ? win.action.title : "", true]]
            Rectangle {
              required property var modelData
              width: 120; height: 26; radius: 7
              color: modelData[1] ? (bh.hovered ? Qt.lighter(Theme.accent, 1.1) : Theme.accent)
                                  : (bh.hovered ? Qt.alpha(Theme.text, 0.2) : Qt.alpha(Theme.text, 0.12))
              Text {
                anchors.centerIn: parent
                text: modelData[0]
                color: modelData[1] ? Theme.base : Theme.text
                font { family: Theme.uiFont; pixelSize: Theme.fontSize; weight: Font.Medium }
              }
              HoverHandler { id: bh }
              TapHandler { onTapped: modelData[1] ? SystemState.run(SystemState.confirming) : SystemState.confirming = "" }
            }
          }
        }
      }
    }
  }
}
