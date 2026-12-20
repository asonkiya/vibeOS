import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import qs

// Mission Control (Super+Up): desktops along the top, the current desktop's
// windows below as live thumbnails. Click a window (or arrows + Return) to go
// to it; click a desktop to switch; Escape or a click on empty space closes.
// Hyprland-specific (workspaces, window capture through toplevel export).
LazyLoader {
  active: OverviewState.open

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-overview"
    color: Qt.rgba(0, 0, 0, 0.30)

    readonly property var ws: Hyprland.focusedWorkspace
    readonly property var workspaces: Hyprland.workspaces.values.filter(w => w.id > 0).sort((a, b) => a.id - b.id)
    readonly property var windows: Hyprland.toplevels.values.filter(t => t.workspace && ws && t.workspace.id === ws.id && t.wayland)
    property int selected: -1

    function sizeOf(t) {
      const o = t.lastIpcObject || {};
      return o.size && o.size[0] > 0 ? o.size : [800, 500];
    }
    function go(t) { OverviewState.open = false; if (t && t.wayland) t.wayland.activate(); }

    // The grid: the column count that lets thumbnails be biggest.
    readonly property real gap: 28
    readonly property real areaW: width - 120
    readonly property real areaH: height - strip.height - 110
    readonly property int cols: {
      const n = windows.length;
      let best = 1, bestScale = 0;
      for (let c = 1; c <= Math.max(1, n); c++) {
        const r = Math.ceil(n / c);
        const cw = (areaW - gap * (c - 1)) / c, ch = (areaH - gap * (r - 1)) / r - 24;
        const s = Math.min(...windows.map(t => Math.min(cw / sizeOf(t)[0], ch / sizeOf(t)[1])), 1);
        if (s > bestScale) { bestScale = s; best = c; }
      }
      return best;
    }
    readonly property int rows: Math.max(1, Math.ceil(windows.length / cols))
    readonly property real cellW: (areaW - gap * (cols - 1)) / cols
    readonly property real cellH: (areaH - gap * (rows - 1)) / rows

    MouseArea { anchors.fill: parent; onClicked: OverviewState.open = false }

    Item {
      anchors.fill: parent
      focus: true
      Keys.onPressed: e => {
        const n = win.windows.length;
        if (e.key === Qt.Key_Escape) OverviewState.open = false;
        else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) win.selected = (win.selected + 1) % Math.max(n, 1);
        else if (e.key === Qt.Key_Left) win.selected = (win.selected - 1 + n) % Math.max(n, 1);
        else if (e.key === Qt.Key_Down) win.selected = Math.min(n - 1, win.selected + win.cols);
        else if (e.key === Qt.Key_Up) win.selected = Math.max(0, win.selected - win.cols);
        else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && win.selected >= 0) win.go(win.windows[win.selected]);
        else return;
        e.accepted = true;
      }
    }

    // Desktops.
    Row {
      id: strip
      anchors { top: parent.top; topMargin: Theme.barHeight + 14; horizontalCenter: parent.horizontalCenter }
      spacing: 14
      height: 86
      Repeater {
        model: win.workspaces
        Column {
          required property var modelData
          spacing: 5
          Rectangle {
            width: 132; height: 74; radius: 8
            color: Qt.alpha(Theme.base, 0.7)
            border { color: modelData.focused ? Theme.accent : dh.hovered ? Qt.alpha(Theme.text, 0.4) : Qt.alpha(Theme.text, 0.12)
                     width: modelData.focused ? 2 : 1 }
            HoverHandler { id: dh }
            TapHandler { onTapped: modelData.activate() }
            // The apps on that desktop, as icons.
            Flow {
              anchors { fill: parent; margins: 10 }
              spacing: 4
              Repeater {
                model: modelData.toplevels.values.slice(0, 8)
                IconImage {
                  required property var modelData
                  implicitSize: 20
                  readonly property var entry: DesktopEntries.heuristicLookup((modelData.lastIpcObject || {}).class || "")
                  source: entry ? Quickshell.iconPath(entry.icon, true) : ""
                }
              }
            }
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: `Desktop ${modelData.name}`
            color: modelData.focused ? Theme.text : Theme.subtext
            font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: modelData.focused ? Font.DemiBold : Font.Normal }
          }
        }
      }
      // A new desktop: the first unused number.
      Rectangle {
        width: 44; height: 74; radius: 8
        color: ah.hovered ? Qt.alpha(Theme.text, 0.18) : Qt.alpha(Theme.text, 0.08)
        Text { anchors.centerIn: parent; text: "+"; color: Theme.text; font { family: Theme.uiFont; pixelSize: 24 } }
        HoverHandler { id: ah }
        TapHandler {
          onTapped: {
            const used = win.workspaces.map(w => w.id);
            let id = 1; while (used.includes(id)) id++;
            Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`);
          }
        }
      }
    }

    // Windows.
    Repeater {
      model: win.windows
      Item {
        id: cell
        required property var modelData
        required property int index
        readonly property int col: index % win.cols
        readonly property int row: Math.floor(index / win.cols)
        readonly property var sz: win.sizeOf(modelData)
        readonly property real s: Math.min((win.cellW) / sz[0], (win.cellH - 24) / sz[1], 1)
        readonly property bool hot: hov.hovered || win.selected === index
        width: sz[0] * s; height: sz[1] * s + 24
        x: 60 + col * (win.cellW + win.gap) + (win.cellW - width) / 2
        y: strip.y + strip.height + 50 + row * (win.cellH + win.gap) + (win.cellH - height) / 2
        scale: shown ? (hot ? 1.03 : 1) : 0.9
        opacity: shown ? 1 : 0
        property bool shown: false
        Component.onCompleted: shown = true
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180 } }
        HoverHandler { id: hov; onHoveredChanged: if (hovered) win.selected = cell.index }
        TapHandler { onTapped: win.go(cell.modelData) }

        ClippingRectangle {
          width: parent.width; height: parent.height - 24
          radius: 10
          color: Qt.alpha(Theme.surface, 0.8)
          border { color: cell.hot ? Theme.accent : Qt.alpha(Theme.text, 0.12); width: cell.hot ? 2 : 1 }
          ScreencopyView {
            anchors.fill: parent
            captureSource: cell.modelData.wayland
            live: true
          }
        }
        Text {
          anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
          width: Math.min(implicitWidth, parent.width)
          elide: Text.ElideRight
          text: cell.modelData.title
          color: cell.hot ? Theme.text : Theme.subtext
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
        }
      }
    }

    Text {
      visible: win.windows.length === 0
      anchors.centerIn: parent
      text: "No windows on this desktop"
      color: Theme.subtext
      font { family: Theme.uiFont; pixelSize: Theme.fontSize + 2 }
    }
  }
}
