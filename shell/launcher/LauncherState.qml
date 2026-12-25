pragma Singleton
import Quickshell
import Quickshell.Io

// Open/closed state, shared by the launcher window and anything that opens it
// (the bar's search pill, a key binding via IPC).
Singleton {
  id: root
  // Kept across reloads, so the launcher can be restyled while it is open.
  property alias open: persist.open
  property alias query: persist.query
  PersistentProperties {
    id: persist
    reloadableId: "launcherState"
    property bool open: false
    property string query: ""
    property string subject: ""
  }
  // A thing the search is about (the selection key): the results are then what
  // can be done with it (Plumb), and typing narrows those.
  property alias subject: persist.subject
  readonly property string vibe: Quickshell.shellDir + "/../bin/vibe"
  function act(): void { sel.running = true; }
  Process {
    id: sel
    command: [root.vibe, "selection"]
    stdout: StdioCollector { onStreamFinished: { root.subject = text.trim(); root.query = ""; root.open = true; } }
  }

  function show(q: string): void { query = q; open = true; }
  function hide(): void { open = false; query = ""; subject = ""; }
  function toggle(): void { if (open) hide(); else show(""); }

  IpcHandler {
    target: "launcher"
    function toggle(): void { root.toggle(); }
    function open(query: string): void { root.show(query); }
    function close(): void { root.hide(); }
    function isOpen(): bool { return root.open; }
    function act(): void { root.act(); }
    function about(text: string): void { root.subject = text; root.query = ""; root.open = true; }
    function subject(): string { return root.subject; }
  }
}
