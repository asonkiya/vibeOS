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
  property bool busyDry: false              // and it is a dry run
  property var undo: []                     // earlier bodies of this bodge, as JSON
  property string error: ""
  onOpenChanged: { mode = ""; if (open) { error = ""; runErr = false; refresh(); now = Date.now(); runsFile.reload(); trigFile.reload(); } }
  Component.onCompleted: refresh()
  onCurChanged: load()
  function load(): void {
    g = cur ? JSON.parse(JSON.stringify(cur.graph)) : { nodes: {}, wires: [] };
    if (sel !== "@" && !g.nodes[sel]) sel = "@";
    aim();
  }
  // How a bodge starts, in a few words.
  function triggerText(b): string {
    if (!b) return "";
    const t = [b.key ? b.key.split(/\s*\+\s*/).map(w => w.length > 1 ? w[0].toUpperCase() + w.slice(1).toLowerCase() : w).join(" ") : "",
               (b.when || "").replace(/^verb (\w+)$/, "after the verb $1").replace(/^file /, "when a file appears: ").replace(/^app (.+)$/, "when $1 opens").replace(/^copy$/, "when something is copied"), b.on ? "on " + (b.on === "any" ? "anything" : "a " + b.on) : ""].filter(x => x);
    return t.length ? t.join(", ") : "by name";
  }
  function show(n: string): void { if (n !== name) { undo = []; sel = "@"; runAt = ""; error = ""; runErr = false; } name = n; open = true; }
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

  // --- what its runs gave, and why it did or didn't run by itself ---
  // bodge-runs/NAME.json (plumb/pipe.py: the last 20 runs, newest first; a v1
  // file is one run) and triggers.json (plumb/triggers.py's status, rewritten
  // at least every 30 s while it lives). Quickshell's watch misses files that
  // are replaced, so while the window is open both are read again every 2 s.
  property var runs: []
  property string runAt: ""                 // the run shown, by id; "" is the newest
  readonly property var shown: runs.find(r => r.id && r.id === runAt) || runs[0] || (cur && cur.last) || null
  readonly property int shownIndex: Math.max(0, runs.indexOf(shown))
  // A run of the bodge as it was before a change: its step ids may mean other steps now.
  readonly property bool shownStale: !!shown && !!shown.digest && !!cur && !!cur.digest && shown.digest !== cur.digest
  function fits(s): bool { return !!s && (!shownStale || (!!g.nodes[s.id] && !!s.title && g.nodes[s.id].title === s.title)); }
  property var trig: ({})
  property real now: Date.now()
  readonly property bool trigAlive: !!trig.pid && now / 1000 - (trig.beat || 0) < 90
  function trigOf(n: string): var { return (trig.bodges || {})[n] || null; }
  property string pendingRun: ""            // openRun: choose the step it stopped at once that run is in
  FileView {
    id: runsFile
    property string seen: ""
    path: /^[A-Za-z0-9_.-]+$/.test(root.name) && root.name[0] !== "." ? root.runDir + "/bodge-runs/" + root.name + ".json" : ""
    watchChanges: true; printErrors: false
    onPathChanged: { seen = ""; if (root.runs.length) root.runs = []; }
    onFileChanged: reload()
    onLoadFailed: { seen = ""; if (root.runs.length) root.runs = []; root.forget(); }
    onLoaded: {
      const t = text();
      if (t === seen) return;               // the 2 s reread: nothing new
      seen = t;
      let r = null;
      try { r = JSON.parse(t); } catch (e) { return; }
      root.runs = r && Array.isArray(r.runs) ? r.runs : r && Array.isArray(r.steps) ? [r] : [];
      root.aim(); root.settle(); root.forget();
    }
  }
  FileView {
    id: trigFile
    property string seen: ""
    path: root.runDir + "/triggers.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoadFailed: { seen = ""; if (Object.keys(root.trig).length) root.trig = {}; }
    onLoaded: {
      const t = text();
      if (t === seen) return;
      seen = t;
      try { root.trig = JSON.parse(t) || {}; } catch (e) {}
    }
  }
  Timer { interval: 2000; running: root.open; repeat: true; onTriggered: { runsFile.reload(); trigFile.reload(); root.now = Date.now(); } }
  // by > 0 goes to older runs, < 0 to newer.
  function stepRun(by: int): void {
    if (runs.length < 2) return;
    const i = Math.max(0, Math.min(runs.length - 1, shownIndex + by));
    runAt = i ? runs[i].id || "" : "";
  }
  function openRun(n: string, id: string): void {
    show(n); runAt = id; pendingRun = id || "*"; open = true;
    runsFile.reload(); aim();
  }
  // A "Bodge stopped: TITLE" notification without its hint: the bodge of that title.
  function openStopped(summary: string): void {
    const t = summary.replace(/^Bodge stopped:\s*/, ""), b = list.find(x => x.title === t || x.name === t);
    if (b) openRun(b.name, ""); else open = true;
  }
  // The run asked for isn't kept any more (pruned): stop waiting for it.
  function forget(): void { if (pendingRun && pendingRun !== "*" && !runs.some(r => r.id === pendingRun)) pendingRun = ""; }
  function aim(): void {
    if (!pendingRun || !shown || (pendingRun !== "*" && shown.id !== pendingRun)) return;
    if (shown.failed_at && g.nodes[shown.failed_at] && fits((shown.steps || []).find(s => s.id === shown.failed_at))) sel = shown.failed_at;
    if (cur) pendingRun = "";
  }
  function when(at: real, secs): string {
    const d = new Date(at * 1000);
    return (d.toDateString() === new Date().toDateString() ? "today " : Qt.formatDate(d, "d MMM ")) + Qt.formatTime(d, secs ? "HH:mm:ss" : "HH:mm");
  }
  function outcomeOf(r): string {
    if (!r) return "";
    if (r.outcome) return r.outcome;
    const st = r.steps || [];
    return !r.ok ? "failed" : st.every(s => s.state !== "ok") ? "unmet" : st.some(s => s.state === "unmet") ? "partly" : "done";
  }
  // One run in a line: when, how long, what set it off, how it went.
  function runText(r): string {
    if (!r) return "";
    const o = outcomeOf(r), n = (r.steps || []).filter(s => s.state === "would").length;
    const how = r.dry && o !== "failed" && o !== "refused" ? "nothing was done; " + n + " step" + (n === 1 ? "" : "s") + " would act"
              : o === "done" ? "every step passed" : o === "partly" ? "done, though part of it didn't apply" : o === "unmet" ? "it didn't apply"
              : o === "refused" ? "not run: " + (r.error || "")
              : (r.failed_title ? "stopped at " + r.failed_title + ": " : "stopped: ") + (r.error || "");
    return [when(r.at), ((r.ms || 0) / 1000).toFixed(1) + " s", (r.by || "").replace(/, a dry run$/, ""), how].filter(x => x).join(", ");   // the strip's head says "Dry run"
  }
  // A dry run in a sentence, for the HUD's card: nothing was done, so it proves nothing about the real thing.
  function dryText(r): string {
    const n = (r.steps || []).filter(s => s.state === "would").length, o = outcomeOf(r);
    if (o === "failed" || o === "refused") return " Tried as a dry run, which stopped" + (r.failed_title ? " at " + r.failed_title : "") + ": " + (r.error || "") + ".";
    return " Tried as a dry run: nothing was done; " + n + " step" + (n === 1 ? "" : "s") + " would act. It hasn't run for real since.";
  }
  // The line under "By itself": whether it is listening, what it last did or
  // didn't do and why, and when it next goes. `bad`: nothing can run by itself,
  // or its last run by itself stopped on an error (a skip is ordinary).
  function triggerNote(b): string { return triggerState(b).text; }
  function triggerState(b): var {
    if (!b || !b.when) return { text: "", bad: false };
    const t = trigOf(b.name);
    if (!b.kept || (t && t.state === "not-kept")) return { text: "Waits until you keep it.", bad: false };
    if (!trigAlive) return { text: "Nothing runs by itself right now" + (trig.beat ? " (not since " + when(trig.beat) + ")" : "") + ". Restart the shell to fix it: Super Ctrl Shift R.", bad: true };
    if (!t) return { text: "Starting to listen.", bad: false };
    if (t.state === "bad-when") { const s = t.say || "its when isn't understood"; return { text: s[0].toUpperCase() + s.slice(1) + (/[.:]$/.test(s) ? "" : "."), bad: true }; }
    const l = t.last, ran = t.fired || (l && l.what === "fired" ? l.at : 0);
    // Every few seconds or minutes: times to the second, and the next one counted down.
    const m = /^every\s+(\d+)\s*(s|m)/.exec(b.when), quick = !!m && Number(m[1]) * (m[2] === "m" ? 60 : 1) < 300;
    let s = "Listening; not set off yet.", bad = false;
    if (l && l.what === "skipped" && l.at > ran) s = "Last didn't run " + when(l.at, quick) + ": " + l.say + ".";
    else if (ran) {
      const e = t.ended && t.ended.at >= ran ? t.ended : null, o = e ? e.outcome : "";
      s = "Last ran " + when(ran, quick) + ", " + (!e ? "still going" : o === "failed" ? "stopped" : o === "refused" ? "not run" : o === "unmet" ? "it didn't apply" : o === "partly" ? "done in part" : o === "done" ? "done" : "ended") + ".";
      bad = o === "failed" || o === "refused";
    }
    const next = !t.next ? "" : quick ? " Next in " + Math.max(1, Math.round(t.next - now / 1000)) + " s." : " Next " + when(t.next) + ".";
    return { text: s + next, bad: bad };
  }

  // What `vibe bodge` found when it was saved (plumb/doctor.py): for a step by
  // its id, or for "@", the trigger ("" is the whole bodge, shown there too).
  function findingsOf(id: string): var { return (cur && cur.findings || []).filter(f => f.step === id || (id === "@" && f.step === "")); }
  function worst(id: string): string { const f = findingsOf(id); return f.some(x => x.level === "problem") ? "problem" : f.length ? "note" : ""; }

  // --- changing the one on screen ---
  function body(): var {
    const c = cur || {}, nodes = {};
    for (const i in g.nodes) nodes[i] = { stage: g.nodes[i].stage, x: Math.round(g.nodes[i].x), y: Math.round(g.nodes[i].y) };
    return { title: c.title || name, on: c.on || "", key: c.key || "", when: c.when || "", macro: !!c.macro, nodes: nodes, wires: g.wires };
  }
  function commit(b, remember): void {
    if (!name) return;
    if (remember !== false && cur) undo = undo.concat([JSON.stringify(Object.assign(body(), { nodes: cur.graph.nodes, wires: cur.graph.wires }))]).slice(-40);
    error = ""; runErr = false;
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
    error = ""; runErr = false;
    tool.exec({ command: [vibe, "bodge", "--keep", n].concat(b && b.digest ? [b.digest] : []) });
  }
  function revert(n: string): void { error = ""; runErr = false; tool.exec({ command: [vibe, "bodge", "--revert", n] }); }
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
  // `from` says where it was started, for the run's record (`vibe run --from`).
  // `dry`: steps that only read or transform run, the rest say what they would do.
  function run(n: string, kept: bool, from, dry): void {
    if (busy) return;
    busy = true; busyDry = !!dry; error = ""; runErr = false;
    if (n === name) runAt = "";
    runFrom = Date.now(); runName = n; runErr = false;
    const src = from || (kept ? "spotlight" : "window"), shuts = !dry && hands(n);
    // The window shuts to let keys and clicks reach the app, so its strip can't show a failure: `--tell` notifies.
    const cmd = dry ? [vibe, "run", "--dry", "--from", src, n]
              : [vibe, "run", "--from", src].concat(shuts && src === "window" ? ["--tell"] : [], kept ? ["--kept"] : [], [n]);
    if (shuts) { open = false; later.cmd = cmd; later.start(); }
    else runner.exec({ command: cmd });
  }
  Timer { id: later; property var cmd; interval: 400; onTriggered: runner.exec({ command: later.cmd }) }
  Process {
    id: runner
    stderr: StdioCollector { onStreamFinished: { root.error = text.trim().replace(/^vibe run: /, ""); root.runErr = !!root.error; root.settle(); } }
    onExited: { root.busy = false; root.refresh(); runsFile.reload(); }
  }
  // A run that stopped has its own record, which the strip shows (where it
  // stopped, and why); `error` is left for what never got as far as a run.
  property real runFrom: 0
  property string runName: ""
  property bool runErr: false
  function settle(): void {
    if (runErr && runName === name && runs.length && runs[0].at * 1000 >= runFrom - 2000) { error = ""; runErr = false; }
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
    function openRun(name: string, run: string): void { root.openRun(name, run); }
    function stepRun(by: int): void { root.stepRun(by); }
    function dryRun(name: string): void { root.run(name, false, "window", true); }
    function state(): string {
      return JSON.stringify({ open: root.open, name: root.name, sel: root.sel, mode: root.mode, wireTo: root.wireTo, wires: root.g.wires.length, busy: root.busy, error: root.error, recording: root.recording,
                              run: root.shown && root.shown.id ? root.shown.id : "", runs: root.runs.length, triggers: root.trigAlive,
                              findings: root.cur && root.cur.findings ? root.cur.findings.length : 0, dry: !!(root.shown && root.shown.dry),
                              recorded: root.recorded.length, bodges: root.list.map(b => ({ name: b.name, kept: b.kept, steps: Object.keys(b.graph.nodes).length })) });
    }
  }
}
