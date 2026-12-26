import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// A sheet of the keyboard shortcuts (Super /). Mirrors compositor/hyprland.lua:
// change both together.
LazyLoader {
  active: SystemState.shortcutsOpen

  PanelWindow {
    id: sheet
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-shortcuts"
    color: Qt.rgba(0, 0, 0, 0.3)
    MouseArea { anchors.fill: parent; onClicked: SystemState.shortcutsOpen = false }

    readonly property var groups: [
      ["Everyday", [["Super Space", "Spotlight search"], ["Super Tab", "Switch apps"], ["Super Shift Tab", "Switch apps, backwards"], ["Super Esc", "Cancel the app switcher"], ["Super ↑", "Mission Control"], ["Super Shift V", "Clipboard history"], ["Super ,", "System Settings"], ["Super Return", "New terminal"],
                    ["Super A", "Ask vibe to change the desktop"], ["Super ] / [", "Next / previous, whatever that is here: chapter, unread chat, tab"], ["Super S", "Search in the app in front"], ["Super Y", "Copy a link to this page"], ["Super D", "Save this page for later"], ["Super E", "Act on what is selected: open, search, copy, ask vibe"], ["Super Alt A", "Point at something, then ask vibe to change it"], ["Super B", "Bodges: steps wired together, and macros"], ["Super Shift M", "Record a macro (again to stop)"], ["Super Shift A", "The agent's desktop: watch or take over, and back"], ["Super Shift D", "Day / night (Super Ctrl D: automatic)"], ["Super /", "This sheet"]]],
      ["Windows", [["Super Q", "Quit the app"], ["Super Shift W", "Close window"], ["Super `", "Next window of the app"], ["Super Alt H", "Hide the app"], ["Super M", "Minimize (the dock brings it back)"], ["Super F", "Full screen"], ["Super Shift Q", "Log out (asks first)"], ["Super V", "Float / tile"],
                   ["Super Ctrl ← → ↑ ↓", "Snap to a half"], ["Super Ctrl U I J K", "Snap to a quarter"],
                   ["Super Ctrl F / C / R", "Fill, centre, restore"],
                   ["Super Shift S", "Screenshot an area"], ["Print", "Screenshot an area"], ["Super Print", "Screenshot the screen"],
                   ["Super H J K L", "Focus left, down, up, right"], ["Super drag", "Move a window"],
                   ["Super right-drag", "Resize a window"]]],
      ["Desktops", [["Super 1 – 9", "Go to desktop"], ["Super Alt ← →", "Previous / next desktop"], ["Super Shift 1 – 9", "Move window there"],
                      ["Super W", "The wheel (hold Super, tap a key)"]]],
      ["Vim, in any text field", [["Esc  or  jk", "Normal mode (i, a, o: back to typing)"], ["ciw  dt)  dd  .  u", "Everything Neovim does"],
                  ["Space y / Space p", "Yank to, paste from the clipboard"], ["ZZ", "Leave the field"]]],
      ["Vim, in Files and native apps (Esc)", [["h j k l  gg G  5j", "Move"], ["dd  yy  p", "Cut, copy, paste (files or text)"], ["cw", "Rename a file; change a word"],
                  ["v  then y / d", "Select, then copy or cut"], ["H L  -  /", "Back, forward, up a folder, find"], ["i  a  A", "Back to typing"]]],
      ["Vim, on a page (Esc)", [["j k d u gg G", "Scroll"], ["f / F", "Letters on links (F: new tab)"], ["gi", "First text field"], ["H L  yy", "Back, forward; copy address"]]],
      ["Panels", [["Super C", "Control Center"], ["Super N", "Notification Center"], ["Super Ctrl Q", "Lock screen"],
                  ["Super Shift R", "Reload the compositor config"], ["Super Ctrl Shift R", "Restart the shell (if it's stuck)"]]],
    ]

    Rectangle {
      anchors.centerIn: parent
      width: 640; height: grid.implicitHeight + 64
      radius: 16
      color: Qt.alpha(Theme.base, 0.92)
      border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
      focus: true
      Keys.onPressed: SystemState.shortcutsOpen = false
      MouseArea { anchors.fill: parent; onClicked: SystemState.shortcutsOpen = false }
      Text {
        x: 24; y: 18
        text: "Keyboard Shortcuts"
        color: Theme.text
        font { family: Theme.uiFont; pixelSize: Theme.fontSize + 3; weight: Font.Bold }
      }
      // Two columns that each flow top to bottom: even groups left, odd right.
      Row {
        id: grid
        x: 24; y: 48
        spacing: 28
        Repeater {
          model: [sheet.groups.filter((_, i) => i % 2 === 0), sheet.groups.filter((_, i) => i % 2 === 1)]
          Column {
            required property var modelData
            spacing: 16
            Repeater {
              model: parent.modelData
          Column {
            required property var modelData
            width: 282
            spacing: 4
            Text {
              text: modelData[0]
              color: Theme.subtext
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold }
            }
            Repeater {
              model: modelData[1]
              Item {
                required property var modelData
                width: 282; height: 20
                Text {
                  text: modelData[1]
                  color: Theme.text
                  font { family: Theme.uiFont; pixelSize: Theme.fontSize }
                }
                Rectangle {
                  anchors.right: parent.right
                  width: keys.implicitWidth + 12; height: 18; radius: 5
                  color: Qt.alpha(Theme.text, 0.10)
                  Text {
                    id: keys
                    anchors.centerIn: parent
                    text: modelData[0]
                    color: Theme.text
                    font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2; weight: Font.Medium }
                  }
                }
              }
            }
          }
            }
          }
        }
      }
    }
  }
}
