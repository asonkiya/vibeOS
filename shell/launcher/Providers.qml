pragma Singleton
import Quickshell
import QtQuick
import Quickshell.Io
import qs.compositor
import qs.bus
import qs.vibe
import qs.system
import qs.clipboard
import qs.bodge

// Everything the launcher can find. An item is
//   { title, subtitle, tag, run: function, icon? (an icon name, shown instead of the tag) }
// Add a source by adding a property here and listing it in `all`.
Singleton {
  id: root
  readonly property var apps: DesktopEntries.applications.values
    .filter(e => !e.noDisplay)
    .map(e => ({ title: e.name, subtitle: e.comment || e.genericName || "", tag: "app", icon: e.icon,
                 boost: Recents.boost(e.id), run: () => { Recents.record(e.id); e.execute(); } }))

  readonly property var workspaces: Compositor.workspaces.map(w => ({
    title: `Desktop ${w.name}`, subtitle: w.focused ? "current" : "", tag: "go", glyph: "\uf108",
    run: () => Compositor.focusWorkspace(w.name) }))

  // Actions of the focused bus surface, e.g. "Next chapter" while reading.
  readonly property var page: {
    const f = Bus.focused;
    if (!f) return [];
    const where = f.record && f.record.title ? f.record.title : f.surface;
    return Kinds.shown(f.kind, f.actions).map(a => ({ title: Kinds.action(f.kind, a).label, subtitle: where, tag: f.kind,
                                 run: () => Bus.invoke(f.id, a) }));
  }

  readonly property var commands: [
    { title: "System Settings", subtitle: "wallpaper, dock, hot corners, lock", tag: "shell", glyph: "\uf013",
      run: () => SystemState.settingsOpen = true },
    { title: "Reload shell", subtitle: "re-read every QML file", tag: "shell", glyph: "\uf2f9",
      run: () => Quickshell.reload(false) },
  ]

  // Arithmetic typed into search: "12*7", "(3+4)^2", "1500*0.2". Only digits
  // and operators reach eval. Return copies the answer.
  function calc(text) {
    const q = text.trim().replace(/,/g, "").replace(/×/g, "*").replace(/÷/g, "/");
    if (!/^[0-9+\-*/().^%\s]+$/.test(q) || !/[+\-*/^%]/.test(q) || !/\d/.test(q)) return null;
    let v;
    try { v = Function(`"use strict"; return (${q.replace(/\^/g, "**")});`)(); } catch (e) { return null; }
    if (typeof v !== "number" || !isFinite(v)) return null;
    const out = String(Number(v.toPrecision(12)));
    return { title: `= ${out}`, subtitle: `${text.trim()}  ·  Return copies it`, tag: "calc", glyph: "\uf1ec",
             run: () => Quickshell.execDetached(["wl-copy", out]) };
  }
  function web(text) {
    return { title: `Search the web for “${text.trim()}”`, subtitle: "Google", tag: "web", glyph: "\uf0ac",
             run: () => Qt.openUrlExternally("https://www.google.com/search?q=" + encodeURIComponent(text.trim())) };
  }

  // The launcher's last result: hand the query to the vibe HUD's agent.
  function ask(text) {
    return { title: `Ask vibe: ${text}`, subtitle: "change the desktop", tag: "vibe", glyph: "\u2726",
             run: () => { AgentState.ask(text); AgentState.open = true; } };
  }

  // Everything open that is on the bus: tabs, web apps, Electron and native windows.
  // Return brings it to the front (`vibe focus`).
  readonly property var surfaces: Object.keys(Bus.surfaces).map(id => {
    const s = Bus.surfaces[id], r = Bus.records[id] || {};
    if (!s.surface || s.surface.startsWith("tmux:")) return null;
    const where = s.surface.replace(/^\w+:(www\.)?/, "");
    return { title: r.title || where, subtitle: where + (s.kind && s.kind !== "page" ? "  ·  " + Kinds.title(s.kind).toLowerCase() : ""),
             tag: "open", glyph: s.surface.startsWith("web:") ? "\uf0ac" : "\uf2d0", boost: -1,
             run: () => Quickshell.execDetached([Quickshell.shellDir + "/../bin/vibe", "focus", id]) };
  }).filter(x => x)

  // Clipboard history that matches what was typed (two letters or more): Return pastes it.
  function clips(text) {
    const q = text.trim().toLowerCase();
    if (q.length < 2) return [];
    return ClipboardState.items.filter(t => t.toLowerCase().includes(q)).slice(0, 2).map(t => ({
      title: t.trim().replace(/\s+/g, " ").slice(0, 70), subtitle: "clipboard  ·  Return pastes it", tag: "clip", glyph: "\uf328",
      run: () => ClipboardState.pick(t) }));
  }

  // Pages saved for later (the "later" verb, Super+D): newest first; Return opens it.
  FileView { id: laterFile; path: Quickshell.env("HOME") + "/.local/share/vibeos/later.jsonl"; watchChanges: true; printErrors: false; onFileChanged: reload() }
  readonly property var later: (laterFile.text() || "").split("\n").filter(l => l).map(l => { try { return JSON.parse(l); } catch (e) { return null; } })
    .filter(x => x && x.url).reverse().filter((x, i, all) => all.findIndex(y => y.url === x.url) === i).slice(0, 40).map(x => ({
      title: x.title || x.url, subtitle: "saved for later  ·  " + x.url.replace(/^https?:\/\/(www\.)?/, ""), tag: "later", glyph: "\uf02e", boost: -1,
      run: () => Qt.openUrlExternally(x.url) }))

  // Saved bodges and macros the owner has kept run by name; the window is "Bodges".
  readonly property var bodges: [{ title: "Bodges", subtitle: "steps wired together, and recorded macros", tag: "vibe", glyph: "\uf0d0", run: () => BodgeState.open = true }]
    .concat(BodgeState.list.filter(b => b.kept && !b.broken).map(b => ({
      title: b.title, subtitle: (b.macro ? "macro" : "bodge") + (b.pipe ? "  ·  " + b.pipe.slice(0, 70) : ""), tag: "run", glyph: "\uf0d0", boost: -1,
      run: () => BodgeState.run(b.name, true) })))
  // "What does this key do?": a chord typed into Spotlight ("super b", "key ctrl
  // shift v") is answered by `vibe key` (plumb/keys.py): the desktop's own
  // shortcuts, the shared verbs, bodges and the vim layer. Launcher.qml sets
  // keyQuery and puts these rows first.
  property string keyQuery: ""
  property var keyAnswer: null              // vibe key's JSON; shown only while `asked` is what the field says
  // "key ANYTHING" always asks; otherwise it must start with a modifier (the names keys.py knows).
  readonly property var chordLike: /^\s*(?:key\s+\S.*|(?:(?:super|cmd|win|meta|logo|mod4|ctrl|control|alt|option|mod1|shift)\b[\s+]*)+\S+\s*)$/i
  function keyText(t: string): string { return t.trim().replace(/^key\s+/i, "").replace(/\s+/g, " "); }
  onKeyQueryChanged: if (chordLike.test(keyQuery)) keyWait.restart(); else { keyWait.stop(); keyAnswer = null; }
  Timer { id: keyWait; interval: 80; onTriggered: { keyProc.asking = root.keyText(root.keyQuery); keyProc.running = false; keyProc.running = true; } }
  Process {
    id: keyProc
    property string asking: ""
    command: [Quickshell.shellDir + "/../bin/vibe", "key", "--json", "--", asking]
    stdout: StdioCollector { onStreamFinished: { try { root.keyAnswer = JSON.parse(text); } catch (e) {} } }   // tagged with what it was asked: `asked`
  }
  function keyHelp(text) {
    const a = keyAnswer, q = keyText(text);
    if (!a || a.asked !== q || !chordLike.test(text)) return [];
    const cap = t => t ? t[0].toUpperCase() + t.slice(1) : "";
    const row = (title, subtitle, run) => ({ title: title, subtitle: subtitle, tag: "key", glyph: "\uf11c", run: run });
    const sheet = () => SystemState.shortcutsOpen = true;
    // "super market" looks like a chord too: say it isn't a key only when asked with "key".
    if (!a.ok) return /^\s*key\s/i.test(text) ? [row("Not a key: " + q, (a.error || "").replace(/^`[^`]*` isn't a key: /, ""), sheet)] : [];
    if (a.free || !(a.uses || []).length) return [row(a.said + " is free", "no shortcut, bodge or shared verb uses it", sheet)];
    // A bind of the desktop's the shortcut sheet doesn't describe: vibe key says only "a desktop shortcut".
    const bare = u => u.from === "desktop" && /^a desktop shortcut$/i.test(u.what || "");
    return a.uses.slice(0, 3).map(u => bare(u) ? row(a.said + " is a desktop shortcut", "the desktop's own, in compositor/hyprland.lua; the shortcut sheet doesn't list it", sheet)
      : u.from === "bodge"
      ? row(cap(u.title || u.name || u.what), a.said + "  ·  the bodge " + u.name + (u.kept ? "" : ", not kept, so the key does nothing yet") + (u.last ? "  ·  last " + u.last : ""), () => BodgeState.show(u.name))
      : row(cap(u.what) || a.said, a.said + "  ·  " + (u.from === "verb" ? "a shared verb" + (u.now && u.now.what ? ", here " + u.now.what : "")
                                       : u.from === "vim" ? "the vim layer, in Normal mode" + (u.active ? " (on now)" : "") : "the desktop's own"), sheet));
  }

  readonly property var all: [...page, ...commands, ...workspaces, ...surfaces, ...later, ...bodges, ...apps]
}
