pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs
import qs.bus
import qs.compositor

// The activity log (INTEROP-desk.md): which app and window was in front, and
// when, appended to $XDG_STATE_HOME/desk/activity.tsv in desk's format, so
// desk's `yarn activity` reads it (ACTIVITY_LOG=<file>) and `vibe activity`
// shows it. Personal data: it stays on this machine, never in the repo.
// A shell reload carries the state over (PersistentProperties), so editing
// the shell writes nothing; a new shell process writes `start`, and
// compositor/restart-shell.sh writes `stop` before it kills the shell.
Singleton {
  id: root
  readonly property string path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/desk/activity.tsv"
  readonly property int idleSeconds: 180     // desk's IDLE

  readonly property var top: ToplevelManager.activeToplevel
  readonly property string appId: top ? top.appId : ""
  readonly property string title: top ? top.title : ""
  onAppIdChanged: changed()
  onTitleChanged: changed()

  PersistentProperties {
    id: st
    reloadableId: "activity"
    property bool started: false
    property string pair: ""       // app id + tab + title last written
    property bool idle: false      // an idle line is the last thing written
    property bool locked: false
    property bool hidden: false    // a private window is in front (an idle line stands for it)
    // After a reload's values are back (they aren't yet in Component.onCompleted).
    onLoaded: {
      if (started) return;
      started = true;
      root.line(new Date(), "start", "", "", "", "");
      root.changed();
    }
  }

  function stamp(d): string {
    const p = n => String(n).padStart(2, "0");
    const off = -d.getTimezoneOffset(), a = Math.abs(off);
    return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`
         + (off < 0 ? "-" : "+") + p(Math.floor(a / 60)) + p(a % 60);
  }
  function clean(s): string { return String(s || "").replace(/[\t\r\n]+/g, " "); }
  // time, event, app_id, app, mode, title, surface (the bus surface in front,
  // e.g. web:www.youtube.com; an additive seventh column).
  function line(d, event: string, id: string, app: string, title: string, surface: string): void {
    out([stamp(d), event, clean(id), clean(app), Config.pref("wheelMode", "normal"), clean(title), clean(surface)].join("\t") + "\n");
  }
  // Private windows are never logged (INTEROP-desk.md): browsers mark them in
  // the title, and the owner's own phrases live in $XDG_CONFIG_HOME/desk/private.txt.
  readonly property var privatePhrases: (privateFile.text() || "").split("\n").map(l => l.trim().toLowerCase()).filter(l => l)
  FileView {
    id: privateFile
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/desk/private.txt"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }
  // The bus surface showing this window's page: a page whose own title the
  // window title starts with (no guessing, unlike Bus.focused), or the tmux
  // session a terminal in front shows (apps/vibeos-tmux checks the process).
  function surfaceOf(t: string): string {
    const id = Object.keys(Bus.surfaces).find(i => {
      const s = Bus.surfaces[i], r = Bus.records[i];
      if (s.surface && s.surface.startsWith("tmux:")) return !!s.focused;
      return s.surface && r && r.title && t.startsWith(r.title) && Bus.ownsActiveWindow(s);
    });
    return id ? Bus.surfaces[id].surface : "";
  }
  function isPrivate(t: string): bool {
    if (/Private Browsing|\(Incognito\)|InPrivate/.test(t)) return true;
    // The agent's desktop is the agent's doing, not the owner's.
    if (Compositor.agentActive) return true;
    // Chrome on Wayland doesn't mark incognito windows, and the extension
    // never sees them: a Chrome window whose page isn't on the bus counts as
    // private (so do chrome:// pages, and everything while the bus is down).
    if (/chrome|chromium/i.test(appId) && !surfaceOf(t)) return true;
    const low = t.toLowerCase();
    return privatePhrases.some(p => low.includes(p));
  }
  function focusLine(d): void {
    if (appId && isPrivate(title)) {
      // One idle line, then nothing until another window is in front.
      if (!st.hidden && !st.idle) line(d, "idle", "", "", "", "");
      st.hidden = true; st.pair = appId + "\t" + title;
      return;
    }
    st.hidden = false;
    if (!appId) { line(d, "desktop", "", "", "", ""); st.pair = ""; return; }
    const e = Apps.entry(appId), name = e ? e.name : appId;
    // "<page> - YouTube - Google Chrome" -> "<page> - YouTube": macOS window
    // titles don't carry the app's name, and desk's title rules expect that.
    const t = title.endsWith(" - " + name) ? title.slice(0, -(name.length + 3)) : title;
    line(d, "focus", appId, name, t, surfaceOf(title));
    st.pair = appId + "\t" + title;
  }

  // Window changes wait a moment so the bus has the page's new record
  // (records sync every second) and the surface column is right; a burst of
  // title changes writes once, stamped at the first.
  property var changedAt: null
  function changed(): void {
    if (!settle.running) { changedAt = new Date(); settle.start(); }
  }
  Timer {
    id: settle
    interval: 1200
    onTriggered: {
      if (st.locked || idle.isIdle) return;                       // written on resume
      const pair = root.appId ? root.appId + "\t" + root.title : "";
      if (pair !== st.pair || st.idle) { root.focusLine(root.changedAt || new Date()); st.idle = false; }
    }
  }

  // No input for idleSeconds, unless something holds the display awake (a
  // playing video): `idle`, stamped when the input stopped.
  IdleMonitor {
    id: idle
    timeout: root.idleSeconds
    respectInhibitors: true
    onIsIdleChanged: {
      if (st.locked) return;
      if (isIdle) {
        if (!st.idle && !st.hidden) root.line(new Date(Date.now() - root.idleSeconds * 1000), "idle", "", "", "", "");
        st.idle = true;
      } else {
        root.focusLine(new Date()); st.idle = false;
      }
    }
  }

  // A suspended machine (or VM) freezes this timer: a gap means time passed
  // asleep, which is idle from the last tick.
  property real lastTick: Date.now()
  Timer {
    interval: 5000; running: true; repeat: true
    onTriggered: {
      const now = Date.now();
      if (now - root.lastTick > 30000 && !st.locked && !st.idle && !st.hidden) {
        root.line(new Date(root.lastTick), "idle", "", "", "", "");
        root.focusLine(new Date(now));
      }
      root.lastTick = now;
    }
  }

  // One `cat >> file` per shell: one write per line, in order.
  property var queue: []
  function out(s: string): void {
    queue.push(s);
    if (writer.running) flush();
  }
  function flush(): void {
    for (const s of queue) writer.write(s);
    queue = [];
  }
  Process {
    id: writer
    command: ["sh", "-c", 'mkdir -p "$(dirname "$1")" && exec cat >> "$1"', "sh", root.path]
    stdinEnabled: true
    running: true
    onStarted: root.flush()
    onExited: restart.start()
  }
  Timer { id: restart; interval: 2000; onTriggered: writer.running = true }

  Component.onCompleted: Health.report("activity", root.path)

  IpcHandler {
    target: "activity"
    // compositor/lock.sh: nothing is written while the screen is locked.
    function lock(): void {
      if (st.locked) return;
      if (!st.idle && !st.hidden) root.line(new Date(), "idle", "", "", "", "");
      st.locked = true; st.idle = true;
    }
    function unlock(): void {
      if (!st.locked) return;
      st.locked = false;
      root.focusLine(new Date()); st.idle = false;
    }
    function state(): string {
      return JSON.stringify({ path: root.path, writing: writer.running, idle: st.idle, locked: st.locked, app: root.appId, title: root.title });
    }
  }
}
