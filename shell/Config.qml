pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The knobs. Values the owner changes in System Settings live in
// settings.json (also fine to edit by hand, or ask the vibe agent); the
// defaults are here. Edit and save either; the shell reloads.
Singleton {
  id: root

  FileView { id: file; path: Qt.resolvedUrl("settings.json"); blockLoading: true; watchChanges: true; printErrors: false
             onFileChanged: reload() }
  readonly property var prefs: { try { return JSON.parse(file.text()) || {}; } catch (e) { return {}; } }
  function pref(key, fallback) { return prefs[key] !== undefined ? prefs[key] : fallback; }
  // Change one setting and save it (System Settings uses this).
  function set(key: string, value): void {
    const p = Object.assign({}, prefs);
    p[key] = value;
    file.setText(JSON.stringify(p, null, 2) + "\n");
  }

  // "mac": a macOS-style menu bar (app name, search icon) and Spotlight-style
  // search. "vibe": workspace pills and a search field in the bar.
  readonly property string look: pref("look", "mac")

  // "panel": full-width bar on the top edge, reserves space.
  // "floating": the same content as a pill floating over windows.
  readonly property string barMode: pref("barMode", "panel")

  // "bar": search field in the bar, results drop down from it.
  // "spotlight": no field in the bar; the launcher floats mid-screen.
  readonly property string launcherMode: look === "mac" ? "spotlight" : "bar"

  // The desktop behind the windows: an image path (empty: a theme gradient).
  readonly property string wallpaper: pref("wallpaper", "/usr/share/omarchy/themes/catppuccin/backgrounds/2-waves.webp")

  // The dock along the bottom. Its pinned apps are in layouts/dock.json.
  readonly property bool dock: pref("dock", true)
  readonly property int dockIcon: pref("dockIcon", 40)
  readonly property real dockMagnify: pref("dockMagnify", 1.5)      // 1: no magnification

  // Push the pointer into a corner: "overview" (Mission Control), "center"
  // (Notification Center), or "" for nothing.
  readonly property var hotCorners: pref("hotCorners", { topLeft: "", topRight: "", bottomLeft: "overview", bottomRight: "center" })

  // Lock the screen after this many idle minutes (0: never).
  readonly property int idleLockMinutes: pref("idleLockMinutes", 0)
}
