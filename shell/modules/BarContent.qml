import QtQuick
import qs

// What the bar shows, independent of where it is placed. The search pill stays
// centred; implicitWidth is symmetric so a floating bar keeps it centred too.
Item {
  readonly property bool showSearch: Config.launcherMode === "bar"
  readonly property real side: Math.max(left.implicitWidth, right.implicitWidth)
  implicitWidth: showSearch ? 2 * side + search.implicitWidth + 48
                            : left.implicitWidth + right.implicitWidth + 32
  implicitHeight: Theme.barHeight

  Row {
    id: left
    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
    spacing: 16
    Workspaces {}
    SurfaceWidget {}
  }
  SearchPill {
    id: search
    visible: parent.showSearch
    anchors.centerIn: parent
    // Narrow screens: shrink to the room between the two sides.
    width: Math.min(implicitWidth, parent.width - 2 * parent.side - 48)
  }
  Row {
    id: right
    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
    spacing: 12
    AgentIndicator { anchors.verticalCenter: parent.verticalCenter }
    Clock { anchors.verticalCenter: parent.verticalCenter }
  }
}
