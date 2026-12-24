import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// Pointing mode (PickState): the whole screen takes the pointer, what is under
// it is outlined and named, a click chooses it for the next request. Escape or
// a right click leaves.
LazyLoader {
  active: PickState.active

  PanelWindow {
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-pick"
    color: "transparent"

    Item {
      anchors.fill: parent
      focus: true
      Keys.onEscapePressed: PickState.cancel()

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.CrossCursor
        onPositionChanged: m => PickState.move(m.x, m.y)
        onClicked: m => m.button === Qt.RightButton ? PickState.cancel() : PickState.choose()
      }

      // The outline.
      Rectangle {
        readonly property var t: PickState.target
        visible: !!t
        x: t ? Math.round(t.x) - 2 : 0; y: t ? Math.round(t.y) - 2 : 0
        width: t ? Math.round(t.w) + 4 : 0; height: t ? Math.round(t.h) + 4 : 0
        radius: 5
        color: Qt.alpha(Theme.accent, 0.14)
        border { color: Theme.accent; width: 2 }
        Behavior on x { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
      }
      // Its name, by the pointer.
      Rectangle {
        visible: !!PickState.target
        x: Math.max(6, Math.min(PickState.px + 14, parent.width - width - 6))
        y: PickState.py + 18 + height > parent.height - 6 ? PickState.py - height - 12 : PickState.py + 18
        width: name.implicitWidth + 16; height: 22; radius: 6
        color: Theme.accent
        Text {
          id: name
          anchors.centerIn: parent
          text: PickState.target ? PickState.target.label : ""
          color: Theme.onAccent
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.Medium }
        }
      }
      // What this mode is.
      Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 40 }
        width: tip.implicitWidth + 24; height: 28; radius: 14
        color: Qt.alpha(Theme.base, 0.92)
        border { color: Theme.overlay; width: 1 }
        Text {
          id: tip
          anchors.centerIn: parent
          text: "Point at what you want changed  ·  click to choose  ·  Esc to cancel"
          color: Theme.text
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
        }
      }
    }
  }
}
