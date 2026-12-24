pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs

// The shell's view of the vibeOS bus (bus/vibeos-bus, INTEROP.md v0).
// The bus replays current announces and records on connect, so a reload
// loses nothing. Views read `surfaces`, `records` and `focused`; they act
// with invoke(). Unknown message types are ignored, per the contract.
Singleton {
  id: root
  readonly property int version: 0
  readonly property string path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/vibeos/bus.sock"

  property var surfaces: ({})     // id -> announce
  property var records: ({})      // id -> record payload
  property var lastResult: null
  signal evalResult(var m)        // the answer to an `eval` this shell sent (match on req)
  readonly property bool connected: sock.connected

  // The focused surface's announce merged with its record, or null. The
  // compositor decides: the surface of the active window's app whose title
  // that window shows (Chrome: "<page> - Google Chrome"). A page's own focus
  // flag only breaks ties: it goes false whenever a shell surface (the wheel,
  // Spotlight) takes the keyboard, and Electron's is unreliable.
  readonly property var focused: {
    const t = ToplevelManager.activeToplevel;
    const mine = Object.keys(surfaces).filter(id => ownsActiveWindow(surfaces[id]));
    const titled = mine.filter(id => records[id] && records[id].title && t && t.title.startsWith(records[id].title));
    const id = titled.find(id => surfaces[id].focused) || titled[0]
            || mine.find(id => surfaces[id].focused) || (mine.length === 1 ? mine[0] : null);
    return id ? Object.assign({ record: records[id] || null }, surfaces[id]) : null;
  }
  function ownsActiveWindow(s): bool {
    const t = ToplevelManager.activeToplevel;
    if (!t || !s.surface) return false;
    if (s.surface.startsWith("web:")) return /chrome|chromium/i.test(t.appId);
    if (s.surface.startsWith("app:")) {
      const e = Apps.entry(t.appId);
      return (e && e.id === s.surface.slice(4)) || t.appId === s.surface.slice(4);
    }
    // A tmux session: apps/vibeos-tmux knows whether its terminal is in front.
    if (s.surface.startsWith("tmux:")) return !!s.focused;
    return false;
  }

  function invoke(id: string, action: string): void {
    send({ v: version, type: "invoke", id: id, action: action, args: {} });
  }
  function send(msg): void {
    if (!sock.connected) { console.warn("bus: not connected, dropped", msg.type); return; }
    sock.write(JSON.stringify(msg) + "\n");
    sock.flush();
  }

  function receive(line: string): void {
    let m;
    try { m = JSON.parse(line); } catch (e) { return; }
    if (typeof m !== "object" || m === null || typeof m.id !== "string") return;
    if (m.type === "announce") {
      surfaces = Object.assign({}, surfaces, { [m.id]: m });
    } else if (m.type === "record") {
      records = Object.assign({}, records, { [m.id]: m.record });
    } else if (m.type === "gone") {
      const s = Object.assign({}, surfaces); delete s[m.id]; surfaces = s;
      const r = Object.assign({}, records); delete r[m.id]; records = r;
    } else if (m.type === "result") {
      lastResult = m;
    } else if (m.type === "eval-result") {
      evalResult(m);
    }
  }

  Socket {
    id: sock
    path: root.path
    connected: true
    parser: SplitParser { onRead: line => root.receive(line) }
    onConnectedChanged: {
      if (!connected) { root.surfaces = {}; root.records = {}; retry.start(); }
    }
    onError: retry.start()
  }
  // The bus may start after the shell, or restart: keep trying.
  Timer { id: retry; interval: 1000; onTriggered: if (!sock.connected) sock.connected = true }

  IpcHandler {
    target: "bus"
    function state(): string { return JSON.stringify({ connected: root.connected, surfaces: root.surfaces, records: root.records }); }
    function focused(): string { return JSON.stringify(root.focused); }
    function invoke(id: string, action: string): void { root.invoke(id, action); }
  }
}
