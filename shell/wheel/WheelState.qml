pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs
import qs.compositor
import qs.bus

// The wheel's state machine, after karabiner-config's HUDController:
//   hidden --open--> pending --(holdMs)--> full --press--> quiet --close--> hidden
// A press while pending runs the item without the wheel ever showing.
// Data: wheel.json, shaped like desk's (karabiner-config's) sublayers.json
//   { mode: { layer: { title, items: [{ key, code, label, group?, app?, icon?, <one effect> }] } } }
// Modes (normal, programming, ...) layer over "normal": a mode's layer
// replaces normal's items key by key and adds its own. The mode is saved in
// settings.json (wheelMode). `app` is a list of regexes on the focused
// window's app id: the item only shows there (the first match per key wins).
// Effects:
//   run: shell command          open: desktop file id (focus it if running, else start it)
//   url: open in the browser    keys: shortcut for the focused window ("ctrl+shift+t")
//   type: text to type into the focused window ("\n" = Return), after the wheel lets go
//   workspace: name             compositor: Compositor.command verb
//   mode: switch to that mode   invoke: a bus action (items of the _page layer)
// A group opens `layer` or its code. `icon`: a freedesktop icon name or
// desktop file id; `open` items show their app's icon without it.
Singleton {
  id: root

  // Kept across reloads, so the wheel can be restyled while it is up.
  property alias state: persist.state     // hidden | pending | full | quiet
  readonly property string mode: Config.pref("wheelMode", "normal")
  property alias layer: persist.layer
  PersistentProperties {
    id: persist
    reloadableId: "wheelState"
    property string state: "hidden"
    property string layer: "_top"
    // A reload mid-hold would strand the wheel invisible: show it.
    onReloaded: if (state === "pending") state = "full"
  }
  property string litCode: ""
  property bool held: false           // a modifier was down at the last press: stay open
  property bool yielding: false       // the wheel lets go of the keyboard (see focusMove)

  readonly property var data: {
    try { return JSON.parse(file.text()); }
    catch (e) { console.warn("wheel.json:", e); return {}; }
  }
  readonly property var menu: layer === "_page" ? pageMenu : merged(layer)
  // normal's layer with the mode's on top (by key), then gated by app.
  function merged(l) {
    const base = (data.normal || {})[l];
    const over = mode !== "normal" ? (data[mode] || {})[l] : null;
    if (!base && !over) return { title: l, items: [] };
    const items = [...((over || {}).items || []), ...((base || {}).items || [])];
    const app = activeApp, seen = {}, out = [];
    for (const it of items) {
      if (seen[it.code]) continue;
      if (it.app && !it.app.some(re => new RegExp(re, "i").test(app))) continue;
      seen[it.code] = true; out.push(it);
    }
    return { title: (over || base).title || l, items: out };
  }
  // The focused window's app id (a layer surface such as the wheel isn't one).
  readonly property string activeApp: ToplevelManager.activeToplevel ? ToplevelManager.activeToplevel.appId : ""
  function setMode(m: string): void { Config.set("wheelMode", m === "normal" ? undefined : m); }
  // The focused bus surface's actions, keyed by kinds.json. An item with
  // "layer": "_page" in wheel.json opens it.
  readonly property var pageMenu: {
    const f = Bus.focused;
    if (!f) return { title: "No page", items: [] };
    // Keys from kinds.json; otherwise the first letter of the name not yet
    // taken (explorer E, extensions X), then digits.
    const used = new Set(), items = [];
    for (const a of Kinds.shown(f.kind, f.actions)) {
      const k = Kinds.action(f.kind, a), known = ((Kinds.table[f.kind] || {}).actions || {})[a];
      let code = known ? k.code : [...a.toLowerCase()].find(c => /[a-z]/.test(c) && !used.has(c))
                              || "123456789".split("").find(c => !used.has(c));
      used.add(code);
      items.push({ key: code.length === 1 ? code.toUpperCase() : k.key, code: code, label: k.label, invoke: { id: f.id, action: a } });
    }
    return { title: Kinds.title(f.kind), items: items };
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
    // Text waits for the wheel (and the held modifier) to let go: typed with
    // Super down, letters would be shortcuts.
    if (typeQueue.length) { typing.texts = typeQueue; typeQueue = []; typing.restart(); }
  }
  property var typeQueue: []
  Timer {
    id: typing; interval: WheelTheme.yieldMs
    property var texts: []
    onTriggered: {
      // "\n" in the text becomes a Return key. One wtype per piece: after
      // `--` wtype takes everything as text, and text may start with "-".
      const parts = texts.join("").split("\n");
      const steps = parts.map((p, i) => (p ? `wtype -- "$${i + 1}"` : "true") + (i < parts.length - 1 ? " && wtype -k Return" : ""));
      Quickshell.execDetached(["sh", "-c", steps.join(" && "), "sh", ...parts]);
    }
  }
  // The key that opened this layer, held like desk's sublayer keys: let go
  // of it after running something and the wheel is back on the top layer.
  property string groupCode: ""
  property bool ranInGroup: false
  function keyUp(code: string): void {
    if (state === "hidden" || code !== groupCode) return;
    groupCode = "";
    if (ranInGroup && layer !== "_top") layer = "_top";
  }

  // The held modifier went up. Ends a held session; one released before any
  // press (the binding's own chord) leaves the wheel open for a tap.
  function release(): void { if (state === "quiet") close(); }

  // A key went down on the wheel (or a binding reported one over IPC).
  function press(code: string, modifierHeld: bool): void {
    if (state === "hidden") return;
    const it = items.find(i => i.code === code);
    if (!it) return;
    if (it.group) { open(it.layer || it.code); state = "full"; hold.stop(); groupCode = code; ranInGroup = false; return; }
    run(it);
    ranInGroup = true;
    held = modifierHeld;
    litCode = code;
    if (state === "pending" && !held) { close(); return; }
    state = "quiet";
    if (!held) after.restart();
  }

  function run(it): void {
    const shell = Quickshell.shellDir;
    if (it.run) Quickshell.execDetached({ command: ["sh", "-c", it.run], environment: { VIBEOS_SHELL: shell } });
    else if (it.open) openApp(it.open);
    else if (it.url) Quickshell.execDetached(["xdg-open", it.url]);
    else if (it.keys) yieldThen(() => Compositor.sendKeys(it.keys));
    else if (it.type) typeQueue = [...typeQueue, it.type];
    else if (it.mode) setMode(it.mode);
    else if (it.workspace) Compositor.focusWorkspace(it.workspace);
    else if (it.compositor && it.compositor.startsWith("focus ") && state !== "hidden") yieldThen(() => Compositor.command(it.compositor));
    else if (it.compositor) Compositor.command(it.compositor);
    else if (it.invoke) Bus.invoke(it.invoke.id, it.invoke.action);
  }

  // Focus the app's window if it has one (the next one, if several), else start it.
  function openApp(id: string): void {
    const e = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id);
    const ids = [id, e && e.id, e && e.startupClass].filter(x => x).map(x => x.toLowerCase());
    const wins = ToplevelManager.toplevels.values.filter(t => ids.includes((t.appId || "").toLowerCase()));
    if (wins.length) {
      const i = wins.indexOf(ToplevelManager.activeToplevel);
      wins[(i + 1) % wins.length].activate();
    } else if (e) { e.execute(); launching = { ids: ids, until: Date.now() + 15000 }; }
    else console.warn(`wheel: no app "${id}"`);
  }
  // A window that opens while the wheel holds the keyboard doesn't get focus
  // (it goes back to the previous window): focus what we launched when it shows.
  property var launching: null
  Connections {
    target: ToplevelManager.toplevels
    function onValuesChanged() {
      const l = root.launching;
      if (!l) return;
      if (Date.now() > l.until) { root.launching = null; return; }
      const w = ToplevelManager.toplevels.values.find(t => l.ids.includes((t.appId || "").toLowerCase()));
      if (w) { root.launching = null; focusLater.win = w; focusLater.restart(); }
    }
  }
  // Right as it appears the window may not be mapped yet, and focusing it then does nothing.
  Timer { id: focusLater; interval: 250; property var win: null; onTriggered: if (win) win.activate() }

  // Some things can't happen while the wheel holds the keyboard (window
  // focus moves once and then sticks; shortcuts go nowhere): let go, do it
  // once the compositor has seen that, take the keyboard back.
  property var pendingAction: null
  function yieldThen(fn): void {
    pendingAction = fn; yielding = true; yieldStep.restart();
  }
  Timer {
    id: yieldStep; interval: WheelTheme.yieldMs
    onTriggered: {
      if (root.pendingAction) { const f = root.pendingAction; root.pendingAction = null; f(); restart(); }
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
    function setMode(mode: string): void { root.setMode(mode); }
    function state(): string { return `${root.state} ${root.mode}/${root.layer}`; }
  }
}
