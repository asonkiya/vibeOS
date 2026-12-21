pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
  id: root
  // The palette: shell/tokens.json, "day" or "night" by the clock
  // (Config "appearance": "auto", or fixed "day" / "night"). GTK apps, Chrome
  // and web pages follow through the system colour scheme, set below.
  FileView { id: tok; path: Qt.resolvedUrl("tokens.json"); blockLoading: true; watchChanges: true; onFileChanged: reload() }
  readonly property var tokens: { try { return JSON.parse(tok.text()) || {}; } catch (e) { return {}; } }
  readonly property string appearance: Config.pref("appearance", "auto")
  SystemClock { id: clock; precision: SystemClock.Minutes }
  readonly property bool day: appearance === "day"
      || (appearance === "auto" && clock.hours >= (tokens.dayStart ?? 7) && clock.hours < (tokens.nightStart ?? 18))
  readonly property var palette: (day ? tokens.day : tokens.night) || ({})
  onDayChanged: scheme()
  Component.onCompleted: scheme()
  // The system colour scheme (GTK apps, Chrome, web pages follow it), and
  // the compositor's borders and title bars: hyprland.lua reads the mode from
  // a file and is reloaded only when it changed (not on every shell reload);
  // running terminals and Chrome's toolbar are switched then too.
  function scheme(): void {
    Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", day ? "prefer-light" : "prefer-dark"]);
    Quickshell.execDetached(["sh", "-c", 'f="${XDG_CACHE_HOME:-$HOME/.cache}/vibeos/appearance"; mkdir -p "$(dirname "$f")"; printf "[main]\\ninitial-color-theme=%s\\n" "$([ "$1" = day ] && echo light || echo dark)" > "$(dirname "$f")/foot-theme.ini"; [ "$(cat "$f" 2>/dev/null)" = "$1" ] && exit; echo "$1" > "$f"; hyprctl dispatch "hl.dsp.reload_config()"; pkill "-$([ "$1" = day ] && echo USR2 || echo USR1)" -x foot; "$2" "$1"',
                             "sh", day ? "day" : "night", Quickshell.shellDir + "/../browser/install-theme.sh"]);
  }
  IpcHandler {
    target: "appearance"
    function set(mode: string): void { if (["auto", "day", "night"].includes(mode)) Config.set("appearance", mode); }
    // Day <-> night by hand (which also stops the cycling); "auto" resumes it.
    function toggle(): void { Config.set("appearance", root.day ? "night" : "day"); }
    function auto(): void { Config.set("appearance", "auto"); }
    function state(): string { return JSON.stringify({ appearance: root.appearance, day: root.day }); }
  }

  readonly property color crust: palette.crust ?? "#090e26"
  readonly property color mantle: palette.mantle ?? "#10173a"
  readonly property color base: palette.base ?? "#161e3e"
  readonly property color surface: palette.surface ?? "#232c56"
  readonly property color overlay: palette.overlay ?? "#38406e"
  readonly property color text: palette.text ?? "#f3ead9"
  readonly property color subtext: palette.subtext ?? "#b4bbd6"
  readonly property color accent: palette.accent ?? "#e0a765"
  readonly property color onAccent: palette.onAccent ?? "#2b1a08"
  readonly property color link: palette.link ?? "#9dc0ff"
  readonly property color urgent: palette.urgent ?? "#ff8f8f"

  readonly property string font: "JetBrains Mono"
  readonly property string uiFont: tokens.fonts?.ui ?? "Adwaita Sans"            // menu bar, search, dock labels
  readonly property string textFont: Config.look === "mac" ? uiFont : font
  readonly property int fontSize: 12              // small and dense: the owner prefers it
  readonly property int barHeight: Config.look === "mac" ? 22 : 28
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
