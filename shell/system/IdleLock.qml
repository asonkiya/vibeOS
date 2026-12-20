import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// Locks the screen after Config.idleLockMinutes without input (0: never).
// Idle inhibitors (video players, calls) hold it off.
IdleMonitor {
  enabled: Config.idleLockMinutes > 0
  timeout: Math.max(1, Config.idleLockMinutes) * 60
  respectInhibitors: true
  onIsIdleChanged: if (isIdle) Quickshell.execDetached([Quickshell.shellDir + "/../compositor/lock.sh"])
}
