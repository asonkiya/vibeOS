pragma Singleton
import Quickshell

// The knobs. Edit and save; the shell reloads.
Singleton {
  // "panel": full-width bar on the top edge, reserves space.
  // "floating": the same content as a pill floating over windows.
  readonly property string barMode: "panel"

  // "bar": search field in the bar, results drop down from it.
  // "spotlight": no field in the bar; the launcher floats mid-screen.
  readonly property string launcherMode: "bar"
}
