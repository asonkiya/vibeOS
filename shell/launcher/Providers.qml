pragma Singleton
import Quickshell
import QtQuick
import qs.compositor

// Everything the launcher can find. An item is
//   { title, subtitle, tag, run: function }
// Add a source by adding a property here and listing it in `all`.
Singleton {
  readonly property var apps: DesktopEntries.applications.values
    .filter(e => !e.noDisplay)
    .map(e => ({ title: e.name, subtitle: e.comment || e.genericName || "", tag: "app",
                 run: () => e.execute() }))

  readonly property var workspaces: Compositor.workspaces.map(w => ({
    title: `Workspace ${w.name}`, subtitle: w.focused ? "current" : "", tag: "go",
    run: () => Compositor.focusWorkspace(w.name) }))

  readonly property var commands: [
    { title: "Reload shell", subtitle: "re-read every QML file", tag: "shell",
      run: () => Quickshell.reload(false) },
  ]

  readonly property var all: [...commands, ...workspaces, ...apps]
}
