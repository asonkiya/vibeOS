import QtQuick
import qs

// A small text button for the HUD. `on` marks the current tab or the main action.
Rectangle {
  id: b
  property string label
  property bool on: false
  signal clicked()
  implicitWidth: t.implicitWidth + 16
  implicitHeight: 24
  radius: 6
  opacity: enabled ? 1 : 0.4
  color: on ? Qt.alpha(Theme.accent, 0.18) : (ma.containsMouse ? Theme.surface : "transparent")
  Text {
    id: t
    anchors.centerIn: parent
    text: b.label
    color: b.on ? Theme.accent : Theme.subtext
    font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
  }
  MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.enabled; onClicked: b.clicked() }
}
