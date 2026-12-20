pragma Singleton
import Quickshell

// The knobs. Edit and save; the shell reloads.
Singleton {
  // "mac": a macOS-style menu bar (app name, search icon) and Spotlight-style
  // search. "vibe": workspace pills and a search field in the bar.
  readonly property string look: "mac"

  // "panel": full-width bar on the top edge, reserves space.
  // "floating": the same content as a pill floating over windows.
  readonly property string barMode: "panel"

  // "bar": search field in the bar, results drop down from it.
  // "spotlight": no field in the bar; the launcher floats mid-screen.
  readonly property string launcherMode: look === "mac" ? "spotlight" : "bar"

  // The desktop behind the windows: an image path (empty: a theme gradient).
  readonly property string wallpaper: "/usr/share/omarchy/themes/catppuccin/backgrounds/2-waves.webp"

  // The dock along the bottom. Its pinned apps are in layouts/dock.json.
  readonly property bool dock: true

  // Push the pointer into a corner: "overview" (Mission Control), "center"
  // (Notification Center), or "" for nothing.
  readonly property var hotCorners: ({ topLeft: "", topRight: "", bottomLeft: "overview", bottomRight: "center" })
}
