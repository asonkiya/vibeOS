pragma Singleton
import Quickshell
import QtQuick

Singleton {
  readonly property color base: "#1e1e2e"
  readonly property color surface: "#313244"
  readonly property color overlay: "#45475a"
  readonly property color text: "#cdd6f4"
  readonly property color subtext: "#a6adc8"
  readonly property color accent: "#89b4fa"
  readonly property color urgent: "#f38ba8"
  readonly property color workspaceActive: "#fab387"   // focused workspace pill (orange)

  readonly property string font: "JetBrains Mono"
  readonly property int fontSize: 13
  readonly property int barHeight: 32
  readonly property int radius: 10

  readonly property int hudWidth: 440     // the vibe HUD card
  readonly property int hudGap: 10

  readonly property int searchWidth: 420
  readonly property int searchHeight: 24
  // Where the launcher's field sits so it lands exactly on the bar's pill.
  readonly property real searchTop: (Config.barMode === "panel" ? 0 : 14 + 2)
                                    + (barHeight - searchHeight) / 2 - 6
}
