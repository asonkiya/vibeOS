pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick
import qs
import qs.bodge

// The notification daemon (org.freedesktop.Notifications) and what the shell
// shows of it: `banners`, the ones on screen now, and `history`, everything
// not yet dismissed, for the Notification Center. A banner leaving the screen
// does not dismiss it (as on macOS: it waits in the Center). Do Not Disturb
// keeps banners off screen; critical ones still show.
Singleton {
  id: root

  property alias dnd: persist.dnd
  property alias centerOpen: persist.centerOpen
  PersistentProperties {
    id: persist
    reloadableId: "notifications"
    property bool dnd: false
    property bool centerOpen: false
  }

  readonly property var history: server.trackedNotifications.values.slice().reverse()   // newest first
  property var banners: []          // [{ n: Notification, at: ms }]
  // When each notification arrived (ms), by id; the server doesn't keep it.
  property var arrived: ({})

  // Newest first, grouped by app: [{ app, icon, items: [Notification] }].
  readonly property var groups: {
    const out = [], byApp = {};
    for (const n of history) {
      const k = n.appName || "Other";
      if (!byApp[k]) { byApp[k] = { app: k, icon: n.appIcon, items: [] }; out.push(byApp[k]); }
      byApp[k].items.push(n);
    }
    return out;
  }

  function banner(n): void {
    banners = [{ n: n, at: Date.now() }, ...banners.filter(b => b.n !== n)].slice(0, Theme.notifyMaxBanners);
  }
  function unbanner(n): void { banners = banners.filter(b => b.n !== n); }
  function dismiss(n): void { unbanner(n); n.dismiss(); }
  function clearAll(): void { for (const n of server.trackedNotifications.values.slice()) n.dismiss(); banners = []; }
  // The notification's default action if it has one, then it's done. A bodge
  // that stopped (`vibe run`) says which run in a hint: the click opens the
  // Bodges window on it. Without the hint, "Bodge stopped: TITLE" from the app
  // "Bodges" opens that bodge's newest run.
  function activate(n): void {
    const h = (n.hints || {})["x-vibeos-bodge-run"], m = typeof h === "string" && h.match(/^([A-Za-z0-9_.-]+)\/(\d{1,16})$/);
    const a = n.actions.find(a => a.identifier === "default");
    if (m) BodgeState.openRun(m[1], m[2]);
    else if (a) a.invoke();
    else if (n.appName === "Bodges") BodgeState.openStopped(n.summary || "");
    dismiss(n);
  }
  function ago(n): string {
    const s = (Date.now() - (arrived[n.id] || Date.now())) / 1000;
    return s < 60 ? "now" : s < 3600 ? `${Math.floor(s / 60)}m ago` : `${Math.floor(s / 3600)}h ago`;
  }

  NotificationServer {
    id: server
    keepOnReload: true            // a shell reload must not lose them
    actionsSupported: true
    bodyMarkupSupported: true
    bodyHyperlinksSupported: true
    imageSupported: true
    persistenceSupported: true
    onNotification: n => {
      n.tracked = true;
      if (n.lastGeneration) return;          // re-sent after a reload: already seen
      root.arrived = Object.assign({}, root.arrived, { [n.id]: Date.now() });
      if (!root.dnd || n.urgency === NotificationUrgency.Critical) root.banner(n);
      n.closed.connect(() => root.unbanner(n));
    }
  }

  IpcHandler {
    target: "notifications"
    function toggleCenter(): void { root.centerOpen = !root.centerOpen; }
    function closeCenter(): void { root.centerOpen = false; }
    function setDnd(on: bool): void { root.dnd = on; }
    function clear(): void { root.clearAll(); }
    function state(): string {
      return JSON.stringify({ dnd: root.dnd, center: root.centerOpen, banners: root.banners.length,
                              history: root.history.map(n => `${n.appName}: ${n.summary}`) });
    }
  }
}
