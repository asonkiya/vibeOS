import Quickshell
import Quickshell.Hyprland

// Tested on Hyprland 0.57.2 in the VM. Since 0.55 `dispatch` takes a Lua expression (as `hyprctl dispatch` does),
// not the old "workspace 2" form. Names are checked against 0.57.2 in
// research/hyprland-0.57.2-lua-api.md.
Scope {
  readonly property var workspaces: Hyprland.workspaces.values
    .filter(w => w.id > 0)
    .map(w => ({ id: w.id, name: w.name, focused: w.focused, urgent: w.urgent }))
    .sort((a, b) => a.id - b.id)

  function lua(expr: string): void { Hyprland.dispatch(expr); }
  function focusWorkspace(name: string): void {
    const ws = /^\d+$/.test(name) ? name : JSON.stringify(name);
    lua(`hl.dsp.focus({ workspace = ${ws} })`);
  }
  function focusDirection(dir: string): void { lua(`hl.dsp.focus({ direction = "${dir}" })`); }
  function toggleFullscreen(): void { lua("hl.dsp.window.fullscreen()"); }
  function closeWindow(): void { lua("hl.dsp.window.close()"); }
  // The submap is defined in compositor/hyprland.lua.
  function keyGrab(name: string): void { lua(`hl.dsp.submap(${JSON.stringify(name || "reset")})`); }
}
