pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs
import qs.bus

// The shell's side of plumbing (plumb/plumb.py, `vibe plumb`): what a piece of
// text is and what can be done with it, as launcher items. Views set `text`
// (and `cwd`, where a relative path or a commit hash should be looked for) and
// read `thing` and `items`; the answer comes a moment later.
Singleton {
  id: root
  readonly property string vibe: Quickshell.shellDir + "/../bin/vibe"
  property string text: ""
  property string cwd: ""
  property var thing: null          // { kind, title, fields }
  property var items: []            // launcher items, one per verb, the first what Return does
  property string answered: ""      // the text `thing` is about

  // A terminal in front: its directory is where to look.
  readonly property string frontCwd: {
    const f = Bus.focused;
    return f && f.record && typeof f.record.cwd === "string" ? f.record.cwd : "";
  }
  onTextChanged: { if (text.trim()) wait.restart(); else { thing = null; items = []; answered = ""; } }
  Timer { id: wait; interval: 60; onTriggered: { ask.asking = root.text; ask.running = false; ask.running = true; } }
  Process {
    id: ask
    property string asking: ""
    command: [root.vibe, "plumb", ...(root.cwd || root.frontCwd ? ["--cwd", root.cwd || root.frontCwd] : []), "--", asking]
    stdout: StdioCollector {
      onStreamFinished: {
        if (ask.asking !== root.text) return;
        let r = null;
        try { r = JSON.parse(text); } catch (e) {}
        root.answered = ask.asking;
        root.thing = r ? r.thing : null;
        root.items = r ? r.verbs.map(v => ({ title: v.label, subtitle: "", tag: r.thing.kind, glyph: v.glyph || "", verb: v.id,
                                             run: () => root.run(ask.asking, v.id) })) : [];
      }
    }
  }
  function run(text: string, verb: string): void {
    Quickshell.execDetached([vibe, "plumb", ...(cwd || frontCwd ? ["--cwd", cwd || frontCwd] : []), "--do", verb, "--", text]);
  }
}
