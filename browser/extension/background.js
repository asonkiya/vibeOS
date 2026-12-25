// vibeOS in the browser. Connects to the vibeOS bus through the native host
// (bus/native-host, INTEROP.md) and runs the mods bus/vibeos-mods pushes:
//   style  {surface:"web:<host>", css}         CSS for that host and its subdomains
//   script {surface:"web:<host>"|"web:*", js, persist}  JS in the userScripts world
// "web:*" is the mod runtime (bus/mod-runtime.js): every page becomes a bus
// surface (announce/record, id "tab-<n>"), and mods can declare adapters with
// actions. The bus can `invoke` those and `eval` code in a tab (vibe CLI).
// Everything applies live: open tabs get it now, new pages on load.
// Scripts need Chrome's userScripts API ("Allow User Scripts" on the extension).
// The bus also says which hosts are private (bus/private.py): no script is
// registered or run there, nothing a page there sends is passed on, and an
// invoke or eval for such a tab is refused here, whatever the bus let through.

const HOST = "com.vibeos.bus";
const styles = new Map();     // host -> css (the last one pushed)
const applied = new Map();    // tabId -> [{ host, css }] what is in that tab now
const scripts = new Map();    // surface -> { js, persist }
const pages = new Map();      // tabId -> { surface, announce, record } last sent
let privateHosts = [];        // hosts (and their subdomains) nothing may read or drive
let port = null;
const SHIM = "globalThis.__vibeosSend = m => chrome.runtime.sendMessage(m);\n";

function hostOf(url) {
  try { return new URL(url).hostname; } catch { return ""; }
}
function matches(tabHost, host) {
  return host === "*" || tabHost === host || tabHost.endsWith("." + host);
}
// Whether it went out: the worker can be woken by a page before the bus is
// connected, and what didn't go out must not count as sent.
function send(msg) {
  if (!port) return false;
  try { port.postMessage(Object.assign({ v: 0 }, msg)); return true; } catch { return false; }
}
const web = tab => tab.id && /^https?:/.test(tab.url || "");
const isPrivate = url => { const h = hostOf(url); return privateHosts.some(p => h === p || h.endsWith("." + p)); };
const open_ = tab => web(tab) && !isPrivate(tab.url);     // a page scripts may run in

// --- styles ---------------------------------------------------------------
async function setTab(tab) {
  if (!web(tab)) return;
  const h = hostOf(tab.url);
  const want = [...styles].filter(([host, css]) => css && matches(h, host)).map(([host, css]) => ({ host, css }));
  const have = applied.get(tab.id) || [];
  const target = { tabId: tab.id, allFrames: false };
  try {
    for (const s of have) if (!want.some(w => w.host === s.host && w.css === s.css))
      await chrome.scripting.removeCSS({ target, css: s.css, origin: "USER" });
    for (const s of want) if (!have.some(w => w.host === s.host && w.css === s.css))
      await chrome.scripting.insertCSS({ target, css: s.css, origin: "USER" });
    applied.set(tab.id, want);
  } catch (e) {
    // chrome:// pages, the web store, a tab that closed mid-way.
  }
}
async function setAllTabs() {
  for (const tab of await chrome.tabs.query({})) setTab(tab);
}

// --- scripts --------------------------------------------------------------
const US = () => chrome.userScripts;   // undefined until "Allow User Scripts" is on
// The runtime reports to us with runtime.sendMessage, which the userScripts
// world may use only once configured. The switch can be turned on while the
// worker runs, so this is checked before each use, not once at start.
let worldReady = false;
async function ensureWorld() {
  if (worldReady || !US()) return !!US();
  try { await US().configureWorld({ messaging: true }); worldReady = true; } catch {}
  return true;
}
const regId = surface => "vibeos-" + surface.replace(/[^a-z0-9.-]/gi, "_");
const patterns = host => host === "*" ? ["*://*/*"] : [`*://${host}/*`, `*://*.${host}/*`];

async function run(tabId, code, world = "USER_SCRIPT") {
  await ensureWorld();
  const r = await US().execute({ target: { tabId }, js: [{ code: SHIM + code }], world, injectImmediately: true });
  return r && r[0] ? r[0].result : undefined;
}

async function setScript(surface, js, persist) {
  const host = surface.slice(4), id = regId(surface);
  if (!(await ensureWorld())) { console.warn("vibeOS: userScripts unavailable; turn on Allow User Scripts"); return; }
  try { await US().unregister({ ids: [id] }); } catch {}
  if (persist) {
    const except = privateHosts.flatMap(patterns);
    await US().register([{ id, matches: patterns(host), ...(except.length ? { excludeMatches: except } : {}), js: [{ code: SHIM + js }],
                           runAt: host === "*" ? "document_start" : "document_end", world: "USER_SCRIPT" }]);
  }
  for (const tab of await chrome.tabs.query({}))
    if (open_(tab) && matches(hostOf(tab.url), host)) run(tab.id, js).catch(() => {});
}

async function setPrivate(hosts) {
  hosts = hosts.filter(h => typeof h === "string" && /^[a-z0-9.-]+$/.test(h)).sort();
  if (JSON.stringify(hosts) === JSON.stringify(privateHosts)) return;
  privateHosts = hosts;
  chrome.storage.local.set({ privateHosts });
  // Pages already open there keep the runtime until they reload, but nothing
  // they say goes anywhere from now on.
  for (const tab of await chrome.tabs.query({}))
    if (web(tab) && isPrivate(tab.url) && pages.delete(tab.id)) send({ type: "gone", id: "tab-" + tab.id });
  for (const [s, v] of scripts) await setScript(s, v.js, v.persist);
}

// --- surfaces: every page, as the runtime reports it ----------------------
chrome.runtime.onUserScriptMessage?.addListener((msg, sender, reply) => {
  const tab = sender.tab;
  if (!tab || !msg || isPrivate(tab.url)) return;
  const id = "tab-" + tab.id, surface = "web:" + hostOf(tab.url);
  if (msg.type === "gone") { pages.delete(tab.id); send({ type: "gone", id }); return; }
  if (msg.type !== "adapter") { send(msg); return; }   // a mod's own message
  const p = pages.get(tab.id) || {};
  const announce = JSON.stringify({ type: "announce", surface, kind: msg.kind, id, actions: msg.actions, focused: !!msg.focused });
  const record = JSON.stringify({ type: "record", id, kind: msg.kind, record: msg.record });
  const a = announce === p.announce || send(JSON.parse(announce));
  const r = record === p.record || send(JSON.parse(record));
  pages.set(tab.id, { announce: a ? announce : null, record: r ? record : null });
  reply(a && r);   // false: the runtime sends it again
});
chrome.tabs.onRemoved.addListener(id => {
  applied.delete(id);
  // Always: the worker may have restarted since the tab announced itself.
  pages.delete(id);
  send({ type: "gone", id: "tab-" + id });
});

async function tabFor(id) {
  // "tab-<n>", or a surface ("web:github.com": the focused matching tab, else the first).
  if (/^tab-\d+$/.test(id)) return Number(id.slice(4));
  const host = id.replace(/^web:/, "");
  const tabs = (await chrome.tabs.query({})).filter(t => open_(t) && matches(hostOf(t.url), host));
  const focused = [...pages].find(([tid, p]) => tabs.some(t => t.id === tid) && p.announce && JSON.parse(p.announce).focused);
  return focused ? focused[0] : tabs[0] && tabs[0].id;
}
// The tab's address as it is now, not as it was when it announced itself.
async function shut(tabId) {
  try { return isPrivate((await chrome.tabs.get(tabId)).url); } catch { return true; }
}
const PRIVATE = "private: this site is on the private list, nothing may read or drive it";

async function onInvoke(msg) {
  const tabId = await tabFor(msg.id);
  if (!tabId || !US()) return;
  try {
    if (await shut(tabId)) throw PRIVATE;
    const r = await run(tabId, `globalThis.__vibeos ? globalThis.__vibeos.invoke(${JSON.stringify(msg.action)}, ${JSON.stringify(msg.args || {})}) : ({ ok: false, error: "no runtime" })`);
    send({ type: "result", id: "tab-" + tabId, action: msg.action, ok: !!(r && r.ok), value: r && r.value, error: r && r.error, req: msg.req });
  } catch (e) {
    send({ type: "result", id: "tab-" + tabId, action: msg.action, ok: false, error: String(e), req: msg.req });
  }
}

async function onEval(msg) {
  const tabId = await tabFor(msg.id || "");
  const reply = r => send(Object.assign({ type: "eval-result", req: msg.req, id: tabId ? "tab-" + tabId : msg.id }, r));
  if (!tabId) return reply({ ok: false, error: "no such tab" });
  if (await shut(tabId)) return reply({ ok: false, error: PRIVATE });
  if (!US()) return reply({ ok: false, error: "userScripts unavailable: turn on Allow User Scripts for the vibeOS extension" });
  try {
    const value = await run(tabId, msg.code, msg.world === "MAIN" ? "MAIN" : "USER_SCRIPT");
    reply({ ok: true, value: value === undefined ? null : value });
  } catch (e) { reply({ ok: false, error: String(e) }); }
}

// --- the bus ---------------------------------------------------------------
function onMessage(msg) {
  const surf = typeof msg.surface === "string" && msg.surface.startsWith("web:") ? msg.surface : null;
  if (msg.type === "style" && surf) {
    styles.set(surf.slice(4), msg.css || "");
    chrome.storage.local.set({ styles: Object.fromEntries(styles) });
    setAllTabs();
  } else if (msg.type === "script" && surf) {
    scripts.set(surf, { js: msg.js || "", persist: !!msg.persist });
    setScript(surf, msg.js || "", !!msg.persist);
  } else if (msg.type === "private" && Array.isArray(msg.hosts)) {
    setPrivate(msg.hosts);
  } else if (msg.type === "focus" && typeof msg.id === "string" && (msg.id.startsWith("tab-") || msg.id.startsWith("web:"))) {
    // Make it the tab its window shows (`vibe focus`; the compositor brings the window forward).
    tabFor(msg.id).then(async tabId => {
      if (!tabId || await shut(tabId)) return;
      const t = await chrome.tabs.update(tabId, { active: true });
      if (t) chrome.windows.update(t.windowId, { focused: true }).catch(() => {});
    }).catch(() => {});
  } else if (msg.type === "invoke" && typeof msg.id === "string" && (msg.id.startsWith("tab-") || msg.id.startsWith("web:"))) {
    onInvoke(msg);
  } else if (msg.type === "eval" && typeof msg.id === "string" && (msg.id.startsWith("tab-") || msg.id.startsWith("web:"))) {
    onEval(msg);
  }
}

function connect() {
  port = chrome.runtime.connectNative(HOST);
  port.onMessage.addListener(onMessage);
  port.onDisconnect.addListener(() => {
    port = null;
    setTimeout(connect, 3000);   // the bus isn't up yet, or restarted
  });
  // Ask for every current style and script (bus/vibeos-mods answers).
  send({ type: "style-sync" });
  // Pages already running re-announce themselves to the (new) bus.
  pages.clear();
  if (US()) chrome.tabs.query({}).then(tabs => {
    for (const t of tabs) if (open_(t)) run(t.id, "globalThis.__vibeos?.sync(true)").catch(() => {});
  });
}

// Scripts that arrived while "Allow User Scripts" was off: apply them once it's on.
let usSeen = !!US();
setInterval(() => {
  if (usSeen || !US()) return;
  usSeen = true;
  for (const [s, v] of scripts) setScript(s, v.js, v.persist);
}, 3000);

// A page loading drops what was inserted: put it back.
chrome.tabs.onUpdated.addListener((id, change, tab) => {
  if (change.status === "loading") { applied.delete(id); setTab(tab); }
  // Gone to a private page: no runtime runs there to say the old page left.
  if (change.url && isPrivate(change.url)) { pages.delete(id); send({ type: "gone", id: "tab-" + id }); }
});


// Styles survive the bus being down (and the service worker restarting).
chrome.storage.local.get(["styles", "privateHosts"]).then(({ styles: saved, privateHosts: hosts }) => {
  if (Array.isArray(hosts) && !privateHosts.length) privateHosts = hosts;
  for (const [h, css] of Object.entries(saved || {})) if (!styles.has(h)) styles.set(h, css);
  setAllTabs();
  connect();
});
