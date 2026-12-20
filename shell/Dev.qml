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

  // No reload popups: success would cover screenshots, and the vibe HUD
  // shows failures (shell error in the bar, the cause and a fix in the HUD).
  Connections {
    target: Quickshell
    function onReloadCompleted() { Quickshell.inhibitReloadPopup(); }
    function onReloadFailed() { Quickshell.inhibitReloadPopup(); }
  }
}
