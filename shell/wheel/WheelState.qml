pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.compositor
import qs.bus

// The wheel's state machine, after karabiner-config's HUDController:
//   hidden --open--> pending --(holdMs)--> full --press--> quiet --close--> hidden
// A press while pending runs the item without the wheel ever showing.
// Data: wheel.json, shaped like karabiner-config's sublayers.json
//   { mode: { layer: { title, items: [{ key, code, label, group?, <one effect> }] } } }
// Effects: run (shell), workspace (name), compositor (Compositor.command verb),
// invoke (a bus action; items of the _page layer). A group opens `layer` or its code.
Singleton {
  id: root

  // Kept across reloads, so the wheel can be restyled while it is up.
  property alias state: persist.state     // hidden | pending | full | quiet
  property alias mode: persist.mode
  property alias layer: persist.layer
  PersistentProperties {
    id: persist
    reloadableId: "wheelState"
    property string state: "hidden"
    property string mode: "normal"
    property string layer: "_top"
    // A reload mid-hold would strand the wheel invisible: show it.
    onReloaded: if (state === "pending") state = "full"
  }
  property string litCode: ""
  property bool held: false           // a modifier was down at the last press: stay open
  property bool yielding: false       // the wheel lets go of the keyboard (see focusMove)
  property string pendingFocus: ""

  readonly property var data: {
    try { return JSON.parse(file.text()); }
    catch (e) { console.warn("wheel.json:", e); return {}; }
  }
  readonly property var menu: layer === "_page" ? pageMenu
                            : (data[mode] || {})[layer] || { title: layer, items: [] }
  // The focused bus surface's actions, keyed by kinds.json. An item with
  // "layer": "_page" in wheel.json opens it.
  readonly property var pageMenu: {
    const f = Bus.focused;
    if (!f) return { title: "No page", items: [] };
    return { title: Kinds.title(f.kind), items: f.actions.map(a => {
      const k = Kinds.action(f.kind, a);
      return { key: k.key, code: k.code, label: k.label, invoke: { id: f.id, action: a } };
    }) };
  }
  readonly property var items: menu.items

  FileView { id: file; path: Qt.resolvedUrl("wheel.json"); blockLoading: true; watchChanges: true; onFileChanged: reload() }

  function open(l: string): void {
    if (state === "hidden") Compositor.keyGrab("vibeos-wheel");
    layer = l || "_top"; litCode = "";
    state = "pending"; hold.restart();
  }
  function close(): void {
    if (state !== "hidden") Compositor.keyGrab("");
    hold.stop(); state = "hidden"; litCode = "";
  }
  // The held modifier went up. Ends a held session; one released before any
  // press (the binding's own chord) leaves the wheel open for a tap.
  function release(): void { if (state === "quiet") close(); }

  // A key went down on the wheel (or a binding reported one over IPC).
  function press(code: string, modifierHeld: bool): void {
    if (state === "hidden") return;
    const it = items.find(i => i.code === code);
    if (!it) return;
    if (it.group) { open(it.layer || it.code); state = "full"; hold.stop(); return; }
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
    else if (it.compositor && it.compositor.startsWith("focus ") && state !== "hidden") focusMove(it.compositor);
    else if (it.compositor) Compositor.command(it.compositor);
    else if (it.invoke) Bus.invoke(it.invoke.id, it.invoke.action);
  }

  // Window focus can't reliably move while the wheel holds the keyboard:
  // release it, move focus once the compositor has seen that, take it back.
  function focusMove(verb: string): void {
    pendingFocus = verb; yielding = true; yieldStep.restart();
  }
  Timer {
    id: yieldStep; interval: WheelTheme.yieldMs
    onTriggered: {
      if (root.pendingFocus) { Compositor.command(root.pendingFocus); root.pendingFocus = ""; restart(); }
      else root.yielding = false;
    }
  }

  Timer { id: hold; interval: WheelTheme.holdMs; onTriggered: if (root.state === "pending") root.state = "full" }
  // Tapped (no modifier held): flash the lit wedge, then go.
  Timer { id: after; interval: WheelTheme.litMs + WheelTheme.quietMs; onTriggered: root.close() }

  IpcHandler {
    target: "wheel"
    function open(layer: string): void { root.open(layer); }
    function press(code: string): void { root.press(code, true); }
    function close(): void { root.close(); }
    function release(): void { root.release(); }
    function setMode(mode: string): void { root.mode = mode; }
    function state(): string { return `${root.state} ${root.mode}/${root.layer}`; }
  }
}
