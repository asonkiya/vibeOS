pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Whether Mission Control is showing.
Singleton {
  id: root
  property bool open: false
  onOpenChanged: if (open) { Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); }
  IpcHandler {
    target: "overview"
    function toggle(): void { root.open = !root.open; }
    function close(): void { root.open = false; }
    function isOpen(): bool { return root.open; }
  }
}
