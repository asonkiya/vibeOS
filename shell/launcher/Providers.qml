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
//   { title, subtitle, tag, run: function, icon? (an icon name, shown instead of the tag),
//     glyph?, boost?, fill? (Return puts this in the field instead of running),
//     alt? ({label, run}: Shift Return, and the launcher stays open) }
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

  // Pages saved for later (the "later" verb, Super+D): newest first; Return opens it,
  // Shift Return takes it off the list. `vibe later rm` appends a tombstone
  // ({url, removed}): the newest line for each address decides (plumb/later.py reads it the same way).
  FileView { id: laterFile; path: Quickshell.env("HOME") + "/.local/share/vibeos/later.jsonl"; watchChanges: true; printErrors: false; onFileChanged: reload() }
  readonly property var later: {
    const seen = {}, out = [];
    const lines = (laterFile.text() || "").split("\n");
    for (let i = lines.length - 1; i >= 0 && out.length < 40; i--) {
      let x = null;
      try { x = JSON.parse(lines[i]); } catch (e) {}
      if (!x || typeof x.url !== "string" || !x.url || seen[x.url]) continue;
      seen[x.url] = true;
      if (!x.removed) out.push(x);
    }
    return out.map(x => ({
      title: x.title || x.url, subtitle: "saved for later  ·  " + x.url.replace(/^https?:\/\/(www\.)?/, ""), tag: "later", glyph: "\uf02e", boost: -1,
      run: () => Qt.openUrlExternally(x.url), alt: { label: "remove", run: () => Quickshell.execDetached([root.vibe, "later", "rm", "--", x.url]) } }));
  }

  // Snippets and quicklinks (plumb/snippets.py, `vibe snippet --json`): text to paste,
  // and a keyword plus what to look for. Their rows come after apps and files
  // (Launcher.qml); an exact keyword puts its row first (keyword()).
  readonly property string vibe: Quickshell.shellDir + "/../bin/vibe"
  property var handy: ({ snippets: [], links: [], problems: [] })
  function refreshHandy(): void { handyProc.running = false; handyProc.running = true; }
  Process {
    id: handyProc
    command: [root.vibe, "snippet", "--json"]
    // Only a list that changed is applied: a new object re-ranks Spotlight under the owner's keys.
    property string last: ""
    stdout: StdioCollector { onStreamFinished: { if (text === handyProc.last) return; try { const h = JSON.parse(text); if (h && h.snippets && h.links) { root.handy = h; handyProc.last = text; } } catch (e) {} } }
  }
  Component.onCompleted: refreshHandy()
  // A file that doesn't exist yet can't be watched: opening Spotlight asks again.
  Connections { target: LauncherState; function onOpenChanged() { if (LauncherState.open) root.refreshHandy(); } }
  FileView { path: Quickshell.env("HOME") + "/.config/vibeos/snippets.json"; watchChanges: true; printErrors: false; onFileChanged: root.refreshHandy() }
  FileView { path: Quickshell.env("HOME") + "/.config/vibeos/quicklinks.json"; watchChanges: true; printErrors: false; onFileChanged: root.refreshHandy() }
  FileView { path: Quickshell.shellDir + "/../plumb/quicklinks.json"; watchChanges: true; printErrors: false; onFileChanged: root.refreshHandy() }
  function pasteSnippet(name: string, query: string): void { Quickshell.execDetached([vibe, "snippet", "paste", name, "--", query]); }
  function openLink(name: string, query: string): void { Quickshell.execDetached([vibe, "quicklink", name, "--", query]); }
  function snippetRow(s) {
    return { key: "snip:" + s.name, title: s.title || s.name, tag: "snip", glyph: "\uf0ea", boost: -1,
             subtitle: "snippet" + (s.keyword ? "  ·  " + s.keyword : "") + (s.preview ? "  ·  " + s.preview : ""),
             fill: s.query ? (s.keyword || s.name) + " " : undefined, run: () => root.pasteSnippet(s.name, "") };
  }
  function shortLink(u: string, n: int): string {
    const s = u.replace(/^https?:\/\/(www\.)?/, "").replace(/\s+/g, " ");
    return s.length <= n ? s : s.slice(0, n - 1) + "…";
  }
  function linkRow(l) {
    return { key: "link:" + l.name, title: l.title || l.name, tag: "link", glyph: "\uf0c1", boost: -1, fill: l.keyword + " ",
             subtitle: l.keyword + " …  ·  " + (l.url ? shortLink(l.url, 200).split("/")[0] : runText((l.run || []).filter(a => !a.includes("{")))), run: () => {} };
  }
  // A command quicklink in words: "man tmux in a terminal", not its argv.
  function runText(argv): string {
    const a = (argv || []).filter(x => x !== "--");
    return a[0] === "xdg-terminal-exec" ? a.slice(1).join(" ") + " in a terminal" : a.join(" ");
  }
  readonly property var snippets: (handy.snippets || []).map(s => snippetRow(s))
  readonly property var quicklinks: (handy.links || []).map(l => linkRow(l))
  readonly property var handyRows: [...snippets, ...quicklinks]
  // The link as it will be opened, for show only: `vibe quicklink` fills the real one.
  function linkPreview(l, q: string): string {
    const f = t => t.replace(/\{(\w+)(?::(\w+))?\}/g, (m, k, how) => k !== "query" ? "" : how === "q" ? encodeURIComponent(q) : q);
    return l.url ? shortLink(f(l.url), 80) : runText((l.run || []).map(f));
  }
  // The field's first word is a snippet's explicit keyword or a quicklink's keyword:
  // that row goes first (Launcher.qml puts a bare word under an app of that exact name).
  // "gh" alone is the plain row (Return puts "gh " in the field);
  // "gh vibe" opens the search; "re Bob" pastes a snippet that uses {query} with "Bob".
  function keyword(text: string): var {
    const m = /^(\S+)(?:\s+([\s\S]*))?$/.exec(text.replace(/^\s+/, ""));
    if (!m) return [];
    const w = m[1].toLowerCase(), rest = m[2] === undefined ? null : m[2].trim(), out = [];
    for (const s of handy.snippets || []) {
      if (!s.keyword || s.keyword.toLowerCase() !== w) continue;   // never by name: a name can be an app's
      if (rest === null) out.push(Object.assign({ bare: true }, snippets.find(r => r.key === "snip:" + s.name) || snippetRow(s)));
      else if (s.query) out.push({ key: "snip:" + s.name, title: (s.title || s.name) + (rest ? "  “" + rest + "”" : ""), tag: "snip", glyph: "\uf0ea",
                                   subtitle: "snippet" + (s.preview ? "  ·  " + (rest ? s.preview.split("{query}").join(rest) : s.preview) : ""), run: () => root.pasteSnippet(s.name, rest) });
      break;
    }
    for (const l of handy.links || []) {
      if ((l.keyword || "").toLowerCase() !== w) continue;
      if (rest === null) out.push(Object.assign({ bare: true }, quicklinks.find(r => r.key === "link:" + l.name) || linkRow(l)));
      else if (rest) out.push({ key: "link:" + l.name, title: (l.title || l.name) + "  “" + rest + "”", tag: "link", glyph: "\uf0c1",
                                subtitle: linkPreview(l, rest), run: () => root.openLink(l.name, rest) });
      else out.push(Object.assign({ key: "link:" + l.name, title: l.title || l.name, tag: "link", glyph: "\uf0c1",
                                    subtitle: "Type what to look for" + (l.home ? "  ·  Return opens " + shortLink(l.home, 40) : "") },
                                  l.home ? { run: () => root.openLink(l.name, "") } : { fill: text, run: () => {} }));
      break;
    }
    return out;
  }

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
      ? row(u.title || u.name || u.what, a.said + "  ·  the bodge " + u.name + (u.kept ? "" : ", not kept, so the key does nothing yet") + (u.last ? "  ·  last " + u.last : ""), () => BodgeState.show(u.name))
      : row(cap(u.what) || a.said, a.said + "  ·  " + (u.from === "verb" ? "a shared verb" + (u.now && u.now.what ? ", here " + u.now.what : "")
                                       : u.from === "vim" ? "the vim layer, in Normal mode" + (u.active ? " (on now)" : "") : "the desktop's own"), sheet));
  }

  readonly property var all: [...page, ...commands, ...workspaces, ...surfaces, ...later, ...bodges, ...apps]
}
