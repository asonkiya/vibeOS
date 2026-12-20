import QtQuick
import qs

// Recent commits to the repo, newest first. The agent's ("vibe: ...") are
// marked and can be undone (a revert, itself a commit); the rest is context.
ListView {
  id: list
  model: AgentState.changes
  spacing: 2
  boundsBehavior: Flickable.StopAtBounds

  delegate: Rectangle {
    id: row
    required property var modelData
    readonly property bool dim: modelData.reverted || modelData.revert
    width: ListView.view.width
    height: 44
    radius: Theme.radius - 2
    color: ma.containsMouse ? Theme.surface : "transparent"
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true }

    Column {
      anchors { left: parent.left; leftMargin: 8; right: undo.visible ? undo.left : parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
      spacing: 2
      Row {
        spacing: 6
        width: parent.width
        Text {
          visible: row.modelData.vibe
          text: "✦"
          color: row.dim ? Theme.overlay : Theme.accent
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
        }
        Text {
          width: parent.width - 20
          text: row.modelData.subject.replace(/^vibe: /, "")
          elide: Text.ElideRight
          color: row.dim ? Theme.subtext : Theme.text
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; strikeout: row.modelData.reverted }
        }
      }
      Text {
        text: `${row.modelData.short} · ${row.modelData.when}${row.modelData.reverted ? " · undone" : ""}`
        color: Theme.overlay
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 4 }
      }
    }
    HudButton {
      id: undo
      anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
      visible: row.modelData.vibe && !row.dim
      label: "Undo"
      onClicked: AgentState.undo(row.modelData.sha)
    }
  }
}
