import QtQuick
import qs
import qs.vibe

// The vibe HUD's handle in the bar: what the agent is doing, or a failed
// reload, or just ✦ when idle (hidden when idle if `quiet`). Click opens the HUD.
Rectangle {
  property bool quiet: false
  readonly property bool error: AgentState.reloadError !== "" && !AgentState.running
  visible: !quiet || error || AgentState.running
  implicitWidth: row.implicitWidth + 16
  implicitHeight: 20
  radius: 10
  color: error ? Qt.alpha(Theme.urgent, 0.18)
       : AgentState.running ? Qt.alpha(Theme.accent, 0.15)
       : ma.containsMouse || AgentState.open ? Theme.surface : "transparent"

  Row {
    id: row
    anchors.centerIn: parent
    spacing: 6
    Text {
      text: "✦"
      color: parent.parent.error ? Theme.urgent : AgentState.running || AgentState.open ? Theme.accent : Theme.subtext
      font { family: Theme.font; pixelSize: Theme.fontSize - 1 }
      SequentialAnimation on opacity {
        loops: Animation.Infinite; running: AgentState.running
        onRunningChanged: if (!running) parent.opacity = 1
        NumberAnimation { to: 0.3; duration: 500 }
        NumberAnimation { to: 1; duration: 500 }
      }
    }
    Text {
      visible: text !== ""
      width: Math.min(implicitWidth, 200)
      elide: Text.ElideRight
      text: parent.parent.error ? "shell error" : AgentState.status
      color: parent.parent.error ? Theme.urgent : Theme.text
      font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
    }
  }
  MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: AgentState.toggle() }
}
