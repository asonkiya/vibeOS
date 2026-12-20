pragma Singleton
import Quickshell
import QtQuick

// The one place that knows which compositor is running. Shell modules use only
// this interface; a new compositor means a new backend file, nothing else.
//   workspaces: [{ id: int, name: string, focused: bool, urgent: bool }]
//   focusWorkspace(name)
//   command(verb): "focus left|right|up|down", "fullscreen", "close"
//   keyGrab(name): switch the compositor's binds to a named set while a shell
//     surface needs keys the compositor would take; "" restores them
Singleton {
  id: root
  readonly property string name: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ? "hyprland"
                               : Quickshell.env("SWAYSOCK") ? "sway" : "none"
  readonly property var backend: name === "hyprland" ? hypr.item
                               : name === "sway" ? sway.item : null

  readonly property var workspaces: backend ? backend.workspaces : []
  function focusWorkspace(name: string): void { if (backend) backend.focusWorkspace(name); }
  function keyGrab(name: string): void { if (backend) backend.keyGrab(name); }
  function command(verb: string): void {
    if (!backend) return;
    const [v, arg] = verb.split(" ");
    if (v === "focus") backend.focusDirection(arg);
    else if (v === "fullscreen") backend.toggleFullscreen();
    else if (v === "close") backend.closeWindow();
    else console.warn(`Compositor: unknown command "${verb}"`);
  }

  LazyLoader { id: hypr; active: root.name === "hyprland"; HyprlandBackend {} }
  LazyLoader { id: sway; active: root.name === "sway"; SwayBackend {} }
}
