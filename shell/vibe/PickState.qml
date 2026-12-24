pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs
import qs.bus

// Pointing: the HUD's "this one". While `active`, Picker.qml covers the screen
// and whatever is under the pointer is worked out here, innermost thing first:
// a piece of the shell (the QML item, and which components it sits in), an
// element of a page or Electron window (asked of the page over the bus), or
// just a window. A click keeps it as `picked`, which goes with the next
// request to the agent (AgentState.ask) as words and a picture.
Singleton {
  id: root
  property bool active: false
  property bool fromHud: false
  property var scene: null           // `vibe scene`: layers and windows, front first
  property var target: null          // under the pointer: { kind, label, x, y, w, h, ... }
  property var picked: null
  property real px: 0
  property real py: 0
  readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/vibeos"
  readonly property string cropPath: runDir + "/pick.png"
  readonly property string vibe: Quickshell.shellDir + "/../bin/vibe"

  // Shell windows that can be looked into, by layer namespace.
  property var windows: ({})
  function register(ns: string, win: var): void { windows[ns] = win; }
  readonly property var files: ({
    "vibeos-bar": "shell/layouts/PanelBar.qml, shell/modules/MacBarContent.qml",
    "vibeos-dock": "shell/layouts/Dock.qml",
    "vibeos-wallpaper": "shell/layouts/Wallpaper.qml (drawn by design/apply from shell/tokens.json)"
  })
  readonly property var names: ({ "vibeos-bar": "Menu bar", "vibeos-dock": "Dock", "vibeos-wallpaper": "Wallpaper" })

  function start(): void {
    if (active) return;
    fromHud = AgentState.open;
    AgentState.open = false;
    scene = null; target = null;
    active = true;
    sceneProc.running = true;
  }
  function cancel(): void {
    active = false; target = null;
    if (fromHud) AgentState.open = true;
  }
  function choose(): void {
    if (!target) return;
    picked = target;
    active = false; target = null;
    crop.start();       // once the outline is off the screen; then the HUD opens
  }
  function drop(): void { picked = null; }

  Process {
    id: sceneProc
    command: [root.vibe, "scene"]
    stdout: StdioCollector { onStreamFinished: { try { root.scene = JSON.parse(text); root.move(root.px, root.py); } catch (e) { root.cancel(); } } }
  }
  Timer { id: crop; interval: 90; onTriggered: {
    const p = root.picked, s = root.scene ? root.scene.screen : [1920, 1200];
    const w = Math.round(Math.max(p.w + 120, 320)), h = Math.round(Math.max(p.h + 120, 200));
    const x = Math.max(0, Math.min(Math.round(p.x + p.w / 2 - w / 2), s[0] - w)), y = Math.max(0, Math.min(Math.round(p.y + p.h / 2 - h / 2), s[1] - h));
    shot.command = [root.vibe, "shot", "-g", `${x},${y} ${Math.min(w, s[0])}x${Math.min(h, s[1])}`, root.cropPath];
    shot.running = true;
  } }
  Process { id: shot; onExited: AgentState.open = true }

  // --- what is under the pointer -------------------------------------------
  function inside(r, x, y): bool { return x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h; }
  function move(x: real, y: real): void {
    px = x; py = y;
    if (!active || !scene) return;
    for (const l of scene.layers) {
      if (l.level < 2 || !inside(l, x, y) || !windows[l.ns]) continue;
      const t = shellAt(l, x, y);
      if (t) { target = t; return; }
    }
    for (const c of scene.windows) {
      if (!inside(c, x, y)) continue;
      const e = Apps.entry(c.class), name = e ? e.name : c.class;
      const base = { kind: "window", label: name + " window", x: c.x, y: c.y, w: c.w, h: c.h, app: c.class, address: c.address, private: c.private };
      if (c.surface && !c.private) {
        // Keep showing the element found last while the page answers for this spot.
        if (!(target && target.kind === "page" && target.address === c.address)) target = base;
        askPage(c, x, y);
      } else target = base;
      return;
    }
    const l = scene.layers.find(l => l.level < 2 && inside(l, x, y));
    target = l ? { kind: "shell", label: names[l.ns] || l.ns, x: l.x, y: l.y, w: l.w, h: l.h, layer: l.ns, file: files[l.ns] || "", chain: [] } : null;
  }

  // A piece of the shell: the innermost item there, if anything is drawn at
  // that spot (a dock's window is bigger than the dock).
  function shellAt(l, x, y) {
    const win = windows[l.ns], top = win.contentItem;
    let cur = top, cx = x - l.x, cy = y - l.y, chain = [], text = "", drawn = l.ns === "vibeos-bar";
    for (;;) {
      const c = cur.childAt(cx, cy);
      if (!c) break;
      const p = cur.mapToItem(c, cx, cy);
      cur = c; cx = p.x; cy = p.y;
      const m = /^([A-Z]\w*?)_QMLTYPE_\d+/.exec(String(cur));
      if (m && chain[0] !== m[1]) chain.unshift(m[1]);
      if (cur instanceof Text || cur instanceof Image || (cur instanceof Rectangle && cur.color.a > 0.05)) drawn = true;
      if (typeof cur.text === "string" && cur.text.trim()) text = cur.text.trim();
      else if (typeof cur.label === "string" && cur.label) text = cur.label;
    }
    if (cur === top || !drawn) return null;
    // Outline something big enough to see: a glyph's own box can be a few pixels.
    let box = cur;
    while (box.parent && box.parent !== top && (box.width < 14 || box.height < 12)) box = box.parent;
    const o = box.mapToItem(top, 0, 0);
    if (!text) text = textIn(box, 3);      // a click area laid over its own label
    const inner = chain.length > 1 ? chain[0] : "";      // the outermost is the layer's whole content
    const what = names[l.ns] || l.ns, shown = text && text.length <= 40 && !/[-]/.test(text) ? `“${text}”` : inner;
    return { kind: "shell", label: shown ? `${what} › ${shown}` : what, x: l.x + o.x, y: l.y + o.y, w: box.width, h: box.height,
             layer: l.ns, file: files[l.ns] || "", chain: chain, text: text.slice(0, 80) };
  }

  function textIn(item, depth): string {
    if (item instanceof Text && item.visible && item.text.trim()) return item.text.trim();
    if (depth > 0) for (const c of item.children) { const t = textIn(c, depth - 1); if (t) return t; }
    return "";
  }

  // An element of a page: the page is asked (a self-contained snippet, so pages
  // opened before this existed answer too). Window coordinates in, window
  // coordinates out; the page's zoom is the window's width over its own.
  property string req: ""
  property var pending: null
  function askPage(c, x, y): void {
    pending = { c: c, x: x, y: y };
    if (!throttle.running) throttle.start();
  }
  Timer { id: throttle; interval: 45; onTriggered: {
    const p = root.pending; root.pending = null;
    if (!p || !root.active) return;
    root.req = "pick" + Date.now();
    Bus.send({ v: Bus.version, type: "eval", id: p.c.surface.id, req: root.req,
               code: `(${root.finder})(${p.x - p.c.x}, ${p.y - p.c.y}, ${p.c.w}, ${p.c.h}, ${p.c.surface.kind !== "chat"})` });
    root.asked = p.c;
  } }
  property var asked: null
  readonly property string finder: `function (wx, wy, ww, wh, withText) {
    const z = ww / innerWidth || 1, top = wh - innerHeight * z, vx = wx / z, vy = (wy - top) / z;
    if (vy < 0) return null;
    let el = document.elementFromPoint(vx, vy);
    for (let i = 0; el && el.shadowRoot && i < 8; i++) { const d = el.shadowRoot.elementFromPoint(vx, vy); if (!d || d === el) break; el = d; }
    if (!el || el === document.documentElement || el === document.body) return null;
    const one = e => {
      if (e.id && /^[A-Za-z][\\w-]*$/.test(e.id) && document.querySelectorAll("#" + e.id).length === 1) return "#" + e.id;
      const c = [...e.classList].filter(k => /^[A-Za-z][\\w-]{1,40}$/.test(k)).slice(0, 2);
      return e.localName + (c.length ? "." + c.join(".") : "");
    };
    const parts = [];
    for (let e = el, i = 0; e && e.nodeType === 1 && i < 4; e = e.parentElement, i++) { const p = one(e); parts.unshift(p); if (p[0] === "#") break; }
    const r = el.getBoundingClientRect(), s = getComputedStyle(el);
    // In a chat app nothing that could be a message's words leaves the page: only a control's own name.
    const role = el.getAttribute("role") || "", control = /^(button|input|select|textarea|svg)$/.test(el.localName) || /button|tab|menuitem|switch/.test(role);
    const name = withText || control ? el.getAttribute("aria-label") || el.getAttribute("title") || el.getAttribute("alt") || "" : "";
    const text = withText ? (el.innerText || el.value || "").trim().replace(/\\s+/g, " ").slice(0, 60) : "";
    return { rect: [r.left * z, top + r.top * z, r.width * z, r.height * z], tag: el.localName, selector: parts.join(" > "),
             role: role, name: name.slice(0, 60), text: text, size: [Math.round(r.width), Math.round(r.height)],
             style: { color: s.color, background: s.backgroundColor, font: s.fontSize + " " + s.fontFamily.split(",")[0], radius: s.borderRadius } };
  }`
  Connections {
    target: Bus
    function onEvalResult(m) {
      if (m.req !== root.req || !root.active || !root.asked) return;
      const c = root.asked, v = m.ok ? m.value : null;
      if (!root.inside(c, root.px, root.py)) return;
      if (!v || !v.rect) return;       // the window's own toolbar, or nothing there: the window stays outlined
      const e = Apps.entry(c.class), web = c.surface.surface.startsWith("web:");
      const app = web ? c.surface.surface.slice(4).replace(/^www\./, "") : e ? e.name : c.class;
      const words = v.name || v.text;
      const what = words ? `“${words.length > 30 ? words.slice(0, 28) + "…" : words}”` : v.role || v.tag;
      root.target = { kind: "page", label: `${app} › ${what}`, x: c.x + v.rect[0], y: c.y + v.rect[1], w: v.rect[2], h: v.rect[3],
                      app: c.class, address: c.address, surface: c.surface.surface, id: c.surface.id, tag: v.tag, selector: v.selector,
                      role: v.role, name: v.name, text: v.text, size: v.size, style: v.style };
    }
  }
}
