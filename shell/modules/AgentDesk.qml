import QtQuick
import qs
import qs.compositor

// The agent's desktop in the bar: there while an agent has windows open on its
// own workspace (`vibe open`), and while that workspace is the one in front.
// Click (or Super+Shift+A) to go and watch or take over, and again to come back.
Rectangle {
  readonly property bool here: Compositor.agentActive
  visible: here || Compositor.agentWindows > 0
  implicitWidth: label.implicitWidth + 16
  implicitHeight: 20
  radius: 10
  color: here ? Theme.accent : ma.containsMouse ? Qt.alpha(Theme.text, 0.12) : Qt.alpha(Theme.accent, 0.15)
  Text {
    id: label
    anchors.centerIn: parent
    text: parent.here ? "Agent desktop  ·  back" : `Agent  ${Compositor.agentWindows}`
    color: parent.here ? Theme.onAccent : Theme.text
    font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2; weight: Font.Medium }
  }
  MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: Compositor.toggleAgent() }
}
