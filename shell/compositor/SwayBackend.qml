import Quickshell
import Quickshell.I3

Scope {
  readonly property var workspaces: I3.workspaces.values
    .map(w => ({ id: w.number, name: w.name, focused: w.focused, urgent: w.urgent }))
    .sort((a, b) => a.id - b.id)

  function focusWorkspace(name: string): void { I3.dispatch(`workspace ${name}`); }
  function focusDirection(dir: string): void { I3.dispatch(`focus ${dir}`); }
  function toggleFullscreen(): void { I3.dispatch("fullscreen toggle"); }
  function closeWindow(): void { I3.dispatch("kill"); }
  function stepWorkspace(by: int): void { I3.dispatch(by < 0 ? "workspace prev" : "workspace next"); }
  function sendShortcut(mods: var, key: string): void { console.warn("SwayBackend: sendShortcut not supported"); }
  // dev/sway.conf binds nothing the wheel needs, so no mode is needed.
  function keyGrab(name: string): void {}
  readonly property var minimized: []
  function minimize(address: string): void { I3.dispatch("move scratchpad"); }
  function unminimize(address: string): void {}
}
