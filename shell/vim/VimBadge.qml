import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs

// The mode badge for vim keys in native apps (compositor/vim.lua tells it the
// mode, the pending keys and the window's lower right corner): the same pill
// web pages draw for themselves (bus/vim-page.js). It never takes input.
Scope {
  id: root
  property string mode: "insert"       // "insert": nothing shown
  property string pending: ""
  property int cornerX: 0
  property int cornerY: 0
  IpcHandler {
    target: "vim"
    function mode(mode: string, pending: string, x: int, y: int): void {
      root.mode = mode; root.pending = pending; root.cornerX = x; root.cornerY = y;
    }
    function state(): string { return JSON.stringify({ mode: root.mode, pending: root.pending }); }
  }

  // Always there, the size of the screen and see-through: a layer that
  // appeared, moved or resized while vim.lua's keys were going out made
  // Hyprland hand the app its keyboard focus again with the last sent key
  // still down, and the app repeated it (Ctrl+X became xxxxx).
  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vibeos-vim"
    color: "transparent"
    mask: Region {}

    Rectangle {
      id: pill
      visible: root.mode !== "insert"
      x: Math.max(4, Math.min(root.cornerX - width - 12, win.width - width - 4))
      y: Math.max(4, Math.min(root.cornerY - height - 10, win.height - height - 4))
      width: row.implicitWidth + 14; height: 19
      radius: 6
      color: root.mode === "visual" ? Theme.link : Theme.accent
      Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
          text: root.mode === "visual" ? "Visual" : root.mode === "files" ? "Files" : "Normal"
          color: Theme.onAccent
          font { family: Theme.uiFont; pixelSize: 11; weight: Font.DemiBold }
        }
        Text {
          visible: root.pending !== ""
          text: root.pending
          color: Theme.onAccent; opacity: 0.8
          font { family: "JetBrainsMono Nerd Font"; pixelSize: 11 }
        }
      }
    }
  }
}
