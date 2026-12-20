import Quickshell
import Quickshell.Services.UPower
import QtQuick
import qs

// Low-battery warnings, as notifications: once at Theme.batteryWarn percent,
// and a critical (sticky) one at Theme.batteryCritical, while discharging.
// Plugging in re-arms them.
Scope {
  id: root
  readonly property var b: UPower.displayDevice
  readonly property real pct: b && b.isPresent ? (b.percentage <= 1 ? b.percentage * 100 : b.percentage) : 100
  readonly property bool discharging: !!b && b.state === UPowerDeviceState.Discharging
  property int warned: 101        // the lowest level warned about since last charge

  onPctChanged: check()
  onDischargingChanged: { if (!discharging) warned = 101; check(); }
  function check() {
    if (!discharging) return;
    if (pct <= Theme.batteryCritical && warned > Theme.batteryCritical) {
      warned = Theme.batteryCritical;
      Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", "critical", "-i", "battery-caution",
                               `Battery critically low: ${Math.round(pct)}%`, "Plug in now, or the computer will sleep soon."]);
    } else if (pct <= Theme.batteryWarn && warned > Theme.batteryWarn) {
      warned = Theme.batteryWarn;
      Quickshell.execDetached(["notify-send", "-a", "Battery", "-i", "battery-low",
                               `Battery low: ${Math.round(pct)}%`, "Plug in soon."]);
    }
  }
}
