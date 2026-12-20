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

  readonly property string font: "JetBrains Mono"
  readonly property string uiFont: "Adwaita Sans"            // menu bar, search, dock labels
  readonly property string textFont: Config.look === "mac" ? uiFont : font
  readonly property int fontSize: 12              // small and dense: the owner prefers it
  readonly property int barHeight: Config.look === "mac" ? 24 : 30
  readonly property int radius: 10
  readonly property int panelInset: 10          // floating panels from the screen edges and the bar
  readonly property real panelAlpha: 0.86       // floating panels' fill (blur shows through the rest)

  readonly property color barColor: Qt.alpha(base, Config.look === "mac" ? 0.55 : 0.72)   // see-through: the wallpaper shows

  readonly property int dockIcon: Config.dockIcon     // set in System Settings
  readonly property int dockPad: 6
  readonly property int dockGap: 6           // between the dock and the screen edge
  readonly property real dockMagnify: Config.dockMagnify
  readonly property real dockMagnifyReach: 2.5   // icons either side that grow too

  readonly property int switcherIcon: 64
  readonly property int switcherPad: 16
  readonly property int switcherDelayMs: 150   // a quicker Super+Tab just flips to the last app

  readonly property int controlWidth: 312
  readonly property int osdMs: 1500
  readonly property int confirmSeconds: 60
  readonly property int batteryWarn: 20
  readonly property int batteryCritical: 10
  readonly property int hotCornerMs: 150
  readonly property int clipMax: 50
  readonly property int snapGap: 8              // around and between snapped windows

  readonly property int notifyWidth: 320
  readonly property int notifyBannerMs: 5000
  readonly property int notifyMaxBanners: 4

  readonly property int hudWidth: 400     // the vibe HUD card

  readonly property int searchWidth: 420
  readonly property int searchHeight: 24
  // Where the launcher's field sits so it lands exactly on the bar's pill.
  readonly property real searchTop: (Config.barMode === "panel" ? 0 : 14 + 2)
                                    + (barHeight - searchHeight) / 2 - 6
}
