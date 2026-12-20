import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import "../lib/fuzzy.js" as Fuzzy

// The clipboard history panel (Super+Shift+V), Spotlight-styled: type to
// filter, arrows to move, Return pastes the clip, Escape closes.
LazyLoader {
  active: ClipboardState.open

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-clipboard"
    color: "transparent"

    readonly property var results: {
      const q = field.text.trim().toLowerCase();
      return ClipboardState.items.filter(t => !q || t.toLowerCase().includes(q)).slice(0, 12);
    }
    property int selected: 0
    onResultsChanged: selected = 0

    MouseArea { anchors.fill: parent; onClicked: ClipboardState.open = false }

    Rectangle {
      x: (parent.width - width) / 2; y: parent.height * 0.18
      width: Theme.searchWidth + 160
      height: col.implicitHeight + 12
      radius: 16
      color: Qt.alpha(Theme.base, 0.88)
      border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
      MouseArea { anchors.fill: parent }

      Column {
        id: col
        x: 6; y: 6; width: parent.width - 12
        spacing: 4
        Rectangle {
          width: parent.width; height: 40; radius: Theme.radius
          color: Theme.surface
          Text {
            x: 14; anchors.verticalCenter: parent.verticalCenter
            text: ""      // clipboard
            color: Theme.subtext
            font { family: "Font Awesome 7 Free"; styleName: "Solid"; pixelSize: 15 }
          }
          TextInput {
            id: field
            anchors { fill: parent; leftMargin: 40; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            focus: true
            color: Theme.text
            font { family: Theme.textFont; pixelSize: 16 }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              visible: !parent.text
              text: ClipboardState.items.length ? "Search clipboard history" : "Nothing copied yet"
              color: Theme.subtext
              font: parent.font
            }
            Keys.onPressed: e => {
              const n = win.results.length;
              if (e.key === Qt.Key_Escape) ClipboardState.open = false;
              else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) win.selected = (win.selected + 1) % Math.max(n, 1);
              else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) win.selected = (win.selected - 1 + n) % Math.max(n, 1);
              else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && n) ClipboardState.pick(win.results[win.selected]);
              else return;
              e.accepted = true;
            }
          }
        }
        Repeater {
          model: win.results
          Rectangle {
            required property string modelData
            required property int index
            width: col.width; height: 34
            radius: Theme.radius - 2
            color: index === win.selected ? Qt.alpha(Theme.accent, 0.35) : "transparent"
            Text {
              anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
              verticalAlignment: Text.AlignVCenter
              text: modelData.replace(/\s+/g, " ").trim()
              elide: Text.ElideRight
              color: Theme.text
              font { family: Theme.textFont; pixelSize: Theme.fontSize }
            }
            MouseArea {
              anchors.fill: parent; hoverEnabled: true
              onEntered: win.selected = index
              onClicked: ClipboardState.pick(modelData)
            }
          }
        }
      }
    }
  }
}
