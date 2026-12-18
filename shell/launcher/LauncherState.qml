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
  }

  function show(q: string): void { query = q; open = true; }
  function hide(): void { open = false; query = ""; }
  function toggle(): void { if (open) hide(); else show(""); }

  IpcHandler {
    target: "launcher"
    function toggle(): void { root.toggle(); }
    function open(query: string): void { root.show(query); }
    function close(): void { root.hide(); }
    function isOpen(): bool { return root.open; }
  }
}
