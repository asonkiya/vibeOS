// vibeOS in the browser. Connects to the vibeOS bus through the native host
// (bus/native-host, INTEROP.md) and applies site styles pushed from the
// desktop: {"v":0,"type":"style","surface":"web:<host>","css":"..."}. A style
// applies to that host and its subdomains, in every tab and web-app window,
// without reloading the page; css "" removes it. browser/vibeos-styles pushes
// browser/styles/<host>.css on every save.

const HOST = "com.vibeos.bus";
const styles = new Map();     // host -> css (the last one pushed)
const applied = new Map();    // tabId -> [{ host, css }] what is in that tab now
let port = null;

function hostOf(url) {
  try { return new URL(url).hostname; } catch { return ""; }
}
function matches(tabHost, host) {
  return tabHost === host || tabHost.endsWith("." + host);
}

async function setTab(tab) {
  if (!tab.id || !/^https?:/.test(tab.url || "")) return;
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

function onMessage(msg) {
  if (msg.type === "style" && typeof msg.surface === "string" && msg.surface.startsWith("web:")) {
    styles.set(msg.surface.slice(4), msg.css || "");
    chrome.storage.local.set({ styles: Object.fromEntries(styles) });
    setAllTabs();
  }
}

function connect() {
  port = chrome.runtime.connectNative(HOST);
  port.onMessage.addListener(onMessage);
  port.onDisconnect.addListener(() => {
    port = null;
    setTimeout(connect, 3000);   // the bus isn't up yet, or restarted
  });
  // Ask for the current styles (vibeos-styles answers with one style message each).
  port.postMessage({ v: 0, type: "style-sync" });
}

// A page loading drops what was inserted: put it back.
chrome.tabs.onUpdated.addListener((id, change, tab) => {
  if (change.status === "loading") { applied.delete(id); setTab(tab); }
});
chrome.tabs.onRemoved.addListener(id => applied.delete(id));

// Styles survive the bus being down (and the service worker restarting).
chrome.storage.local.get("styles").then(({ styles: saved }) => {
  for (const [h, css] of Object.entries(saved || {})) if (!styles.has(h)) styles.set(h, css);
  setAllTabs();
  connect();
});
