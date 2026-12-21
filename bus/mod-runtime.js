// The vibeOS mod runtime. Runs once in every web page (the extension's user
// script world) and every Electron window (apps/vibeos-electron), before any
// mod. It makes the page a bus surface: by default kind "page" with its title
// and URL; a mod's adapter replaces that with its own kind, actions and record
// (INTEROP announce/record). The host provides globalThis.__vibeosSend(msg) to
// reach the bus and calls __vibeos.invoke(action, args) for invokes.
//
// A mod (mods/<host>.js, mods/app/<id>.js) is wrapped by bus/vibeos-mods and
// sees `vibeos`:
//   vibeos.adapter({ kind, actions: { name(args) {...} }, record() { return {...} } })
//   vibeos.onCleanup(fn)    undo what the mod did (it runs when the file is saved again or deleted)
//   vibeos.send(msg)        anything else on the bus
(() => {
  if (globalThis.__vibeos) return;
  const adapters = {};        // mod name -> adapter
  const cleanups = {};        // mod name -> () => void
  let last = "";

  function merged() {
    const list = Object.values(adapters);
    const a = list[list.length - 1];
    const actions = {};
    for (const x of list) Object.assign(actions, x.actions || {});
    let record = { title: document.title, url: location.href };
    for (const x of list) {
      try { if (x.record) Object.assign(record, x.record()); } catch (e) { record.error = String(e); }
    }
    return { kind: (a && a.kind) || "page", actions, record };
  }

  const V = globalThis.__vibeos = {
    adapters, cleanups,
    send(msg) { try { globalThis.__vibeosSend && globalThis.__vibeosSend(msg); } catch {} },
    // Tell the host what this page is now, if anything changed (or `force`).
    sync(force) {
      const m = merged();
      const msg = { type: "adapter", kind: m.kind, actions: Object.keys(m.actions), record: m.record,
                    focused: document.hasFocus() && document.visibilityState === "visible" };
      const s = JSON.stringify(msg);
      if (force || s !== last) { last = s; V.send(msg); }
    },
    async invoke(action, args) {
      const fn = merged().actions[action];
      if (!fn) return { ok: false, error: `no action "${action}"` };
      try {
        const value = await fn(args || {});
        setTimeout(() => V.sync(), 50);
        return { ok: true, value: value === undefined ? null : value };
      } catch (e) { return { ok: false, error: String(e) }; }
    },
  };
  setInterval(() => V.sync(), 1000);
  addEventListener("focus", () => V.sync());
  addEventListener("blur", () => V.sync());
  document.addEventListener("visibilitychange", () => V.sync());
  addEventListener("pagehide", () => V.send({ type: "gone" }));
  V.sync(true);
})();
