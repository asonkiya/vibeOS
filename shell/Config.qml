pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The knobs. The defaults are here, in the repo; the owner's choices (System
// Settings, Keep in Dock, the wheel's mode) live outside it, in
// ~/.config/vibeos/ (`dir`), so updating the repo never resets them. Edit
// either by hand, or ask the vibe agent; the shell picks changes up.
Singleton {
  id: root

  // The owner's state: settings.json here, also layouts' dock.json.
  readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/vibeos"
  Process { running: true; command: ["mkdir", "-p", root.dir] }

  FileView { id: file; path: root.dir + "/settings.json"; blockLoading: true; watchChanges: true; printErrors: false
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

  // The desktop behind the windows: an image path (empty: the theme's own
  // sky, which follows day and night).
  readonly property string wallpaper: pref("wallpaper", "")

  // "auto": the day look by day, the night look by night (hours in
  // tokens.json). "day" / "night": stay there.
  readonly property string appearance: pref("appearance", "auto")

  // Vim keys in text fields everywhere (bus/vim-page.js, apps/vim-engine.lua):
  // Escape (or jk) in a field enters Normal mode. vimPage: Escape outside a
  // field turns on page keys (j k d u, f for link letters). Pages read these
  // from the settings file through bus/vibeos-mods.
  readonly property bool vim: pref("vim", true)
  readonly property bool vimPage: pref("vimPage", true)
  readonly property bool vimJk: pref("vimJk", true)
  readonly property bool vimNative: pref("vimNative", true)        // Files and other native apps (compositor/vim.lua reads the file)

  // The dock along the bottom. Pinned apps: ~/.config/vibeos/dock.json, else layouts/dock.json.
  readonly property bool dock: pref("dock", true)
  readonly property bool dockHide: pref("dockHide", true)           // slides away; the bottom edge brings it back
  readonly property int dockIcon: pref("dockIcon", 40)
  readonly property real dockMagnify: pref("dockMagnify", 1.5)      // 1: no magnification

  // Push the pointer into a corner: "overview" (Mission Control), "center"
  // (Notification Center), or "" for nothing.
  readonly property var hotCorners: pref("hotCorners", { topLeft: "", topRight: "", bottomLeft: "overview", bottomRight: "center" })

  // Lock the screen after this many idle minutes (0: never).
  readonly property int idleLockMinutes: pref("idleLockMinutes", 0)
}
