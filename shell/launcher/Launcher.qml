import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import "../lib/fuzzy.js" as Fuzzy

// Search surface. Config.launcherMode places it:
//   "bar":       drops down from the search pill in the bar
//   "spotlight": a floating box in the middle of the screen
LazyLoader {
  active: LauncherState.open

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-launcher"
    color: "transparent"

    readonly property bool spotlight: Config.launcherMode === "spotlight"
    // Whatever was typed can also go to the vibe agent, as the last result.
    readonly property var results: field.text.trim()
      ? [...Fuzzy.rank(Providers.all, field.text, 7), Providers.ask(field.text)]
      : Fuzzy.rank(Providers.all, field.text, 8)
    property int selected: 0
    onResultsChanged: selected = 0

    function run(i) {
      const it = results[i];
      LauncherState.hide();
      if (it) it.run();
    }

    // Click outside closes. Spotlight dims the screen; bar mode does not.
    MouseArea { anchors.fill: parent; onClicked: LauncherState.hide() }
    Rectangle { anchors.fill: parent; color: "#000"; opacity: win.spotlight ? 0.35 : 0 }

    Rectangle {
      id: box
      width: Theme.searchWidth + (win.spotlight ? 160 : 0)
      height: col.implicitHeight + 12
      x: (parent.width - width) / 2
      y: win.spotlight ? parent.height * 0.22 : Theme.searchTop
      radius: Theme.radius + 2
      color: Theme.base
      border.color: win.spotlight ? Theme.overlay : Theme.accent
      border.width: 1
      MouseArea { anchors.fill: parent }   // swallow clicks inside the box

      Column {
        id: col
        x: 6; y: 6; width: parent.width - 12
        spacing: 4

        Rectangle {
          width: parent.width; height: win.spotlight ? 44 : Theme.searchHeight
          radius: Theme.radius; color: Theme.surface
          TextInput {
            id: field
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            text: LauncherState.query
            onTextChanged: LauncherState.query = text   // survives a reload
            focus: true
            color: Theme.text
            selectionColor: Theme.accent
            font { family: Theme.font; pixelSize: win.spotlight ? 18 : Theme.fontSize }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              visible: !parent.text
              text: "Search apps, workspaces, actions"
              color: Theme.subtext
              font: parent.font
            }
            Keys.onPressed: e => {
              const n = win.results.length;
              if (e.key === Qt.Key_Escape) LauncherState.hide();
              else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) win.selected = (win.selected + 1) % Math.max(n, 1);
              else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) win.selected = (win.selected - 1 + n) % Math.max(n, 1);
              else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.run(win.selected);
              else return;
              e.accepted = true;
            }
          }
        }

        Repeater {
          model: win.results
          Rectangle {
            required property var modelData
            required property int index
            width: col.width; height: 36
            radius: Theme.radius - 2
            color: index === win.selected ? Theme.surface : "transparent"

            Text {
              id: tag
              x: 10; width: 44; anchors.verticalCenter: parent.verticalCenter
              text: modelData.tag
              color: index === win.selected ? Theme.accent : Theme.overlay
              font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
            }
            Text {
              id: title
              anchors { left: tag.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
              text: modelData.title; color: Theme.text
              font { family: Theme.font; pixelSize: Theme.fontSize }
            }
            Text {
              anchors { left: title.right; leftMargin: 10; right: parent.right; rightMargin: 10
                        verticalCenter: parent.verticalCenter }
              text: modelData.subtitle; color: Theme.subtext; elide: Text.ElideRight
              font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
            }
            MouseArea {
              anchors.fill: parent; hoverEnabled: true
              onEntered: win.selected = index
              onClicked: win.run(index)
            }
          }
        }
      }
    }
  }
}
