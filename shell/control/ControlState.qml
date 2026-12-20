pragma Singleton
import Quickshell
import Quickshell.Io

// Whether the Control Center is open; kept across reloads.
Singleton {
  id: root
  property alias open: persist.open
  PersistentProperties { id: persist; reloadableId: "controlCenter"; property bool open: false }
  IpcHandler {
    target: "control"
    function toggle(): void { root.open = !root.open; }
    function close(): void { root.open = false; }
    function isOpen(): bool { return root.open; }
  }
}
