pragma Singleton
import Quickshell
import QtQuick

// The one place that knows which compositor is running. Shell modules use only
// this interface; a new compositor means a new backend file, nothing else.
//   workspaces: [{ id: int, name: string, focused: bool, urgent: bool }]
//   focusWorkspace(name: string)
Singleton {
  readonly property string name: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ? "hyprland"
                               : Quickshell.env("SWAYSOCK") ? "sway" : "none"
  readonly property var backend: name === "hyprland" ? hypr.item
                               : name === "sway" ? sway.item : null

  readonly property var workspaces: backend ? backend.workspaces : []
  function focusWorkspace(name: string): void { if (backend) backend.focusWorkspace(name); }

  LazyLoader { id: hypr; active: root.name === "hyprland"; HyprlandBackend {} }
  LazyLoader { id: sway; active: root.name === "sway"; SwayBackend {} }
  id: root
}
