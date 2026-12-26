pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The vibe HUD's model: agent/vibe-agent's feed file, the change list, and
// whether the last shell reload failed. The agent runs detached and writes
// the feed, so a reload (which its own edits cause) loses nothing.
Singleton {
  id: root
  readonly property string bin: Quickshell.shellDir + "/../agent/vibe-agent"
  readonly property string feedPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/vibeos/agent.jsonl"

  // Kept across reloads, so the HUD can be restyled (by the agent) while open.
  property alias open: persist.open
  property alias draft: persist.draft
  property alias tab: persist.tab          // thread | changes
  PersistentProperties {
    id: persist
    reloadableId: "vibeAgent"
    property bool open: false
    property string draft: ""
    property string tab: "thread"
  }

  readonly property var feed: file.text().split("\n").filter(l => l).map(l => {
    try { return JSON.parse(l); } catch (e) { return null; }
  }).filter(e => e)

  readonly property bool running: {
    let r = false;
    for (const e of feed) {
      if (e.t === "ask") r = true;
      else if (e.t === "done" || (e.t === "error" && !e.busy)) r = false;
    }
    return r;
  }
  // What the agent is doing now, in a few words: few enough to fit beside the
  // HUD's title (the header doesn't elide it).
  readonly property string status: {
    if (!running) return "";
    const e = feed[feed.length - 1];
    const s = e.t === "tool" ? `${e.verb} ${(e.what || "").split("/").pop()}`
            : e.t === "act" ? (`${e.cmd} ${(e.what || "").split(" ")[0]}`.length <= 12 ? `${e.cmd} ${(e.what || "").split(" ")[0]}` : e.cmd)
            : e.t === "act-end" ? "working" : e.t === "say" ? "thinking" : e.t === "bodge" ? "made a bodge" : "starting";
    return s.length > 13 ? s.slice(0, 12) + "…" : s;
  }
  // Whether the run the feed says is going is still alive (a run killed outright
  // writes no `done`): agent/vibe-agent keeps its pid in agent.pid while it runs.
  // The HUD's status and the thread's "…" need it.
  property bool alive: true
  onRunningChanged: if (running) alive = true
  Process {
    id: pidCheck
    command: ["sh", "-c", 'p=$(cat "$1" 2>/dev/null) && [ -n "$p" ] && kill -0 "$p" 2>/dev/null', "sh", (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/vibeos/agent.pid"]
    onExited: code => root.alive = code === 0
  }
  Timer { interval: 2000; repeat: true; triggeredOnStart: true; running: root.running; onTriggered: { pidCheck.running = false; pidCheck.running = true; } }
  // Set by a failed reload. The old shell keeps running when one fails, so
  // this lives until the next good reload replaces everything.
  property string reloadError: ""
  // Quickshell reports a chain of "Type X unavailable"; the last line is the cause.
  readonly property string reloadCause: reloadError.trim().split("\n").pop().replace(/^\s*caused by @?/, "")
  property var changes: []
  readonly property var lastCommit: {
    for (let i = feed.length - 1; i >= 0; i--) if (feed[i].t === "done" && feed[i].commit) return feed[i].commit;
    return "";
  }

  function toggle(): void { open = !open; }
  // What the owner pointed at (PickState.picked) goes along as a file the agent reads.
  readonly property string pickPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/vibeos/pick.json"
  FileView { id: pickFile; path: root.pickPath; printErrors: false }
  function ask(prompt: string): void {
    if (!prompt.trim() || running) return;
    if (PickState.picked) {
      pickFile.setText(JSON.stringify(Object.assign({ crop: PickState.cropPath }, PickState.picked)));
      Quickshell.execDetached([bin, "ask", "--pick", pickPath, prompt.trim()]);
      PickState.drop();
    } else Quickshell.execDetached([bin, "ask", prompt.trim()]);
    draft = ""; tab = "thread";
  }
  function newThread(): void { Quickshell.execDetached([bin, "new"]); }
  function undo(sha: string): void { Quickshell.execDetached([bin, "undo", sha]); }
  // The agent's last commit in this thread, if it hasn't been undone.
  readonly property string undoable: lastCommit && !(changes.find(c => c.short === lastCommit) || {}).reverted ? lastCommit : ""
  function undoLast(): void { if (undoable) undo(undoable); }
  function fix(): void {
    ask(`The last edit broke the shell, it didn't load. Quickshell said:\n${reloadError}\nFix it.`);
  }
  function refresh(): void { log.running = true; }

  FileView {
    id: file
    path: root.feedPath
    watchChanges: true
    blockLoading: true
    printErrors: false
    onFileChanged: reload()
  }
  onFeedChanged: {
    const e = feed[feed.length - 1];
    if (!e || e.t === "done" || e.t === "undo") refresh();
  }

  // The feed file may not exist yet, and a missing file can't be watched.
  Process { command: [root.bin, "touch"]; running: true; onExited: { file.reload(); root.refresh(); } }
  Process {
    id: log
    command: [root.bin, "log", "20"]
    stdout: StdioCollector { onStreamFinished: { try { root.changes = JSON.parse(text); } catch (e) {} } }
  }

  Connections {
    target: Quickshell
    function onReloadFailed(errorString) { root.reloadError = errorString; }
  }

  IpcHandler {
    target: "vibe"
    function toggle(): void { root.toggle(); }
    function close(): void { root.open = false; }
    function pick(): void { PickState.start(); }
    // Text the next request is about (plumbing's "Ask vibe about it", a bodge's `ask`).
    function quote(text: string): void {
      const t = text.trim().replace(/\s+/g, " ");
      PickState.picked = { kind: "text", label: "“" + (t.length > 40 ? t.slice(0, 38) + "…" : t) + "”", text: text };
      root.open = true;
    }
    function pickState(): string { return JSON.stringify({ active: PickState.active, target: PickState.target, picked: PickState.picked }); }
    function pickAt(x: real, y: real): void { PickState.move(x, y); }
    function ask(prompt: string): void { root.ask(prompt); root.open = true; }
    function undoLast(): void { root.undoLast(); }
    function state(): string {
      return JSON.stringify({ open: root.open, running: root.running, status: root.status,
                              reloadError: root.reloadError, events: root.feed.length });
    }
  }
}
