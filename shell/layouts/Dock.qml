import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import qs

// A macOS-style dock: the apps in Config.dockApps, then any other running
// app. A dot marks running apps; clicking one focuses its window (cycling if
// it has several), or starts it. Windows come from wlr-foreign-toplevel, so
// this works on any compositor that offers it (Hyprland, Sway, niri).
Variants {
  model: Config.dock ? Quickshell.screens : []

  PanelWindow {
    id: win
    required property var modelData
    screen: modelData
    anchors.bottom: true
    // Room above the shelf for magnified icons and the name tooltip; only
    // the shelf itself takes clicks and reserves space.
    implicitWidth: shelf.width + 80
    implicitHeight: shelf.height + Theme.dockGap + 70
    exclusiveZone: shelf.height + Theme.dockGap
    WlrLayershell.namespace: "vibeos-dock"
    color: "transparent"
    // Clicks reach the shelf and, while magnified, the icons above it.
    mask: Region { item: hit }
    Item {
      id: hit
      anchors { bottom: shelf.bottom; horizontalCenter: shelf.horizontalCenter }
      width: shelf.width; height: shelf.height + (win.hoverPos >= 0 ? Theme.dockIcon * (Theme.dockMagnify - 1) + 4 : 0)
    }

    readonly property var toplevels: ToplevelManager.toplevels.values
    function key(s) { return (s || "").toLowerCase(); }
    function windowsOf(it) {
      return toplevels.filter(t => key(t.appId) === it.id
                                || (it.entry && key(t.appId) === key(it.entry.startupClass)));
    }
    readonly property var items: {
      const pinned = Config.dockApps.map(id => ({ id: key(id), entry: DesktopEntries.byId(id), extra: false }))
                                    .filter(it => it.entry);
      const extra = [];
      for (const t of toplevels) {
        const it = { id: key(t.appId), entry: DesktopEntries.heuristicLookup(t.appId), extra: true };
        if (!it.id || [...pinned, ...extra].some(p => windowsOf(p).includes(t))) continue;
        extra.push(it);
      }
      return [...pinned, ...extra];
    }
    // Where the pointer is, in icon units (2.5 = middle of the third icon); -1 when away.
    // Each icon's magnification falls off smoothly with its distance from it.
    property real hoverPos: -1
    readonly property int hovered: hoverPos < 0 ? -1 : Math.floor(hoverPos)
    function zoomAt(i) {
      if (hoverPos < 0) return 1;
      const d = Math.abs(i + 0.5 - hoverPos) / Theme.dockMagnifyReach;
      return 1 + (Theme.dockMagnify - 1) * (d >= 1 ? 0 : (Math.cos(d * Math.PI) + 1) / 2);
    }

    // Leaving one icon for the next passes through the gap between them;
    // only shrink back if the pointer doesn't land on another icon.
    Timer { id: leave; interval: 60; onTriggered: win.hoverPos = -1 }

    function open(it) {
      const ws = windowsOf(it);
      if (!ws.length) { if (it.entry) it.entry.execute(); return; }
      const i = ws.findIndex(t => t.activated);
      ws[(i + 1) % ws.length].activate();
    }

    Rectangle {
      id: shelf
      anchors { bottom: parent.bottom; bottomMargin: Theme.dockGap; horizontalCenter: parent.horizontalCenter }
      width: row.width + 2 * Theme.dockPad
      height: Theme.dockIcon + 2 * Theme.dockPad
      radius: Theme.dockIcon / 2.2
      color: Qt.alpha(Theme.base, 0.40)
      border { color: Qt.alpha(Theme.text, 0.16); width: 1 }

      Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.dockPad

        Repeater {
          model: win.items
          Item {
            id: cell
            required property var modelData
            required property int index
            readonly property int running: win.windowsOf(modelData).length
            // Magnified icons take more room, pushing their neighbours aside.
            readonly property real zoom: win.zoomAt(index)
            width: Theme.dockIcon * zoom
            height: Theme.dockIcon
            Behavior on width { enabled: win.hoverPos < 0; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            // A thin divider before the first running-but-unpinned app.
            Rectangle {
              visible: cell.modelData.extra && cell.index > 0 && !win.items[cell.index - 1].extra
              x: -Theme.dockPad / 2 - 1; width: 1; height: parent.height * 0.8
              anchors.verticalCenter: parent.verticalCenter
              color: Qt.alpha(Theme.text, 0.2)
            }

            Item {
              anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
              width: parent.width; height: width

              IconImage {
                id: icon
                anchors.fill: parent
                source: cell.modelData.entry ? Quickshell.iconPath(cell.modelData.entry.icon, true) : ""
                visible: status === Image.Ready
              }
              // No icon found: a tile with the app's initial.
              Rectangle {
                anchors.fill: parent
                visible: !icon.visible
                radius: width / 4.5
                color: Theme.overlay
                Text {
                  anchors.centerIn: parent
                  text: ((cell.modelData.entry && cell.modelData.entry.name) || cell.modelData.id || "?")[0].toUpperCase()
                  color: Theme.text
                  font { family: Theme.font; pixelSize: parent.height * 0.45; bold: true }
                }
              }
            }

            Rectangle {
              visible: cell.running > 0
              width: 4; height: 4; radius: 2
              anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 3 }
              color: Theme.text
              opacity: 0.8
            }

            // Name above the magnified icon.
            Rectangle {
              visible: tip.containsMouse
              anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: parent.width - parent.height + 10 }
              width: label.implicitWidth + 16; height: label.implicitHeight + 8
              radius: 6
              color: Qt.alpha(Theme.base, 0.9)
              border { color: Qt.alpha(Theme.text, 0.12); width: 1 }
              Text {
                id: label
                anchors.centerIn: parent
                text: cell.modelData.entry ? cell.modelData.entry.name : cell.modelData.id
                color: Theme.text
                font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
              }
            }

            MouseArea {
              id: tip
              anchors { fill: parent; topMargin: -(parent.width - parent.height) }
              hoverEnabled: true
              onPositionChanged: mouse => win.hoverPos = cell.index + mouse.x / width
              onExited: if (win.hovered === cell.index) leave.restart()
              onEntered: leave.stop()
              onClicked: win.open(cell.modelData)
            }
          }
        }
      }
    }
  }
}
