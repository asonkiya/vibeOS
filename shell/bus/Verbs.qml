pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs
import qs.compositor

// The verbs every app shares (verbs.json, which says how one is resolved):
// "next" is the next chapter while reading, the next unread chat in a chat app,
// the next tmux window in a terminal, the next tab anywhere else. One key each.
Singleton {
  id: root
  readonly property var table: { try { return JSON.parse(file.text()); } catch (e) { return {}; } }
  FileView { id: file; path: Qt.resolvedUrl("verbs.json"); blockLoading: true; watchChanges: true; onFileChanged: reload() }
  readonly property var names: Object.keys(table).filter(k => !k.startsWith("_"))
  readonly property string vibe: Quickshell.shellDir + "/../bin/vibe"

  // What `verb` would do right now: { how: "action"|"pipe"|"keys"|"none", what }.
  function resolve(verb: string): var {
    const t = table[verb], f = Bus.focused, top = ToplevelManager.activeToplevel;
    if (!t) return { how: "none", what: "" };
    if (f) {
      const acts = ((Kinds.table[f.kind] || {}).actions) || {};
      const a = (f.actions || []).find(n => acts[n] && acts[n].verb === verb);
      if (a) return { how: "action", what: a, id: f.id };
      if (t.pipe && /^(web|app):/.test(f.surface || "") && f.kind !== "native") return { how: "pipe", what: t.pipe.replace(/\{id\}/g, f.id) };
    }
    const app = top ? top.appId : "";
    for (const pattern in (t.apps || {})) if (new RegExp(pattern, "i").test(app)) return { how: "keys", what: t.apps[pattern] };
    if (t.keys && app) return { how: "keys", what: t.keys };
    return { how: "none", what: "" };
  }
  function run(verb: string): void {
    const r = resolve(verb);
    if (r.how === "action") Bus.invoke(r.id, r.what);
    else if (r.how === "pipe") Quickshell.execDetached([vibe, "run", r.what]);
    else if (r.how === "keys") Compositor.pressKeys(r.what);
    else { Quickshell.execDetached(["notify-send", (table[verb] || {}).label || verb, "Nothing here to do that with"]); return; }
    // Bodges can hang on a verb (`when: verb later`, plumb/triggers.py).
    Quickshell.execDetached([vibe, "event", "verb:" + verb]);
  }

  IpcHandler {
    target: "verbs"
    function run(verb: string): void { root.run(verb); }
    function resolve(verb: string): string { return JSON.stringify(root.resolve(verb)); }
    function list(): string { return JSON.stringify(root.names); }
  }
}
