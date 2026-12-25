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
import qs.vim
import qs.system
import qs.compositor
import qs.overview
import qs.clipboard
import qs.bus
import qs.bodge

ShellRoot {
  // Quickshell's per-file watch misses some atomic saves (Docker bind mounts,
  // and in the VM saves that replace the file), so a directory watcher
  // (dev/watch.sh in Docker, compositor/reload-watch.sh in the session) calls
  // `qs ipc call dev reload` instead and starts the shell with this set.
  settings.watchFiles: Quickshell.env("VIBEOS_POLL_RELOAD") !== "1"

  Dev {}
  // Singletons load when first used; these only answer IPC, so use them here.
  readonly property var ipcOnly: [Snap, Media, Health, Activity, Verbs, BodgeState]

  Wallpaper {}
  Dock {}
  HotCorners {}
  BatteryAlerts {}

  LazyLoader { active: Config.barMode === "panel"; PanelBar {} }
  LazyLoader { active: Config.barMode === "floating"; FloatingBar {} }

  Launcher {}
  Wheel {}
  Hud {}
  Picker {}
  Switcher {}
  Banners {}
  NotificationCenter {}
  ControlCenter {}
  Osd {}
  VimBadge {}
  SystemMenu {}
  Confirm {}
  About {}
  Shortcuts {}
  Settings {}
  IdleLock {}
  MissionControl {}
  ClipboardPanel {}
  Bodges {}
  Recorder {}
}
