import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import Quickshell.Io
import qs
import qs.system
import qs.compositor
import qs.vibe

// A macOS-style dock: the apps pinned in dock.json (desktop file ids; edit it
// or use Keep in Dock), then any other running app. Right-click for a menu. A dot marks running apps; clicking one focuses its window (cycling if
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
    exclusiveZone: Config.dockHide ? 0 : shelf.height + Theme.dockGap
    WlrLayershell.namespace: "vibeos-dock"
    color: "transparent"
    // Clicks reach the shelf and, while magnified, the icons above it.
    mask: Region { item: hit }
    Item {
      id: hit
      anchors { bottom: parent.bottom; horizontalCenter: shelf.horizontalCenter }
      width: shelf.width
      height: win.shown ? shelf.height + Theme.dockGap + (win.hoverPos >= 0 ? Theme.dockIcon * (Theme.dockMagnify - 1) + 4 : 0) : 3
      HoverHandler { id: sense; onHoveredChanged: if (hovered) { win.revealed = true; hideLater.stop(); } else hideLater.restart() }
    }
    // Config.dockHide: out of sight below the edge until the pointer is at
    // the bottom of the screen over where it sits, and again once it leaves.
    property bool revealed: false
    readonly property bool shown: !Config.dockHide || revealed
    Timer { id: hideLater; interval: 450; onTriggered: if (sense.hovered || ctx.open) restart(); else win.revealed = false }

    // The owner's pins (~/.config/vibeos/dock.json, written by Keep in Dock),
    // else the repo's default set next to this file.
    FileView { id: dockFile; path: Config.dir + "/dock.json"; blockLoading: true; watchChanges: true; printErrors: false
               onFileChanged: reload() }
    FileView { id: dockDefault; path: Qt.resolvedUrl("dock.json"); blockLoading: true; watchChanges: true; onFileChanged: reload() }
    readonly property var pinnedIds: {
      for (const f of [dockFile, dockDefault]) {
        try { return JSON.parse(f.text()).pinned || []; } catch (e) {}
      }
      return [];
    }
    function setPinned(ids) { dockFile.setText(JSON.stringify({ pinned: ids }, null, 2) + "\n"); }

    readonly property var toplevels: ToplevelManager.toplevels.values
    function key(s) { return (s || "").toLowerCase(); }
    function windowsOf(it) {
      return toplevels.filter(t => key(t.appId) === it.id
                                || (it.entry && key(t.appId) === key(it.entry.startupClass))
                                || (it.entry && (Apps.entry(t.appId) || {}).id === it.entry.id));
    }
    readonly property var items: {
      // byId/heuristicLookup don't notify; depending on the list re-runs this
      // once the scan finishes (at login the dock is built before it does).
      DesktopEntries.applications.values;
      const pinned = pinnedIds.map(id => ({ id: key(id), desktopId: id, entry: DesktopEntries.byId(id), extra: false, section: "pinned" }))
                                    .filter(it => it.entry);
      const extra = [];
      for (const t of toplevels) {
        const e = Apps.entry(t.appId);
        const it = { id: key(t.appId), desktopId: e ? e.id : t.appId, entry: e, extra: true, section: "running" };
        if (!it.id || [...pinned, ...extra].some(p => windowsOf(p).includes(t))) continue;
        extra.push(it);
      }
      // Minimized windows, one icon each, at the end (like macOS's right side).
      const mins = Compositor.minimized.map(m => ({ id: "min:" + m.address, minimized: m, extra: true, section: "minimized",
                                                    entry: Apps.entry(m.appId) }));
      return [...pinned, ...extra, ...mins];
    }
    onItemsChanged: Health.report("dockItems", items.length)
    Component.onCompleted: { Health.report("dockItems", items.length); PickState.register("vibeos-dock", this); }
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

    // The right-click menu for an icon: its windows, then actions.
    function menuFor(it) {
      if (it.minimized) return [{ label: `Show “${it.minimized.title}”`, action: () => Compositor.unminimize(it.minimized.address) }];
      const ws = windowsOf(it), out = [];
      for (const t of ws) out.push({ label: t.title || it.id, action: () => t.activate() });
      if (ws.length) out.push({ separator: true });
      if (it.entry) out.push({ label: "New Window", action: () => it.entry.execute() });
      out.push(it.extra ? { label: "Keep in Dock", action: () => setPinned([...pinnedIds, it.desktopId]) }
                        : { label: "Remove from Dock", action: () => setPinned(pinnedIds.filter(p => key(p) !== it.id)) });
      if (ws.length) {
        out.push({ separator: true });
        if (Compositor.onScreen(ws).length)
          out.push({ label: "Hide", action: () => Compositor.hideApp(ws[0].appId) });
        out.push({ label: ws.length > 1 ? `Quit (${ws.length} windows)` : "Quit", action: () => ws.forEach(t => t.close()) });
      }
      return out;
    }
    Menu { id: ctx; above: true }

    // Apps starting up: their icons bounce until a window shows (or 8 s pass).
    property var launching: ({})
    function open(it) {
      if (it.minimized) { Compositor.unminimize(it.minimized.address); return; }
      const ws = windowsOf(it);
      if (!ws.length) {
        if (!it.entry) return;
        launching = Object.assign({}, launching, { [it.id]: Date.now() });
        it.entry.execute();
        return;
      }
      // Like the macOS dock: a hidden app comes back whole; an app in the
      // background comes forward with all its windows; the app in front
      // steps to its next window.
      const vis = Compositor.onScreen(ws);
      if (!vis.length) { Compositor.minimized.filter(m => ws.includes(m.toplevel)).forEach(m => Compositor.unminimize(m.address)); return; }
      const i = vis.findIndex(t => t.activated);
      if (i < 0) Compositor.raise(vis); else vis[(i + 1) % vis.length].activate();
    }

    Rectangle {
      id: shelf
      anchors { bottom: parent.bottom; bottomMargin: Theme.dockGap; horizontalCenter: parent.horizontalCenter }
      width: row.width + 2 * Theme.dockPad
      height: Theme.dockIcon + 2 * Theme.dockPad
      radius: Theme.dockIcon / 2.2
      // The icons stand on the wallpaper's timber deck: no pill behind them.
      color: "transparent"
      transform: Translate { y: win.shown ? 0 : shelf.height + Theme.dockGap + 12
                             Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } }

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
            readonly property int running: modelData.minimized ? 0 : win.windowsOf(modelData).length
            // Magnified icons take more room, pushing their neighbours aside.
            readonly property real zoom: win.zoomAt(index)
            width: Theme.dockIcon * zoom
            height: Theme.dockIcon
            Behavior on width { enabled: win.hoverPos < 0; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            // A thin divider where a section starts (running apps, minimized windows).
            Rectangle {
              visible: cell.index > 0 && win.items[cell.index - 1].section !== cell.modelData.section
              x: -Theme.dockPad / 2 - 1; width: 1; height: parent.height * 0.8
              anchors.verticalCenter: parent.verticalCenter
              color: Qt.alpha(Theme.text, 0.2)
            }

            readonly property bool bouncing: !!win.launching[modelData.id] && running === 0
            onRunningChanged: if (running > 0 && win.launching[modelData.id]) {
              const l = Object.assign({}, win.launching); delete l[modelData.id]; win.launching = l;
            }
            Timer { running: cell.bouncing; interval: 8000
                    onTriggered: { const l = Object.assign({}, win.launching); delete l[cell.modelData.id]; win.launching = l; } }

            Item {
              anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
              width: parent.width; height: width
              transform: Translate { id: hop }
              SequentialAnimation {
                running: cell.bouncing; loops: Animation.Infinite
                onRunningChanged: if (!running) hop.y = 0
                NumberAnimation { target: hop; property: "y"; to: -Theme.dockIcon * 0.45; duration: 280; easing.type: Easing.OutQuad }
                NumberAnimation { target: hop; property: "y"; to: 0; duration: 280; easing.type: Easing.InQuad }
                PauseAnimation { duration: 120 }
              }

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
              color: Qt.alpha(Theme.base, 0.96)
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
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              onClicked: m => {
                if (m.button === Qt.RightButton) { ctx.items = win.menuFor(cell.modelData); ctx.anchorItem = cell; ctx.open = true; }
                else win.open(cell.modelData);
              }
            }
          }
        }
      }
    }
  }
}
