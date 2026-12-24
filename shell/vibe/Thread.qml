import QtQuick
import qs

// The current thread: what was asked, what the agent touched and said, and
// what each run committed. Newest at the bottom, kept scrolled there.
ListView {
  id: list
  model: AgentState.feed
  spacing: 6
  boundsBehavior: Flickable.StopAtBounds
  onCountChanged: Qt.callLater(positionViewAtEnd)
  Component.onCompleted: positionViewAtEnd()

  // Empty thread: say what this is for, and offer a few requests to try.
  Column {
    visible: list.count === 0
    anchors.centerIn: parent
    width: parent.width - 40
    spacing: 8
    Text {
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      text: "Ask for any change to this desktop. It shows up as soon as the file is saved, and every change can be undone."
      color: Theme.subtext
      lineHeight: 1.25
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
    }
    Item { width: 1; height: 4 }
    Repeater {
      model: ["Put a CPU and memory meter in the menu bar", "Make the dock icons smaller and turn off magnification",
              "Add a weather widget to the Notification Center", "Give windows rounder corners and a softer shadow"]
      Rectangle {
        required property string modelData
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width, ask.implicitWidth + 24); height: 28; radius: 14
        color: sh.hovered ? Qt.alpha(Theme.accent, 0.22) : Qt.alpha(Theme.text, 0.07)
        border { color: Qt.alpha(Theme.text, 0.1); width: 1 }
        Text {
          id: ask
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.parent.width - 24)
          elide: Text.ElideRight
          text: modelData
          color: Theme.text
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
        }
        HoverHandler { id: sh }
        TapHandler { onTapped: AgentState.draft = modelData }
      }
    }
  }

  delegate: Loader {
    required property var modelData
    width: ListView.view.width
    sourceComponent: ({ ask: askRow, tool: toolRow, say: sayRow, done: doneRow, error: errorRow, undo: undoRow })[modelData.t] || null
    property var e: modelData
  }

  footer: Item {
    width: list.width
    height: AgentState.running ? 28 : 0
    visible: AgentState.running
    Row {
      anchors.verticalCenter: parent.verticalCenter
      spacing: 5
      Repeater {
        model: 3
        Rectangle {
          required property int index
          width: 6; height: 6; radius: 3
          color: Theme.accent
          SequentialAnimation on opacity {
            loops: Animation.Infinite; running: AgentState.running
            PauseAnimation { duration: index * 150 }
            NumberAnimation { from: 0.2; to: 1; duration: 300 }
            NumberAnimation { from: 1; to: 0.2; duration: 300 }
            PauseAnimation { duration: (2 - index) * 150 }
          }
        }
      }
    }
  }

  component Small: Text {
    wrapMode: Text.Wrap
    color: Theme.subtext
    font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
  }

  Component {
    id: askRow
    Item {
      implicitHeight: bubble.height + 8
      Rectangle {
        id: bubble
        anchors { right: parent.right; top: parent.top; topMargin: 8 }
        width: Math.min(askText.implicitWidth + 24, parent.width * 0.85)
        height: askText.implicitHeight + 16
        radius: Theme.radius
        color: Qt.alpha(Theme.accent, 0.14)
        Text {
          id: askText
          x: 12; y: 8; width: parent.width - 24
          text: (e.pick ? "⌖ " + e.pick + "\n" : "") + e.text; wrapMode: Text.Wrap
          color: Theme.text
          font { family: Theme.uiFont; pixelSize: Theme.fontSize }
        }
      }
    }
  }
  Component {
    id: toolRow
    Row {
      spacing: 8
      Text {
        width: 52
        text: e.verb
        color: e.verb === "edit" ? Theme.accent : Theme.overlay
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 3; bold: e.verb === "edit" }
      }
      Small { width: parent.width - 60; text: e.what; elide: Text.ElideMiddle; wrapMode: Text.NoWrap }
    }
  }
  Component {
    id: sayRow
    Text {
      text: e.text; wrapMode: Text.Wrap
      color: Theme.text
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
    }
  }
  Component {
    id: doneRow
    Column {
      spacing: 6
      Text {
        width: parent.width
        visible: e.text !== ""
        text: e.text; wrapMode: Text.Wrap
        color: Theme.text
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
      }
      Row {
        spacing: 8
        Small {
          anchors.verticalCenter: parent.verticalCenter
          text: e.commit ? `✓ ${e.commit} · ${e.files.map(f => f.split("/").pop()).join(", ")}`
                         : (e.ok ? "✓ nothing to commit" : "✗ the run failed")
          color: e.ok ? Theme.subtext : Theme.urgent
          wrapMode: Text.NoWrap
        }
        HudButton {
          visible: !!e.commit
          enabled: !(AgentState.changes.find(c => c.short === e.commit) || {}).reverted
          label: enabled ? "Undo" : "Undone"
          onClicked: AgentState.undo(e.commit)
        }
      }
    }
  }
  Component {
    id: errorRow
    Text {
      text: "✗ " + e.text; wrapMode: Text.Wrap
      color: Theme.urgent
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
    }
  }
  Component {
    id: undoRow
    Small { text: `↶ undid ${e.sha}  ${e.subject}`; color: Theme.subtext }
  }
}
