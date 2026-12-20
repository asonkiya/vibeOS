//@ pragma UseQApplication
import Quickshell
import QtQuick
import qs.layouts
import qs.launcher
import qs.wheel
import qs.vibe
import qs.switcher
import qs.notify
import qs.control
import qs.system

ShellRoot {
  // In the Docker dev box Quickshell's per-file watch misses host-side atomic
  // saves, so dev/watch.sh watches the directory and calls `qs ipc call dev reload`.
  settings.watchFiles: Quickshell.env("VIBEOS_POLL_RELOAD") !== "1"

  Dev {}

  Wallpaper {}
  Dock {}

  LazyLoader { active: Config.barMode === "panel"; PanelBar {} }
  LazyLoader { active: Config.barMode === "floating"; FloatingBar {} }

  Launcher {}
  Wheel {}
  Hud {}
  Switcher {}
  Banners {}
  NotificationCenter {}
  ControlCenter {}
  Osd {}
  SystemMenu {}
  Confirm {}
  About {}
  Shortcuts {}
}
