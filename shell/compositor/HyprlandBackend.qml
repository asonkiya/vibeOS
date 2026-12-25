import Quickshell
import Quickshell.Hyprland
import QtQuick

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
  // A new window that opens nearly screen-sized is brought down once (see the script).
  property Connections fit: Connections {
    target: Hyprland
    function onRawEvent(e) {
      if (e.name === "openwindow") Quickshell.execDetached([Quickshell.shellDir + "/../compositor/fit-window.sh", e.data.split(",")[0]]);
      // Focus from the keyboard, the dock or the switcher doesn't raise a
      // floating window by itself (a click does): the window in front is on top.
      else if (e.name === "activewindowv2" && e.data) lua(`hl.dsp.window.alter_zorder({ mode = "top", window = "address:0x${e.data}" })`);
    }
  }
  function closeWindow(): void { lua("hl.dsp.window.close()"); }
  // Among the numbered desktops (VibeDesk.step in compositor/hyprland.lua skips the agent's).
  function stepWorkspace(by: int): void { Quickshell.execDetached(["hyprctl", "eval", `VibeDesk.step(${by < 0 ? -1 : 1})`]); }
  // Hyprland's names: CTRL SHIFT ALT SUPER; keys as xkb names (l, Return, equal).
  // After wtype has typed (the wheel's `type`), send_shortcut looks keys up in
  // wtype's keymap and answers "key not found" until a real key is pressed:
  // then wtype sends the chord itself, to the same focused window.
  function sendShortcut(mods: var, key: string): void {
    // A plain loop: through a `var` argument the list can arrive as something whose map() isn't an array's.
    const m = [], names = ({ ctrl: "CTRL", control: "CTRL", shift: "SHIFT", alt: "ALT", super: "SUPER", cmd: "SUPER" });
    for (let i = 0; i < mods.length; i++) m.push(names[mods[i]] || String(mods[i]).toUpperCase());
    const expr = `hl.dsp.send_shortcut({ mods = ${JSON.stringify(m.join(" "))}, key = ${JSON.stringify(key)} })`;
    const w = ({ CTRL: "ctrl", SHIFT: "shift", ALT: "alt", SUPER: "logo" });
    const wt = ["wtype", ...m.flatMap(x => ["-M", w[x] || x.toLowerCase()]), "-k", key, ...m.flatMap(x => ["-m", w[x] || x.toLowerCase()])];
    Quickshell.execDetached(["sh", "-c", 'hyprctl dispatch "$1" | grep -qx ok || { shift; exec "$@"; }', "sh", expr, ...wt]);
  }
  // Press a chord on the second keyboard (apps/vibeos-keys, through compositor/vim.lua's
  // VibeVim.keys): it waits until the real modifiers are up, so it is safe to
  // call from a key bind that is still held. Only keys that keyboard knows.
  function pressKeys(mods: var, key: string): void {
    const m = [];
    for (let i = 0; i < mods.length; i++) m.push(String(mods[i]).toUpperCase().replace("CONTROL", "CTRL"));
    Quickshell.execDetached(["hyprctl", "eval", `if VibeVim and VibeVim.keys then VibeVim.keys(${JSON.stringify(m.join(" "))}, ${JSON.stringify(key)}) end`]);
  }
  // Minimized windows live on a hidden special workspace (Hyprland has no
  // minimize of its own).
  readonly property var minimized: Hyprland.toplevels.values
    .filter(t => t.workspace && t.workspace.name === "special:minimized")
    .map(t => ({ address: t.address, appId: (t.lastIpcObject || {}).class || (t.wayland ? t.wayland.appId : ""), title: t.title, toplevel: t.wayland }))
  function minimize(address: string): void {
    const sel = address ? `, window = "address:0x${address.replace(/^0x/, "")}"` : "";
    lua(`hl.dsp.window.move({ workspace = "special:minimized", follow = false${sel} })`);
  }
  // Hide an app, macOS-style: all its windows put away at once.
  function hideApp(appId: string): void {
    Hyprland.toplevels.values
      .filter(t => t.wayland && t.wayland.appId === appId && !(t.workspace && t.workspace.name === "special:minimized"))
      .forEach(t => minimize(t.address));
  }
  function unminimize(address: string): void {
    const sel = `window = "address:0x${address.replace(/^0x/, "")}"`;
    const ws = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1;
    lua(`hl.dsp.window.move({ workspace = ${ws}, ${sel} })`);
    lua(`hl.dsp.focus({ ${sel} })`);
  }
  // The agent's desktop: the workspace named "agent" (VibeDesk in compositor/hyprland.lua).
  readonly property int agentWindows: Hyprland.toplevels.values.filter(t => t.workspace && t.workspace.name === "agent").length
  readonly property bool agentActive: !!Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.name === "agent"
  function toggleAgent(): void { Quickshell.execDetached(["hyprctl", "eval", "VibeDesk.toggle()"]); }
  // The submap is defined in compositor/hyprland.lua.
  function keyGrab(name: string): void { lua(`hl.dsp.submap(${JSON.stringify(name || "reset")})`); }
}
