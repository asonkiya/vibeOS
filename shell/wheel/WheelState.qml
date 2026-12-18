pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.compositor

// The wheel's state machine, after karabiner-config's HUDController:
//   hidden --open--> pending --(holdMs)--> full --press--> quiet --close--> hidden
// A press while pending runs the item without the wheel ever showing.
// Data: wheel.json, shaped like karabiner-config's sublayers.json
//   { mode: { layer: { title, items: [{ key, code, label, group?, <one effect> }] } } }
// Effects: run (shell), workspace (name), compositor (Compositor.command verb).
Singleton {
  id: root

  property string state: "hidden"     // hidden | pending | full | quiet
  property string mode: "normal"
  property string layer: "_top"
  property string litCode: ""
  property bool held: false           // a modifier was down at the last press: stay open

  readonly property var data: {
    try { return JSON.parse(file.text()); }
    catch (e) { console.warn("wheel.json:", e); return {}; }
  }
  readonly property var menu: (data[mode] || {})[layer] || { title: layer, items: [] }
  readonly property var items: menu.items

  FileView { id: file; path: Qt.resolvedUrl("wheel.json"); blockLoading: true; watchChanges: true; onFileChanged: reload() }

  function open(l: string): void {
    layer = l || "_top"; litCode = "";
    state = "pending"; hold.restart();
  }
  function close(): void { hold.stop(); state = "hidden"; litCode = ""; }

  // A key went down on the wheel (or a binding reported one over IPC).
  function press(code: string, modifierHeld: bool): void {
    if (state === "hidden") return;
    const it = items.find(i => i.code === code);
    if (!it) return;
    if (it.group) { open(it.code); state = "full"; hold.stop(); return; }
    run(it);
    held = modifierHeld;
    litCode = code;
    if (state === "pending" && !held) { close(); return; }
    state = "quiet";
    if (!held) after.restart();
  }

  function run(it): void {
    const shell = Quickshell.shellDir;
    if (it.run) Quickshell.execDetached({ command: ["sh", "-c", it.run], environment: { VIBEOS_SHELL: shell } });
    else if (it.workspace) Compositor.focusWorkspace(it.workspace);
    else if (it.compositor) Compositor.command(it.compositor);
  }

  Timer { id: hold; interval: WheelTheme.holdMs; onTriggered: if (root.state === "pending") root.state = "full" }
  // Tapped (no modifier held): flash the lit wedge, then go.
  Timer { id: after; interval: WheelTheme.litMs + WheelTheme.quietMs; onTriggered: root.close() }

  IpcHandler {
    target: "wheel"
    function open(layer: string): void { root.open(layer); }
    function press(code: string): void { root.press(code, true); }
    function close(): void { root.close(); }
    function setMode(mode: string): void { root.mode = mode; }
    function state(): string { return `${root.state} ${root.mode}/${root.layer}`; }
  }
}
