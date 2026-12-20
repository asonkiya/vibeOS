import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs
import qs.overview
import qs.notify

// Hot corners on the main screen: push the pointer into a corner to trigger
// something. Config.hotCorners maps topLeft/topRight/bottomLeft/bottomRight
// to "overview" (Mission Control), "center" (Notification Center) or "" (off).
Variants {
  model: Object.keys(Config.hotCorners).filter(k => Config.hotCorners[k])

  PanelWindow {
    id: corner
    required property string modelData
    screen: Quickshell.screens[0]
    anchors {
      top: modelData.startsWith("top"); bottom: modelData.startsWith("bottom")
      left: modelData.endsWith("Left"); right: modelData.endsWith("Right")
    }
    implicitWidth: 2; implicitHeight: 2
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vibeos-hotcorner"
    color: "transparent"

    // Corners open things (a second trigger must not close what the first opened).
    function run(what) {
      if (what === "overview") OverviewState.open = true;
      else if (what === "center") Notifications.centerOpen = true;
    }
    // Fire once per visit, after a short dwell so passing through doesn't.
    HoverHandler { onHoveredChanged: hovered ? dwell.restart() : dwell.stop() }
    Timer { id: dwell; interval: Theme.hotCornerMs; onTriggered: corner.run(Config.hotCorners[corner.modelData]) }
  }
}
