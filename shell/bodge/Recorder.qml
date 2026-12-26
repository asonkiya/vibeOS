import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// Shown while a macro is being recorded (Super+Shift+M starts and stops it):
// how much has been written down, never what was typed.
LazyLoader {
  active: BodgeState.recording

  PanelWindow {
    screen: Quickshell.screens[0]
    anchors { top: true }
    margins { top: Theme.barHeight + 8 }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vibeos-recorder"
    implicitWidth: 268; implicitHeight: box.height
    color: "transparent"

    readonly property int keys: BodgeState.recorded.filter(l => l[0] === "k").length
    readonly property int clicks: BodgeState.recorded.filter(l => l[0] === "c" || l[0] === "d").length
    readonly property int windows: Math.max(0, BodgeState.recorded.filter(l => l[0] === "f").length - 1)

    Rectangle {
      id: box
      width: parent.width; height: col.implicitHeight + 22
      radius: 12
      color: Qt.alpha(Theme.base, 0.96)
      border { width: 1; color: Theme.urgent }
      Column {
        id: col
        x: 12; y: 11; width: parent.width - 24; spacing: 6
        Row {
          spacing: 8
          Rectangle { width: 9; height: 9; radius: 5; color: Theme.urgent; anchors.verticalCenter: parent.verticalCenter
                      SequentialAnimation on opacity { loops: Animation.Infinite; NumberAnimation { to: 0.3; duration: 700 } NumberAnimation { to: 1; duration: 700 } } }
          Text { text: "Recording a macro"; color: Theme.text; font { family: Theme.uiFont; pixelSize: Theme.fontSize + 1; weight: Font.DemiBold } }
        }
        Text {
          width: parent.width; wrapMode: Text.Wrap
          color: BodgeState.frontPrivate ? Theme.accent : Theme.subtext
          font { family: Theme.uiFont; pixelSize: Theme.fontSize }
          text: BodgeState.frontPrivate ? "Paused: nothing is written down in a private window."
                : keys + (keys === 1 ? " key" : " keys") + (clicks ? ", " + clicks + (clicks === 1 ? " click" : " clicks") : "")
                  + (windows ? ", " + windows + (windows === 1 ? " change of window" : " changes of window") : "")
                  + ". Keys, clicks and which app is in front."
        }
        Row {
          spacing: 6
          Repeater {
            model: [["Stop and keep", true], ["Throw away", false]]
            Rectangle {
              required property var modelData
              width: t.implicitWidth + 20; height: 24; radius: 7
              color: modelData[1] ? Theme.accent : Qt.alpha(Theme.text, 0.1)
              Text { id: t; anchors.centerIn: parent; text: modelData[0]; color: modelData[1] ? Theme.onAccent : Theme.text
                     font { family: Theme.uiFont; pixelSize: Theme.fontSize; weight: Font.DemiBold } }
              TapHandler { onTapped: BodgeState.stopRecording(modelData[1], true) }
            }
          }
        }
      }
    }
  }
}
