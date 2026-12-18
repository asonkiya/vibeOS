import Quickshell
import Quickshell.Hyprland

// UNTESTED: needs the VM. Dispatch syntax under Hyprland 0.57's Lua config is unverified.
Scope {
  readonly property var workspaces: Hyprland.workspaces.values
    .filter(w => w.id > 0)
    .map(w => ({ id: w.id, name: w.name, focused: w.focused, urgent: w.urgent }))
    .sort((a, b) => a.id - b.id)

  function focusWorkspace(name: string): void { Hyprland.dispatch(`workspace ${name}`); }
}
