pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// How often and how lately each launcher item was used, so Spotlight puts
// what you use first. User state, not config: ~/.local/state/vibeos/launches.json.
Singleton {
  id: root
  readonly property string path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/vibeos/launches.json"
  property var data: ({})          // id -> { n, last (ms) }

  FileView {
    id: file
    path: root.path
    printErrors: false
    onLoaded: { try { root.data = JSON.parse(text()) || {}; } catch (e) { root.data = {}; } }
  }
  Process { running: true; command: ["mkdir", "-p", root.path.replace(/\/[^/]*$/, "")] }

  function record(id: string): void {
    const d = Object.assign({}, data);
    d[id] = { n: ((d[id] || {}).n || 0) + 1, last: Date.now() };
    data = d;
    file.setText(JSON.stringify(d));
  }
  // A score bonus: grows with use, halves if not used for a week.
  function boost(id: string): real {
    const d = data[id];
    if (!d) return 0;
    const recent = Date.now() - d.last < 7 * 24 * 3600 * 1000 ? 1 : 0.5;
    return Math.min(14, 4 * Math.log2(1 + d.n)) * recent;
  }
}
