import Quickshell
import Quickshell.Io
import QtQuick

// Agent-facing hooks. `qs -p shell ipc show` lists them.
Scope {
  IpcHandler {
    target: "dev"
    function reload(): void { Quickshell.reload(false); }
    function barMode(): string { return Config.barMode; }
  }

  // Keep the failure popup, drop the success one: it covers screenshots.
  Connections {
    target: Quickshell
    function onReloadCompleted() { Quickshell.inhibitReloadPopup(); }
  }
}
