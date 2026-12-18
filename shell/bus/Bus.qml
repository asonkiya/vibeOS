pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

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
  readonly property bool connected: sock.connected

  // The focused surface's announce merged with its record, or null.
  readonly property var focused: {
    const ids = Object.keys(surfaces).filter(id => surfaces[id].focused);
    const id = ids.length ? ids[ids.length - 1] : null;
    return id ? Object.assign({ record: records[id] || null }, surfaces[id]) : null;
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
    function invoke(id: string, action: string): void { root.invoke(id, action); }
  }
}
