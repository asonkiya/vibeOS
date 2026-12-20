import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import qs.launcher
import qs.vibe
import qs.notify

// The bar as a macOS-style menu bar (Config.look "mac"): a menu glyph that
// opens the vibe HUD and the focused app's name on the left; agent status,
// page actions, search and the clock on the right.
Item {
  implicitHeight: Theme.barHeight

  readonly property var active: ToplevelManager.activeToplevel
  readonly property string appName: {
    if (!active) return "Desktop";
    const e = DesktopEntries.heuristicLookup(active.appId);
    return e ? e.name : active.appId;
  }

  component BarText: Text {
    anchors.verticalCenter: parent.verticalCenter
    color: Theme.text
    font { family: Theme.uiFont; pixelSize: Theme.fontSize; weight: Font.Medium }
  }
  // A Font Awesome glyph that opens something, with a hover highlight.
  component BarIcon: Rectangle {
    id: bi
    property string glyph
    signal clicked()
    anchors.verticalCenter: parent.verticalCenter
    implicitWidth: 28; implicitHeight: 22; radius: 5
    color: hit.containsMouse ? Qt.alpha(Theme.text, 0.12) : "transparent"
    Text {
      anchors.centerIn: parent
      text: bi.glyph
      color: Theme.text
      font { family: "Font Awesome 7 Free"; styleName: "Solid"; pixelSize: Theme.fontSize - 1 }
    }
    MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: bi.clicked() }
  }

  Row {
    anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
    spacing: 14
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: 30; implicitHeight: 22; radius: 5
      color: menu.containsMouse || AgentState.open ? Qt.alpha(Theme.text, 0.12) : "transparent"
      Text {
        anchors.centerIn: parent
        text: "✦"
        color: AgentState.running ? Theme.accent : Theme.text
        font { family: Theme.uiFont; pixelSize: Theme.fontSize + 3 }
      }
      MouseArea { id: menu; anchors.fill: parent; hoverEnabled: true; onClicked: AgentState.toggle() }
    }
    BarText { text: parent.parent.appName; font.weight: Font.Bold }
    SurfaceWidget { anchors.verticalCenter: parent.verticalCenter }
  }

  Row {
    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
    spacing: 10
    AgentIndicator { quiet: true; anchors.verticalCenter: parent.verticalCenter }
    BarIcon { glyph: ""; onClicked: LauncherState.toggle() }     // magnifying glass
    // The clock opens the Notification Center; a dot while Do Not Disturb is on.
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: clockText.implicitWidth + 14; implicitHeight: 22; radius: 5
      color: clockHit.containsMouse || Notifications.centerOpen ? Qt.alpha(Theme.text, 0.12) : "transparent"
      BarText {
        id: clockText
        anchors.centerIn: parent
        SystemClock { id: clock; precision: SystemClock.Minutes }
        text: (Notifications.dnd ? "◐  " : "") + Qt.formatDateTime(clock.date, "ddd d MMM  HH:mm")
      }
      MouseArea { id: clockHit; anchors.fill: parent; hoverEnabled: true; onClicked: Notifications.centerOpen = !Notifications.centerOpen }
    }
  }
}
