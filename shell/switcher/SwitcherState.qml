pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs

// The app switcher (Super+Tab), macOS-style: apps in most-recently-used order,
// the previous one selected first. A quick tap flips straight back to it; held,
// the switcher shows after Theme.switcherDelayMs and Tab/Shift+Tab move.
// Releasing Super commits, Super+Escape cancels. The compositor tracks the
// gesture (compositor/hyprland.lua) and sends its number and step count with
// every call, so calls arriving out of order still end right. The panel never
// takes the keyboard.
Singleton {
  id: root

  // Toplevels, most recently focused first.
  property var mru: []
  readonly property var active: ToplevelManager.activeToplevel
  onActiveChanged: if (active) mru = [active, ...mru.filter(t => t !== active)]
  Connections {
    target: ToplevelManager.toplevels
    function onValuesChanged() {
      const live = ToplevelManager.toplevels.values;
      mru = [...mru.filter(t => live.includes(t)), ...live.filter(t => !mru.includes(t))];
    }
  }
  Component.onCompleted: mru = [...(active ? [active] : []), ...ToplevelManager.toplevels.values.filter(t => t !== active)]

  // One entry per app, in the order of its most recent window.
  readonly property var apps: {
    const seen = {}, out = [];
    for (const t of mru) {
      const id = (t.appId || "?").toLowerCase();
      if (seen[id]) { seen[id].windows.push(t); continue; }
      seen[id] = { id: id, entry: DesktopEntries.heuristicLookup(t.appId), windows: [t] };
      out.push(seen[id]);
    }
    return out;
  }

  property bool open: false           // a gesture is under way
  property bool shown: false          // the panel is visible
  property int index: 0
  property int gesture: 0             // the compositor's gesture number
  property int done: 0                // the last gesture committed or cancelled

  function wrap(steps: int): int { return ((steps % apps.length) + apps.length) % apps.length; }
  // Super+Tab pressed again (or first): select `steps` apps along.
  function show(g: int, steps: int): void {
    if (g <= done || !apps.length) return;
    if (!open) { open = true; gesture = g; reveal.restart(); }
    index = wrap(steps);
  }
  // Super went up: switch to the app `steps` along, whether or not the panel showed.
  function commit(g: int, steps: int): void {
    if (g <= done) return;
    done = g;
    const app = apps.length ? apps[wrap(steps)] : null;
    close();
    if (app) app.windows[0].activate();
  }
  function cancel(g: int): void { if (g > done) { done = g; close(); } }
  function pick(i: int): void { done = gesture; const app = apps[i]; close(); if (app) app.windows[0].activate(); }
  function close(): void { open = false; shown = false; reveal.stop(); }
  Timer { id: reveal; interval: Theme.switcherDelayMs; onTriggered: if (root.open) root.shown = true }

  IpcHandler {
    target: "switcher"
    function step(gesture: int, steps: int): void { root.show(gesture, steps); }
    function commit(gesture: int, steps: int): void { root.commit(gesture, steps); }
    function cancel(gesture: int): void { root.cancel(gesture); }
    function state(): string {
      return JSON.stringify({ open: root.open, shown: root.shown, index: root.index,
                              apps: root.apps.map(a => a.id) });
    }
  }
}
