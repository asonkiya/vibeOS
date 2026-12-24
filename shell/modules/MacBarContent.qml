import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import qs.launcher
import qs.vibe
import qs.notify
import qs.control
import qs.system
import qs.compositor
import qs.overview
import qs.bus
import qs.wheel
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire

// The bar as a macOS-style menu bar (Config.look "mac"): the ✦ system menu
// and the focused app's name on the left; agent status,
// page actions, search and the clock on the right.
Item {
  id: bar
  implicitHeight: Theme.barHeight

  function appMenuItems() {
    const t = active;
    if (!t) return [{ label: "Mission Control", shortcut: "Super ↑", action: () => OverviewState.open = true }];
    const e = Apps.entry(t.appId);
    const same = ToplevelManager.toplevels.values.filter(w => w.appId === t.appId);
    // The focused page or app's own actions (mods/ adapters), like a macOS app menu.
    const f = Bus.focused;
    const acts = f ? Kinds.shown(f.kind, f.actions) : [];
    const own = acts.length ? [...acts.map(a => {
      const l = Kinds.action(f.kind, a).label;
      return { label: l.charAt(0).toUpperCase() + l.slice(1), action: () => Bus.invoke(f.id, a) };
    }), { separator: true }] : [];
    return [
      ...own,
      { label: "New Window", enabled: !!e, action: () => e.execute() },
      { separator: true },
      { label: "Tile Left", shortcut: "Super Ctrl ←", action: () => Snap.snap("left") },
      { label: "Tile Right", shortcut: "Super Ctrl →", action: () => Snap.snap("right") },
      { label: "Fill", shortcut: "Super Ctrl F", action: () => Snap.snap("fill") },
      { label: "Center", shortcut: "Super Ctrl C", action: () => Snap.snap("center") },
      { label: "Restore Size", shortcut: "Super Ctrl R", action: () => Snap.snap("restore") },
      { separator: true },
      { label: "Mission Control", shortcut: "Super ↑", action: () => OverviewState.open = true },
      { separator: true },
      { label: `Hide ${appName}`, shortcut: "Super Alt H", action: () => Compositor.hideApp("") },
      { label: "Next Window", shortcut: "Super `", enabled: same.length > 1, action: () => Compositor.cycleApp() },
      { separator: true },
      { label: "Close Window", shortcut: "Super Shift W", action: () => t.close() },
      { label: `Quit ${appName}` + (same.length > 1 ? ` (${same.length} windows)` : ""), shortcut: "Super Q", action: () => same.forEach(w => w.close()) },
    ];
  }

  readonly property var active: ToplevelManager.activeToplevel
  readonly property string appName: {
    if (!active) return "Desktop";
    const e = Apps.entry(active.appId);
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
      color: menu.containsMouse || SystemState.menuOpen ? Qt.alpha(Theme.text, 0.12) : "transparent"
      Text {
        anchors.centerIn: parent
        text: "✦"
        color: AgentState.running ? Theme.accent : Theme.text
        font { family: Theme.uiFont; pixelSize: Theme.fontSize + 3 }
      }
      MouseArea { id: menu; anchors.fill: parent; hoverEnabled: true; onClicked: SystemState.menuOpen = !SystemState.menuOpen }
    }
    // The focused app's name; click for its menu (windows, tiling, quit).
    Rectangle {
      id: appButton
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: appLabel.implicitWidth + 14; implicitHeight: 22; radius: 5
      color: appHit.containsMouse || appMenu.open ? Qt.alpha(Theme.text, 0.12) : "transparent"
      BarText { id: appLabel; anchors.centerIn: parent; text: bar.appName; font.weight: Font.Bold }
      MouseArea {
        id: appHit; anchors.fill: parent; hoverEnabled: true
        onClicked: { appMenu.items = bar.appMenuItems(); appMenu.open = !appMenu.open; }
      }
      Menu { id: appMenu; anchorItem: appButton }
    }
  }

  Row {
    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
    spacing: 10
    AgentIndicator { quiet: true; anchors.verticalCenter: parent.verticalCenter }
    AgentDesk { anchors.verticalCenter: parent.verticalCenter }
    // The wheel's mode, when it isn't the everyday one (desk shows it in SwiftBar).
    BarText {
      visible: WheelState.mode !== "normal"
      text: WheelState.mode.charAt(0).toUpperCase() + WheelState.mode.slice(1)
      color: WheelTheme.accent
      font.weight: Font.Medium
      MouseArea { anchors.fill: parent; onClicked: WheelState.setMode("normal") }
    }
    Tray { anchors.verticalCenter: parent.verticalCenter }
    // The microphone is being recorded (any app capturing audio): an orange dot, as on macOS.
    Rectangle {
      readonly property var capturing: Pipewire.nodes.values.filter(n => n.isStream && !n.isSink && n.audio
                                         && (n.properties["media.class"] || "").startsWith("Stream/Input"))
      visible: capturing.length > 0
      anchors.verticalCenter: parent.verticalCenter
      width: 7; height: 7; radius: 3.5
      color: "#ff9f0a"
    }
    // Battery, when there is one: a level glyph (a bolt while charging) and percent.
    BarText {
      readonly property var b: UPower.displayDevice
      readonly property real pct: b ? (b.percentage <= 1 ? b.percentage * 100 : b.percentage) : 0
      visible: !!b && b.isPresent
      text: `${Math.round(pct)}%`
      font.weight: Font.Normal
      Row {
        anchors { left: parent.right; leftMargin: 5; verticalCenter: parent.verticalCenter }
        spacing: 3
        Glyph {
          glyph: ["\uf244", "\uf243", "\uf242", "\uf241", "\uf240"][Math.min(4, Math.floor(parent.parent.pct / 20))]
          size: Theme.fontSize + 1
        }
        Glyph {
          anchors.verticalCenter: parent.verticalCenter
          visible: !!parent.parent.b && parent.parent.b.state === UPowerDeviceState.Charging
          glyph: "\uf0e7"     // bolt
          size: Theme.fontSize - 3
        }
      }
    }
    Item { width: 30; height: 1 }
    BarIcon { glyph: "\uf1de"; onClicked: ControlState.open = !ControlState.open }   // sliders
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
