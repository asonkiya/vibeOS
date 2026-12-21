pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The one place that knows which compositor is running. Shell modules use only
// this interface; a new compositor means a new backend file, nothing else.
//   workspaces: [{ id: int, name: string, focused: bool, urgent: bool }]
//   focusWorkspace(name)
//   command(verb): "focus left|right|up|down", "fullscreen", "close", "minimize",
//     "workspace prev|next"
//   sendKeys(chord): send a shortcut such as "ctrl+shift+t" to the focused window
//   keyGrab(name): switch the compositor's binds to a named set while a shell
//     surface needs keys the compositor would take; "" restores them
//   minimized: [{ address, appId, title }] windows minimized (put away)
//   minimize(address): put a window away ("" = the focused one)
//   unminimize(address): bring it back to the current workspace, focused
Singleton {
  id: root
  readonly property string name: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ? "hyprland"
                               : Quickshell.env("SWAYSOCK") ? "sway" : "none"
  readonly property var backend: name === "hyprland" ? hypr.item
                               : name === "sway" ? sway.item : null

  readonly property var workspaces: backend ? backend.workspaces : []
  function focusWorkspace(name: string): void { if (backend) backend.focusWorkspace(name); }
  function keyGrab(name: string): void { if (backend) backend.keyGrab(name); }
  readonly property var minimized: backend ? backend.minimized : []
  function minimize(address: string): void { if (backend) backend.minimize(address); }
  function unminimize(address: string): void { if (backend) backend.unminimize(address); }
  function command(verb: string): void {
    if (!backend) return;
    const [v, arg] = verb.split(" ");
    if (v === "focus") backend.focusDirection(arg);
    else if (v === "fullscreen") backend.toggleFullscreen();
    else if (v === "close") backend.closeWindow();
    else if (v === "minimize") backend.minimize("");
    else if (v === "workspace") backend.stepWorkspace(arg === "prev" ? -1 : 1);
    else console.warn(`Compositor: unknown command "${verb}"`);
  }

  function sendKeys(chord: string): void {
    if (!backend) return;
    const parts = chord.toLowerCase().split("+");
    backend.sendShortcut(parts.slice(0, -1), parts[parts.length - 1]);
  }

  IpcHandler {
    target: "compositor"
    function minimize(): void { root.minimize(""); }
    function minimized(): string { return JSON.stringify(root.minimized); }
    function keys(chord: string): void { root.sendKeys(chord); }
  }

  LazyLoader { id: hypr; active: root.name === "hyprland"; HyprlandBackend {} }
  LazyLoader { id: sway; active: root.name === "sway"; SwayBackend {} }
}
