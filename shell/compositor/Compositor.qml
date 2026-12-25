pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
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
// Apps, macOS-style (an app = the windows sharing an app id):
//   quitApp(): close every window of the focused app
//   cycleApp(): the focused app's next window
//   hideApp(): put all the focused app's windows away; its dock icon brings them back
//   onScreen(toplevels): those not minimized; raise(toplevels): bring them all
//     forward, the first one focused
// The agent's desktop (a workspace of its own, where an agent's windows open):
//   agentWindows: how many windows are on it; agentActive: it is the one in front
//   toggleAgent(): go there, or come back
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
  readonly property int agentWindows: backend && backend.agentWindows || 0
  readonly property bool agentActive: !!(backend && backend.agentActive)
  function toggleAgent(): void { if (backend && backend.toggleAgent) backend.toggleAgent(); }
  readonly property var active: ToplevelManager.activeToplevel
  function onScreen(list) { const away = minimized.map(m => m.toplevel); return list.filter(t => !away.includes(t)); }
  function siblings() { const a = active; return a ? ToplevelManager.toplevels.values.filter(t => t.appId === a.appId) : []; }
  function raise(list): void { for (const t of onScreen(list).slice().reverse()) t.activate(); }
  function quitApp(): void { siblings().forEach(t => t.close()); }
  function cycleApp(): void {
    const s = onScreen(siblings());
    if (s.length > 1) s[(s.indexOf(active) + 1) % s.length].activate();
  }
  function hideApp(appId: string): void {      // "": the focused app
    const id = appId || (active ? active.appId : "");
    if (id && backend && backend.hideApp) backend.hideApp(id);
  }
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

  // As sendKeys, but pressed once the keys now held are released (for use from a key bind).
  function pressKeys(chord: string): void {
    if (!backend) return;
    const parts = chord.split("+");
    if (backend.pressKeys) backend.pressKeys(parts.slice(0, -1).map(p => p.toLowerCase()), parts[parts.length - 1]);
    else backend.sendShortcut(parts.slice(0, -1).map(p => p.toLowerCase()), parts[parts.length - 1]);
  }

  IpcHandler {
    target: "compositor"
    function minimize(): void { root.minimize(""); }
    function minimized(): string { return JSON.stringify(root.minimized); }
    function keys(chord: string): void { root.sendKeys(chord); }
    function quit(): void { root.quitApp(); }
    function cycle(): void { root.cycleApp(); }
    function hide(): void { root.hideApp(""); }
    function agent(): string { return JSON.stringify({ windows: root.agentWindows, active: root.agentActive }); }
    function toggleAgent(): void { root.toggleAgent(); }
  }

  LazyLoader { id: hypr; active: root.name === "hyprland"; HyprlandBackend {} }
  LazyLoader { id: sway; active: root.name === "sway"; SwayBackend {} }
}
