pragma Singleton
import Quickshell

// The knobs. Edit and save; the shell reloads.
Singleton {
  // "panel": full-width bar on the top edge, reserves space.
  // "floating": the same content as a pill floating over windows.
  readonly property string barMode: "panel"
}
