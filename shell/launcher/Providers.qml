pragma Singleton
import Quickshell
import QtQuick
import qs.compositor
import qs.bus
import qs.vibe

// Everything the launcher can find. An item is
//   { title, subtitle, tag, run: function, icon? (an icon name, shown instead of the tag) }
// Add a source by adding a property here and listing it in `all`.
Singleton {
  readonly property var apps: DesktopEntries.applications.values
    .filter(e => !e.noDisplay)
    .map(e => ({ title: e.name, subtitle: e.comment || e.genericName || "", tag: "app", icon: e.icon,
                 run: () => e.execute() }))

  readonly property var workspaces: Compositor.workspaces.map(w => ({
    title: `Workspace ${w.name}`, subtitle: w.focused ? "current" : "", tag: "go",
    run: () => Compositor.focusWorkspace(w.name) }))

  // Actions of the focused bus surface, e.g. "Next chapter" while reading.
  readonly property var page: {
    const f = Bus.focused;
    if (!f) return [];
    const where = f.record && f.record.title ? f.record.title : f.surface;
    return f.actions.map(a => ({ title: Kinds.action(f.kind, a).label, subtitle: where, tag: f.kind,
                                 run: () => Bus.invoke(f.id, a) }));
  }

  readonly property var commands: [
    { title: "Reload shell", subtitle: "re-read every QML file", tag: "shell",
      run: () => Quickshell.reload(false) },
  ]

  // The launcher's last result: hand the query to the vibe HUD's agent.
  function ask(text) {
    return { title: `Ask vibe: ${text}`, subtitle: "change the desktop", tag: "vibe",
             run: () => { AgentState.ask(text); AgentState.open = true; } };
  }

  readonly property var all: [...page, ...commands, ...workspaces, ...apps]
}
