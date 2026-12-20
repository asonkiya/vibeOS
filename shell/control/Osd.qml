import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// The volume OSD: a translucent square low in the middle of the screen with
// the level, shown for Theme.osdMs whenever the volume or mute changes. It
// never takes input.
Scope {
  id: root
  property bool shown: false
  property bool mapped: false          // stays up through the fade-out
  Connections {
    target: Audio
    function onChanged() { if (!ControlState.open) { root.shown = root.mapped = true; hide.restart(); } }
  }
  Timer { id: hide; interval: Theme.osdMs; onTriggered: { root.shown = false; unmap.restart(); } }
  Timer { id: unmap; interval: 300; onTriggered: if (!root.shown) root.mapped = false }

  LazyLoader {
    active: root.mapped
    PanelWindow {
      screen: Quickshell.screens[0]
      anchors.bottom: true
      margins.bottom: 110
      exclusiveZone: 0
      implicitWidth: 200; implicitHeight: 200
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "vibeos-osd"
      color: "transparent"
      mask: Region {}

      Rectangle {
        id: box
        anchors.fill: parent
        radius: 28
        color: Qt.alpha(Theme.base, 0.66)
        border { color: Qt.alpha(Theme.text, 0.12); width: 1 }
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }

        Glyph {
          anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 48 }
          glyph: Audio.glyph
          size: 56
        }
        // The level as 16 notches, like macOS.
        Row {
          anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 30 }
          spacing: 2
          Repeater {
            model: 16
            Rectangle {
              required property int index
              width: 7; height: 7; radius: 1.5
              color: !Audio.muted && Audio.volume * 16 > index + 0.25 ? Theme.text : Qt.alpha(Theme.text, 0.2)
            }
          }
        }
      }
    }
  }
}
