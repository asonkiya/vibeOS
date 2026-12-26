import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// The vibe HUD: ask for a change to the desktop, watch the agent make it,
// undo any change. A card on the right edge under the bar. Super+A.
LazyLoader {
  active: AgentState.open

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; right: true; bottom: true }
    implicitWidth: Theme.hudWidth + 2 * Theme.panelInset
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0                      // float over windows, below the bar
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-hud"
    color: "transparent"

    Rectangle {
      id: card
      anchors { fill: parent; margins: Theme.panelInset }
      radius: Theme.radius + 4
      color: Qt.alpha(Theme.base, Theme.panelAlpha)
      border { color: AgentState.running ? Theme.accent : Theme.overlay; width: 1 }
      Behavior on border.color { ColorAnimation { duration: 200 } }

      // Header: title, what the agent is doing, tabs, new thread, close.
      Item {
        id: header
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 14 }
        height: 28
        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 10
          Text {
            text: "✦ vibe"
            color: Theme.accent
            font { family: Theme.uiFont; pixelSize: Theme.fontSize + 2; bold: true }
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: AgentState.running && AgentState.alive ? AgentState.status : (AgentState.reloadError ? "shell error" : "ready")
            color: AgentState.reloadError && !AgentState.running ? Theme.urgent : Theme.subtext
            font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
          }
        }
        Row {
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          spacing: 4
          HudButton { label: "⌖ Point"; enabled: !AgentState.running; onClicked: PickState.start() }
          HudButton { label: "Thread"; on: AgentState.tab === "thread"; onClicked: AgentState.tab = "thread" }
          HudButton { label: "Changes"; on: AgentState.tab === "changes"; onClicked: { AgentState.tab = "changes"; AgentState.refresh(); } }
          HudButton { label: "New"; enabled: !AgentState.running; onClicked: AgentState.newThread() }
          HudButton { label: "✕"; onClicked: AgentState.open = false }
        }
      }

      // A failed reload: the edit on screen isn't the edit on disk.
      Rectangle {
        id: banner
        visible: AgentState.reloadError !== ""
        anchors { top: header.bottom; left: parent.left; right: parent.right; margins: 12; topMargin: 10 }
        height: visible ? bannerCol.implicitHeight + 16 : 0
        radius: Theme.radius
        color: Qt.alpha(Theme.urgent, 0.12)
        border { color: Qt.alpha(Theme.urgent, 0.5); width: 1 }
        Column {
          id: bannerCol
          x: 10; y: 8; width: parent.width - 20; spacing: 6
          Text {
            width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
            text: "The last edit didn't load; you're seeing the version before it.\n" + AgentState.reloadCause
            color: Theme.text
            font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
          }
          Row {
            spacing: 6
            HudButton { label: "Fix it"; on: true; enabled: !AgentState.running; onClicked: AgentState.fix() }
            HudButton { visible: AgentState.undoable !== ""; label: `Undo ${AgentState.undoable}`; onClicked: AgentState.undoLast() }
          }
        }
      }

      Item {
        id: body
        anchors { top: banner.visible ? banner.bottom : header.bottom; bottom: input.top
                  left: parent.left; right: parent.right; margins: 12; topMargin: 10 }
        clip: true

        Thread { anchors.fill: parent; visible: AgentState.tab === "thread" }
        Changes { anchors.fill: parent; visible: AgentState.tab === "changes" }
      }

      // The prompt. Enter sends; the draft survives reloads. Above the text,
      // what was pointed at (PickState), which the request is then about.
      Rectangle {
        id: input
        anchors { bottom: hint.top; left: parent.left; right: parent.right; margins: 12; bottomMargin: 6 }
        height: Math.min(field.contentHeight, 140) + 22 + (chip.visible ? chip.height + 8 : 0)
        radius: Theme.radius
        color: Theme.surface
        border { color: field.activeFocus ? Qt.alpha(Theme.accent, 0.6) : "transparent"; width: 1 }
        Rectangle {
          id: chip
          visible: !!PickState.picked
          x: 8; y: 8
          width: Math.min(chipRow.implicitWidth + 14, parent.width - 16); height: 22; radius: 6
          color: Qt.alpha(Theme.accent, 0.18)
          Row {
            id: chipRow
            x: 7; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Text {
              width: Math.min(implicitWidth, input.width - 60); elide: Text.ElideRight
              text: PickState.picked ? "⌖  " + PickState.picked.label : ""
              color: Theme.text
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2; weight: Font.Medium }
            }
            Text {
              text: "✕"; color: Theme.subtext
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 3 }
              MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: PickState.drop() }
            }
          }
        }
        TextInput {
          id: field
          anchors { fill: parent; margins: 11; topMargin: 11 + (chip.visible ? chip.height + 8 : 0) }
          text: AgentState.draft
          onTextChanged: AgentState.draft = text
          focus: true
          wrapMode: TextInput.Wrap
          readOnly: AgentState.running
          color: Theme.text
          selectionColor: Theme.accent
          font { family: Theme.uiFont; pixelSize: Theme.fontSize }
          Text {
            visible: !parent.text
            text: AgentState.running ? "Working…" : PickState.picked ? "What should change about it?" : "Change anything about this desktop"
            color: Theme.subtext
            font: parent.font
          }
          Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) AgentState.open = false;
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) AgentState.ask(text);
            else if (e.key === Qt.Key_Tab) AgentState.tab = AgentState.tab === "thread" ? "changes" : "thread";
            else if (e.key === Qt.Key_P && (e.modifiers & Qt.ControlModifier) && !AgentState.running) PickState.start();
            else if (e.key === Qt.Key_Backspace && !text && PickState.picked) PickState.drop();
            else return;
            e.accepted = true;
          }
        }
      }
      Text {
        id: hint
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: 14; bottomMargin: 10 }
        text: "Enter send · Ctrl P point at something · Tab changes · Esc close"
        color: Theme.overlay
        elide: Text.ElideRight
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
      }
    }
  }
}
