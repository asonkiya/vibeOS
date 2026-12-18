import Quickshell
import Quickshell.Hyprland

// UNTESTED: needs the VM. Dispatcher names below are the pre-Lua ones that
// Quickshell's Hyprland.dispatch passes through; check them against 0.57.
Scope {
  readonly property var workspaces: Hyprland.workspaces.values
    .filter(w => w.id > 0)
    .map(w => ({ id: w.id, name: w.name, focused: w.focused, urgent: w.urgent }))
    .sort((a, b) => a.id - b.id)

  readonly property var dirs: ({ left: "l", right: "r", up: "u", down: "d" })
  function focusWorkspace(name: string): void { Hyprland.dispatch(`workspace ${name}`); }
  function focusDirection(dir: string): void { Hyprland.dispatch(`movefocus ${dirs[dir]}`); }
  function toggleFullscreen(): void { Hyprland.dispatch("fullscreen"); }
  function closeWindow(): void { Hyprland.dispatch("killactive"); }
}
