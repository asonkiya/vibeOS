import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import qs.vibe

// The ✦ menu, dropping from the left of the menu bar like the Apple menu.
LazyLoader {
  active: SystemState.menuOpen

  PanelWindow {
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "vibeos-menu"
    color: "transparent"
    MouseArea { anchors.fill: parent; onClicked: SystemState.menuOpen = false }

    Rectangle {
      x: 6; y: 2
      width: 230
      height: col.implicitHeight + 10
      radius: 9
      color: Qt.alpha(Theme.base, 0.86)
      border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
      focus: true
      Keys.onEscapePressed: SystemState.menuOpen = false
      Column {
        id: col
        x: 5; y: 5; width: parent.width - 10
        MenuItem { label: "About This vibeOS"; onTriggered: { SystemState.menuOpen = false; SystemState.aboutOpen = true; } }
        MenuSeparator {}
        MenuItem { label: "System Settings…"; shortcut: "Super ,"; onTriggered: { SystemState.menuOpen = false; SystemState.settingsOpen = true; } }
        MenuSeparator {}
        MenuItem { label: "Ask vibe…"; shortcut: "Super A"; onTriggered: { SystemState.menuOpen = false; AgentState.open = true; } }
        MenuItem { label: "Keyboard Shortcuts"; shortcut: "Super /"; onTriggered: { SystemState.menuOpen = false; SystemState.shortcutsOpen = true; } }
        MenuSeparator {}
        MenuItem { label: "Sleep"; onTriggered: SystemState.request("sleep") }
        MenuItem { label: "Restart…"; onTriggered: SystemState.request("restart") }
        MenuItem { label: "Shut Down…"; onTriggered: SystemState.request("shutdown") }
        MenuSeparator {}
        MenuItem { label: "Lock Screen"; shortcut: "Super Ctrl Q"
                   onTriggered: { SystemState.menuOpen = false; Quickshell.execDetached([Quickshell.shellDir + "/../compositor/lock.sh"]); } }
        MenuItem { label: "Log Out…"; shortcut: "Super Shift Q"; onTriggered: SystemState.request("logout") }
      }
    }
  }
}
