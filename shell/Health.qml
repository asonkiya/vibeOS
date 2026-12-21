pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// What the shell knows about its own state, for vm/check (and agents):
// `qs ipc call health state`. Pieces report numbers a screenshot can't be
// trusted for, e.g. the dock's item count (it came up empty at one login).
Singleton {
  id: root
  property var reports: ({})
  function report(key: string, value: var): void {
    const r = Object.assign({}, reports); r[key] = value; reports = r;
  }

  IpcHandler {
    target: "health"
    function state(): string {
      return JSON.stringify(Object.assign({
        apps: DesktopEntries.applications.values.length,
        screens: Quickshell.screens.length,
        look: Config.look,
        barMode: Config.barMode,
        dockEnabled: Config.dock,
      }, root.reports));
    }
  }
}
