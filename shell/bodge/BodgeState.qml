pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs
import qs.system

// Bodges and macros, the shell's side (plumb/pipe.py does the work, through
// `vibe bodge`, `vibe run` and `vibe macro`). A bodge is a few steps wired
// together; this keeps the list as `vibe bodge --json` gives it (each with its
// graph, whether the owner has kept it, and what its last run gave at every
// step), the one being edited as a local copy (`g`) that saves on every change,
// and the recording of a macro. Bodges.qml is the window, Recorder.qml the
// panel shown while recording.
Singleton {
  id: root
  readonly property string vibe: Quickshell.shellDir + "/../bin/vibe"
  readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/vibeos"

  property alias open: keep.open
  property alias name: keep.name            // the bodge shown
  PersistentProperties { id: keep; reloadableId: "bodges"; property bool open: false; property string name: "" }

  property var list: []                     // [{name, title, on, key, when, macro, kept, pipe, graph, last, broken?}]
  property var catalog: []                  // [{stage, title, hint}] step kinds
  property var actions: []                  // [{stage, title, hint, kind}] what is open now can do
  readonly property var cur: list.find(b => b.name === name) || null
  property var g: ({ nodes: {}, wires: [] })   // the graph on screen: cur's, plus edits not yet answered
  property string sel: "@"                  // a node id, or "@" for the trigger
  property string mode: ""                  // "", "add" (the list of steps to add), "wire" (choosing where a wire goes)
  property string wireTo: ""
  onModeChanged: if (mode !== "wire") wireTo = ""
  property bool busy: false                 // a run is going
  property var undo: []                     // earlier bodies of this bodge, as JSON
  property string error: ""

  onOpenChanged: { mode = ""; if (open) refresh(); }
  Component.onCompleted: refresh()
  onCurChanged: load()
  function load(): void {
    g = cur ? JSON.parse(JSON.stringify(cur.graph)) : { nodes: {}, wires: [] };
    if (sel !== "@" && !g.nodes[sel]) sel = "@";
  }
  // How a bodge starts, in a few words.
  function triggerText(b): string {
    if (!b) return "";
    const t = [b.key ? b.key.split(/\s*\+\s*/).map(w => w.length > 1 ? w[0].toUpperCase() + w.slice(1).toLowerCase() : w).join(" ") : "",
               (b.when || "").replace(/^verb (\w+)$/, "after the verb $1").replace(/^file /, "when a file appears: ").replace(/^app (.+)$/, "when $1 opens").replace(/^copy$/, "when something is copied"), b.on ? "on " + (b.on === "any" ? "anything" : "a " + b.on) : ""].filter(x => x);
    return t.length ? t.join(", ") : "by name";
  }
  function show(n: string): void { if (n !== name) { undo = []; sel = "@"; } name = n; open = true; }
  function refresh(): void { lister.running = false; lister.running = true; }
  Process {
    id: lister
    command: [root.vibe, "bodge", "--json"]
    stdout: StdioCollector {
      onStreamFinished: {
        let r = null;
        try { r = JSON.parse(text); } catch (e) { return; }
        root.catalog = r.catalog; root.actions = r.actions; root.list = r.bodges;
        if (!root.cur && r.bodges.length) root.name = r.bodges[0].name;
        root.load();
      }
    }
  }
  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/vibeos/bodges.json"
    watchChanges: true; printErrors: false
    onFileChanged: root.refresh()            // also while shut: the HUD shows a card for one the agent made
  }

  // --- changing the one on screen ---
  function body(): var {
    const c = cur || {}, nodes = {};
    for (const i in g.nodes) nodes[i] = { stage: g.nodes[i].stage, x: Math.round(g.nodes[i].x), y: Math.round(g.nodes[i].y) };
    return { title: c.title || name, on: c.on || "", key: c.key || "", when: c.when || "", macro: !!c.macro, nodes: nodes, wires: g.wires };
  }
  function commit(b, remember): void {
    if (!name) return;
    if (remember !== false && cur) undo = undo.concat([JSON.stringify(Object.assign(body(), { nodes: cur.graph.nodes, wires: cur.graph.wires }))]).slice(-40);
    error = "";
    saver.exec({ command: [vibe, "bodge", name, "--json", JSON.stringify(b || body())] });
  }
  Process {
    id: saver
    stderr: StdioCollector { onStreamFinished: root.error = text.trim().replace(/^vibe bodge: /, "") }
    onExited: root.refresh()
  }
  function touch(): void { g = Object.assign({}, g); }
  function setStage(id: string, stage: string): void {
    if (!g.nodes[id] || !stage.trim()) return;
    g.nodes[id].stage = stage.trim(); g.nodes[id].title = stage.trim().split(" ")[0]; g.nodes[id].sub = "";
    touch(); commit();
  }
  function move(id: string, x: real, y: real): void { if (g.nodes[id]) { g.nodes[id].x = x; g.nodes[id].y = y; touch(); } }
  function add(stage: string): string {
    let n = 1; while (g.nodes["s" + n]) n++;
    const id = "s" + n, from = g.nodes[sel];
    let x = from ? from.x + 190 : 0, y = from ? from.y : 0;
    const taken = () => Object.values(g.nodes).some(o => Math.abs(o.x - x) < 150 && Math.abs(o.y - y) < 70);
    if (!from) { const xs = Object.values(g.nodes); if (xs.length) { x = Math.min(...xs.map(o => o.x)); y = Math.max(...xs.map(o => o.y)) + 90; } }
    while (taken()) y += 90;
    g.nodes[id] = { stage: stage, x: x, y: y, title: stage.trim().split(" ")[0], sub: "" };
    if (from) g.wires.push([sel, id]);
    sel = id; touch(); commit();
    return id;
  }
  function removeNode(id: string): void {
    if (!g.nodes[id]) return;
    // What came in goes on to what it fed: taking a step out of a line leaves a line.
    const ins = g.wires.filter(w => w[1] === id).map(w => w[0]), outs = g.wires.filter(w => w[0] === id).map(w => w[1]);
    g.wires = g.wires.filter(w => w[0] !== id && w[1] !== id);
    for (const a of ins) for (const b of outs) if (!g.wires.some(w => w[0] === a && w[1] === b)) g.wires.push([a, b]);
    delete g.nodes[id];
    sel = ins[0] || outs[0] || "@"; touch(); commit();
  }
  function wire(a: string, b: string): void {
    if (a === b || !g.nodes[a] || !g.nodes[b]) return;
    const at = g.wires.findIndex(w => w[0] === a && w[1] === b);
    if (at >= 0) g.wires.splice(at, 1); else g.wires.push([a, b]);
    touch(); commit();
  }
  // A wire with a name carries a named input (`{heading}` in the step it goes to); "" takes the name off.
  function nameWire(a: string, b: string, name: string): void {
    const w = g.wires.find(w => w[0] === a && w[1] === b), n = name.trim().toLowerCase().replace(/[^a-z0-9_]/g, "_");
    if (!w || (w[2] || "") === n) return;
    if (n && !/^[a-z]/.test(n)) { error = "a wire's name starts with a letter"; return; }
    w.length = 2; if (n) w.push(n);
    touch(); commit();
  }
  function setMeta(k: string, v: string): void {
    const b = body(); b[k] = v.trim(); commit(b);
  }
  function undoLast(): void {
    if (!undo.length) return;
    const b = undo[undo.length - 1]; undo = undo.slice(0, -1);
    commit(JSON.parse(b), false);
  }
  function create(): void {
    const d = new Date(), p = n => String(n).padStart(2, "0");
    const n = "bodge-" + p(d.getMonth() + 1) + p(d.getDate()) + "-" + p(d.getHours()) + p(d.getMinutes()) + p(d.getSeconds());
    undo = []; sel = "@"; name = n; g = { nodes: {}, wires: [] };
    saver.exec({ command: [vibe, "bodge", n, "--json", JSON.stringify({ title: "New bodge", nodes: {}, wires: [] })] });
  }
  function remove(n: string): void { tool.exec({ command: [vibe, "bodge", "-d", n] }); }
  // The digest is of the bodge as drawn: one changed since is refused, not kept.
  function keepIt(n: string): void {
    const b = list.find(x => x.name === n);
    error = "";
    tool.exec({ command: [vibe, "bodge", "--keep", n].concat(b && b.digest ? [b.digest] : []) });
  }
  function revert(n: string): void { error = ""; tool.exec({ command: [vibe, "bodge", "--revert", n] }); }
  Process {
    id: tool
    stderr: StdioCollector { onStreamFinished: if (text.trim()) root.error = text.trim().replace(/^vibe bodge: /, "") }
    onExited: root.refresh()
  }

  // Whether a bodge presses keys, pastes or clicks: those go to the window in front,
  // which must not be one of the shell's own.
  function hands(n: string): bool {
    const b = list.find(x => x.name === n);
    return !!b && Object.values(b.graph.nodes).some(x => /^(keys|paste|click|drag)\b/.test(x.stage));
  }
  // `kept`: only if the owner has kept it as it is now (Spotlight); the window and the card run what is shown.
  function run(n: string, kept: bool): void {
    if (busy) return;
    busy = true; error = "";
    const cmd = [vibe, "run"].concat(kept ? ["--kept"] : [], [n]);
    if (hands(n)) { open = false; later.cmd = cmd; later.start(); }
    else runner.exec({ command: cmd });
  }
  Timer { id: later; property var cmd; interval: 400; onTriggered: runner.exec({ command: later.cmd }) }
  Process {
    id: runner
    stderr: StdioCollector { onStreamFinished: root.error = text.trim().replace(/^vibe run: /, "") }
    onExited: { root.busy = false; root.refresh(); }
  }

  // --- recording a macro ---
  property bool recording: false
  property var recorded: []                 // what has been written down so far, for the panel
  readonly property bool frontPrivate: {
    const t = ToplevelManager.activeToplevel;
    if (!t) return false;
    return /Private Browsing|\(Incognito\)|InPrivate/.test(t.title || "") || (/chrome|chromium/i.test(t.appId || "") && !Activity.surfaceOf(t.title || ""));
  }
  onFrontPrivateChanged: tellPrivate()
  function tellPrivate(): void {
    if (recording) Quickshell.execDetached(["hyprctl", "eval", "return VibeMacro.private(" + (frontPrivate ? "true" : "false") + ")"]);
  }
  function record(): void {
    if (recording) { stopRecording(true, false); return; }
    recorded = []; open = false; recording = true;
    rec.exec({ command: [vibe, "macro", "start"] });
    tellPrivate();
  }
  // `clicked`: stopped with the panel's button, so the last click written down is that one.
  function stopRecording(save: bool, clicked: bool): void {
    recording = false;
    stopper.exec({ command: [vibe, "macro", save ? "stop" : "cancel"].concat(clicked ? ["--clicked"] : []) });
  }
  Process { id: rec; onExited: recFile.reload() }
  Process {
    id: stopper
    stdout: StdioCollector { onStreamFinished: { const n = text.trim(); if (n) { root.show(n); root.refresh(); } } }
  }
  FileView {
    id: recFile
    path: root.runDir + "/macro.rec"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: root.recorded = root.recording ? text().split("\n").filter(l => l).map(l => l.split("\t")) : []
  }

  IpcHandler {
    target: "bodges"
    function toggle(): void { root.open = !root.open; }
    function open(name: string): void { if (name) root.show(name); else root.open = true; }
    function close(): void { root.open = false; }
    function record(): void { root.record(); }
    function recordingStarted(): void { if (!root.recording) { root.recorded = []; root.open = false; root.recording = true; } }
    function cancelRecording(): void { if (root.recording) root.stopRecording(false, false); }
    function state(): string {
      return JSON.stringify({ open: root.open, name: root.name, sel: root.sel, mode: root.mode, wireTo: root.wireTo, wires: root.g.wires.length, busy: root.busy, error: root.error, recording: root.recording,
                              recorded: root.recorded.length, bodges: root.list.map(b => ({ name: b.name, kept: b.kept, steps: Object.keys(b.graph.nodes).length })) });
    }
  }
}
