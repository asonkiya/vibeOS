pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs

// Files and folders in home matching the launcher's query (fd, 120 ms after
// typing stops; hidden files and node_modules skipped). Results are launcher
// items that open with the default app.
Singleton {
  id: root
  property var results: []
  readonly property string query: LauncherState.open ? LauncherState.query.trim() : ""
  readonly property string home: Quickshell.env("HOME")
  onQueryChanged: { results = []; if (query.length >= 2) wait.restart(); }

  Timer { id: wait; interval: 120; onTriggered: { find.running = false; find.running = true; } }
  Process {
    id: find
    command: ["fd", "--ignore-case", "--max-results", "5", "--exclude", "node_modules", "--fixed-strings", root.query, root.home]
    stdout: StdioCollector {
      onStreamFinished: {
        const q = root.query;
        root.results = text.split("\n").filter(l => l).map(p => {
          const dir = p.endsWith("/");
          const path = dir ? p.slice(0, -1) : p;
          const name = path.split("/").pop();
          return { title: name, subtitle: path.replace(root.home, "~"), tag: dir ? "folder" : "file",
                   glyph: dir ? "" : "", boost: -2,
                   run: () => Qt.openUrlExternally("file://" + path) };
        });
      }
    }
  }
}
