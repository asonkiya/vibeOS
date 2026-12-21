pragma Singleton
import Quickshell
import QtQuick
import qs.compositor
import qs.bus
import qs.vibe
import qs.system

// Everything the launcher can find. An item is
//   { title, subtitle, tag, run: function, icon? (an icon name, shown instead of the tag) }
// Add a source by adding a property here and listing it in `all`.
Singleton {
  readonly property var apps: DesktopEntries.applications.values
    .filter(e => !e.noDisplay)
    .map(e => ({ title: e.name, subtitle: e.comment || e.genericName || "", tag: "app", icon: e.icon,
                 boost: Recents.boost(e.id), run: () => { Recents.record(e.id); e.execute(); } }))

  readonly property var workspaces: Compositor.workspaces.map(w => ({
    title: `Desktop ${w.name}`, subtitle: w.focused ? "current" : "", tag: "go", glyph: "\uf108",
    run: () => Compositor.focusWorkspace(w.name) }))

  // Actions of the focused bus surface, e.g. "Next chapter" while reading.
  readonly property var page: {
    const f = Bus.focused;
    if (!f) return [];
    const where = f.record && f.record.title ? f.record.title : f.surface;
    return Kinds.shown(f.kind, f.actions).map(a => ({ title: Kinds.action(f.kind, a).label, subtitle: where, tag: f.kind,
                                 run: () => Bus.invoke(f.id, a) }));
  }

  readonly property var commands: [
    { title: "System Settings", subtitle: "wallpaper, dock, hot corners, lock", tag: "shell", glyph: "\uf013",
      run: () => SystemState.settingsOpen = true },
    { title: "Reload shell", subtitle: "re-read every QML file", tag: "shell", glyph: "\uf2f9",
      run: () => Quickshell.reload(false) },
  ]

  // Arithmetic typed into search: "12*7", "(3+4)^2", "1500*0.2". Only digits
  // and operators reach eval. Return copies the answer.
  function calc(text) {
    const q = text.trim().replace(/,/g, "").replace(/×/g, "*").replace(/÷/g, "/");
    if (!/^[0-9+\-*/().^%\s]+$/.test(q) || !/[+\-*/^%]/.test(q) || !/\d/.test(q)) return null;
    let v;
    try { v = Function(`"use strict"; return (${q.replace(/\^/g, "**")});`)(); } catch (e) { return null; }
    if (typeof v !== "number" || !isFinite(v)) return null;
    const out = String(Number(v.toPrecision(12)));
    return { title: `= ${out}`, subtitle: `${text.trim()}  ·  Return copies it`, tag: "calc", glyph: "\uf1ec",
             run: () => Quickshell.execDetached(["wl-copy", out]) };
  }
  function web(text) {
    return { title: `Search the web for “${text.trim()}”`, subtitle: "Google", tag: "web", glyph: "\uf0ac",
             run: () => Qt.openUrlExternally("https://www.google.com/search?q=" + encodeURIComponent(text.trim())) };
  }

  // The launcher's last result: hand the query to the vibe HUD's agent.
  function ask(text) {
    return { title: `Ask vibe: ${text}`, subtitle: "change the desktop", tag: "vibe", glyph: "\u2726",
             run: () => { AgentState.ask(text); AgentState.open = true; } };
  }

  readonly property var all: [...page, ...commands, ...workspaces, ...apps]
}
