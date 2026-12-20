pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs

// Window tiling, macOS Sequoia-style: put the focused window in a half, a
// quarter, fill the screen, centre it, or restore where it was. Hyprland-only
// (it reads geometry from hyprctl); a new compositor needs its own version.
// Areas: left right top bottom (halves), tl tr bl br (quarters), fill, center, restore.
Singleton {
  id: root
  property var saved: ({})       // window address -> { at, size } before the first snap

  function snap(where: string): void { pending = where; probe.running = true; }
  property string pending: ""

  function place(addr, x, y, w, h) {
    const sel = `window = "address:${addr}"`;
    Hyprland.dispatch(`hl.dsp.window.float({ action = "enable", ${sel} })`);
    Hyprland.dispatch(`hl.dsp.window.resize({ x = ${Math.round(w)}, y = ${Math.round(h)}, ${sel} })`);
    Hyprland.dispatch(`hl.dsp.window.move({ x = ${Math.round(x)}, y = ${Math.round(y)}, ${sel} })`);
  }

  function apply(win, mon) {
    if (!win || !win.address) return;
    const g = Theme.snapGap;
    const r = mon.reserved;                 // [left, top, right, bottom]
    const W = mon.width / mon.scale, H = mon.height / mon.scale;
    const ax = mon.x + r[0] + g, ay = mon.y + r[1] + g;
    const aw = W - r[0] - r[2] - 2 * g, ah = H - r[1] - r[3] - 2 * g;
    const hw = (aw - g) / 2, hh = (ah - g) / 2;
    const rects = {
      left:   [ax, ay, hw, ah],            right:  [ax + hw + g, ay, hw, ah],
      top:    [ax, ay, aw, hh],            bottom: [ax, ay + hh + g, aw, hh],
      tl:     [ax, ay, hw, hh],            tr:     [ax + hw + g, ay, hw, hh],
      bl:     [ax, ay + hh + g, hw, hh],   br:     [ax + hw + g, ay + hh + g, hw, hh],
      fill:   [ax, ay, aw, ah],
      center: [ax + (aw - win.size[0]) / 2, ay + (ah - win.size[1]) / 2, win.size[0], win.size[1]],
    };
    if (root.pending === "restore") {
      const s = saved[win.address];
      if (s) { place(win.address, s.at[0], s.at[1], s.size[0], s.size[1]); delete saved[win.address]; }
      return;
    }
    const rect = rects[root.pending];
    if (!rect) return;
    if (!saved[win.address]) saved[win.address] = { at: win.at, size: win.size };
    place(win.address, ...rect);
  }

  Process {
    id: probe
    command: ["sh", "-c", "printf '{\"win\":%s,\"mons\":%s}' \"$(hyprctl activewindow -j)\" \"$(hyprctl monitors -j)\""]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const o = JSON.parse(text);
          const mon = o.mons.find(m => m.id === o.win.monitor) || o.mons.find(m => m.focused);
          root.apply(o.win, mon);
        } catch (e) { console.warn("snap:", e); }
      }
    }
  }

  IpcHandler {
    target: "windows"
    function snap(where: string): void { root.snap(where); }
  }
}
