// The vibeOS mod runtime. Runs once in every web page (the extension's user
// script world) and every Electron window (apps/vibeos-electron), before any
// mod. It makes the page a bus surface: by default kind "page" with its title
// and URL; a mod's adapter replaces that with its own kind, actions and record
// (INTEROP announce/record). The host provides globalThis.__vibeosSend(msg) to
// reach the bus and calls __vibeos.invoke(action, args) for invokes.
//
// A mod (mods/<host>.js, mods/app/<id>.js) is wrapped by bus/vibeos-mods and
// sees `vibeos`:
//   vibeos.adapter({ kind, actions: { name(args) {...} }, record() { return {...} }, active() })
//                           active(), optional: false while the page isn't one (a single-page
//                           app that changes what it shows); the adapter is skipped then
//   vibeos.chapter({...})   a "chapter" adapter for a reading site, with the shared reading
//                           style; see readerAdapter below for the options
//   vibeos.chat({...})      a "chat" adapter (read, chats, open, nextUnread, compose, draft;
//                           never sends); see chatAdapter below
//   vibeos.onCleanup(fn)    undo what the mod did (it runs when the file is saved again or deleted)
//   vibeos.send(msg)        anything else on the bus
(() => {
  if (globalThis.__vibeos) return;
  const adapters = {};        // mod name -> adapter
  const cleanups = {};        // mod name -> () => void
  let last = "";

  function merged() {
    const list = Object.values(adapters).filter(x => { try { return !x.active || x.active(); } catch { return false; } });
    const a = list[list.length - 1];
    const actions = {};
    for (const x of list) Object.assign(actions, x.actions || {});
    let record = { title: document.title, url: location.href };
    for (const x of list) {
      try { if (x.record) Object.assign(record, x.record()); } catch (e) { record.error = String(e); }
    }
    return { kind: (a && a.kind) || "page", actions, record };
  }

  // --- reading sites (kind "chapter") ---------------------------------------
  // Every option is a selector or a function; the defaults guess, so a site's
  // mod only names what the guess gets wrong:
  //   content  the chapter text (default: the element holding the most text)
  //   next, prev, toc   the links or buttons (default: by rel, then by label)
  //   chapter, series   names for the record (default: the first h1; the title)
  //   when     is this page a chapter? (default: always)
  //   style    false: leave the site's own look
  const READER_CSS = `
    .vibeos-read { max-width: 40em !important; margin: 0 auto !important; padding: 1.5em 2em !important; border-radius: 10px !important;
      font: 17px/1.7 Charter, "Iowan Old Style", "Noto Serif", Georgia, serif !important;
      color: #d9d9de !important; background: #161618 !important; text-align: left !important; }
    .vibeos-read * { font: inherit !important; color: inherit !important; background: transparent !important; }
    .vibeos-read p { margin: 0 0 .9em !important; }
    html.vibeos-reading, html.vibeos-reading body { background: #161618 !important; }`;
  function pick(o, fallback) {
    if (typeof o === "function") return o();
    if (typeof o === "string") return document.querySelector(o);
    return fallback();
  }
  const visible = e => e && e.getClientRects().length > 0;
  function byLabel(re) {
    const all = [...document.querySelectorAll("a, button")].filter(visible);
    return all.find(e => re.test((e.innerText || e.getAttribute("aria-label") || e.title || "").trim()));
  }
  function mostText() {
    let best = null, n = 0;
    for (const e of document.querySelectorAll("article, section, main, div")) {
      let own = 0;
      for (const c of e.childNodes)
        if (c.nodeType === 3 || ["P", "SPAN", "BR", "EM", "I", "B", "STRONG"].includes(c.tagName)) own += c.textContent.trim().length;
      if (own > n) { n = own; best = e; }
    }
    return best;
  }
  function readerAdapter(o, onCleanup) {
    const content = () => pick(o.content, mostText);
    const go = (sel, rel, re, what) => () => {
      const e = pick(sel, () => document.querySelector(`a[rel~=${rel}]`) || byLabel(re));
      if (!e) throw new Error(`no ${what} on this page`);
      // After answering: a click that loads a new page would swallow the reply.
      setTimeout(() => e.click(), 0);
      return e.href || what;
    };
    const styled = () => o.style !== false && localStorage.getItem("vibeos-reader") !== "off";
    let el = null;
    const css = document.createElement("style");
    css.textContent = READER_CSS;
    function restyle() {
      const want = styled() && (!o.when || o.when()) ? content() : null;
      // Colours go inline as well: a site's !important utilities in a CSS
      // layer beat any !important stylesheet of ours.
      const paint = (e, on) => {
        e.classList.toggle("vibeos-read", on);
        for (const [k, v] of [["color", "#d9d9de"], ["background", "#161618"]])
          on ? e.style.setProperty(k, v, "important") : e.style.removeProperty(k);
      };
      if (el && el !== want) paint(el, false);
      if (want && !want.classList.contains("vibeos-read")) paint(want, true);
      el = want;
      document.documentElement.classList.toggle("vibeos-reading", !!want);
      if (want && !css.isConnected) document.head.appendChild(css);
    }
    restyle();
    const timer = setInterval(restyle, 1000);    // single-page sites swap the chapter in place
    onCleanup(() => { clearInterval(timer); el && el.classList.remove("vibeos-read");
                      el && ["color", "background"].forEach(k => el.style.removeProperty(k));
                      document.documentElement.classList.remove("vibeos-reading"); css.remove(); });
    return {
      kind: "chapter",
      active: o.when,
      actions: {
        next: go(o.next, "next", /^(next( chapter)?|[›»→>]+)(\s*[›»→>]+)?$/i, "next chapter"),
        prev: go(o.prev, "prev", /^([‹«←<]+\s*)?(prev(ious)?( chapter)?|[‹«←<]+)$/i, "previous chapter"),
        toc: go(o.toc, "index", /^((table of )?contents|(fiction |novel )?index|chapters|(all |list of )?chapters?( list)?|toc)$/i, "contents link"),
        // The chapter as plain text (for vibe: recaps, questions about it).
        text() { const c = content(); if (!c) throw new Error("no chapter text found"); return c.innerText.trim(); },
        look() {
          localStorage.setItem("vibeos-reader", styled() ? "off" : "on");
          restyle();
          return styled() ? "reading style" : "site style";
        },
        top() { scrollTo(0, 0); },
      },
      record() {
        const c = content(), r = c && c.getBoundingClientRect();
        const name = x => (x && x.textContent || "").replace(/\s+/g, " ").trim() || null;
        const chapter = typeof o.chapter === "function" ? o.chapter() : name(pick(o.chapter, () => document.querySelector("h1")));
        const num = String(chapter || location.pathname).match(/chapter[-_/ ]*(\d+)/i);
        return {
          series: typeof o.series === "function" ? o.series() : (name(pick(o.series, () => null)) || document.title),
          chapter,
          number: num ? Number(num[1]) : null,
          progress: r && r.height ? Math.max(0, Math.min(1, (innerHeight - r.top) / r.height)) : null,
          words: c ? c.innerText.split(/\s+/).length : null,
        };
      },
    };
  }

  // --- chat apps (kind "chat") ---------------------------------------------
  // Read and draft only: nothing here sends a message (automated sending is
  // what gets accounts flagged); `draft` fills the box and the owner presses
  // Enter. Options are selectors or functions; those taking (el) look inside
  // one message or one chat-list row:
  //   messages  the message rows of the open conversation (in order)
  //   author, text, time   inside a message; an author missing from a message
  //             continues the one above (apps group a sender's messages)
  //   chats     the conversation list rows; name, unread inside a row
  //   chat      the open conversation's name; composer  the message box
  //   when      is this page a conversation app? (default: always)
  //   look      false: leave the app's own look (the shared one is below)
  // The shared chat look: one palette for every chat app, the shell's own
  // (shell/Theme.qml: keep the two in step). Each app's mods/<host>.css maps
  // its colour variables onto these, under html.vibeos-chat, so `look` (or
  // look: false) turns it off and the app's own look comes back.
  const CHAT_CSS = `
    html.vibeos-chat {
      --vibe-crust: #11111b; --vibe-mantle: #181825; --vibe-base: #1e1e2e;
      --vibe-surface: #313244; --vibe-overlay: #45475a; --vibe-hover: rgba(205, 214, 244, .06);
      --vibe-text: #cdd6f4; --vibe-subtext: #a6adc8; --vibe-muted: #7f849c;
      --vibe-accent: #89b4fa; --vibe-accent-soft: rgba(137, 180, 250, .16); --vibe-on-accent: #11111b;
      --vibe-in: #313244; --vibe-out: #2b3b5c; --vibe-line: rgba(205, 214, 244, .08);
      --vibe-radius: 10px; --vibe-font: "Adwaita Sans", Inter, system-ui, sans-serif;
    }`;
  function chatAdapter(o, onCleanup) {
    const all = sel => typeof sel === "function" ? [...sel()] : [...document.querySelectorAll(sel)];
    const inside = (el, opt, fallback) => {
      if (typeof opt === "function") return opt(el);
      const e = opt ? el.querySelector(opt) : null;
      return e ? clean(e.innerText || e.textContent) : fallback(el);
    };
    const clean = s => String(s || "").replace(/\s+/g, " ").trim();
    const hhmm = el => {
      const t = el.querySelector("time[datetime]");
      if (!t) return "";
      const d = new Date(t.getAttribute("datetime"));
      return isNaN(d) ? clean(t.textContent) : d.toTimeString().slice(0, 5);
    };
    const rows = () => all(o.chats || "[role=listitem]").filter(visible);
    const name = r => clean(inside(r, o.name, r => r.innerText.split("\n")[0]));
    const unread = r => { const u = typeof o.unread === "function" ? o.unread(r) : (o.unread ? r.querySelector(o.unread) : null); return !!u; };
    const composer = () => pick(o.composer, () => document.querySelector("[contenteditable=true][role=textbox], footer textarea, textarea"));
    // A click as the mouse makes it, on what is drawn at the row's centre
    // (WhatsApp ignores a bare click on the row), after answering, like the
    // reader: the click can swap the whole view.
    function openRow(r) {
      r.scrollIntoView({ block: "nearest" });
      setTimeout(() => {
        const b = r.getBoundingClientRect(), x = b.left + b.width / 2, y = b.top + b.height / 2;
        const el = document.elementFromPoint(x, y) || r, o = { bubbles: true, cancelable: true, view: window, clientX: x, clientY: y, button: 0 };
        for (const t of ["pointerdown", "mousedown", "pointerup", "mouseup", "click"])
          el.dispatchEvent(t.startsWith("pointer") ? new PointerEvent(t, { ...o, pointerType: "mouse", isPrimary: true }) : new MouseEvent(t, o));
      }, 0);
      return name(r);
    }
    const styled = () => o.look !== false && localStorage.getItem("vibeos-chat-look") !== "off";
    const css = document.createElement("style");
    css.textContent = CHAT_CSS;
    const restyle = () => {
      document.documentElement.classList.toggle("vibeos-chat", styled());
      if (!css.isConnected) (document.head || document.documentElement).appendChild(css);
    };
    restyle();
    // Apps that own <html>'s classes (Discord) wipe ours: put it back.
    const keep = new MutationObserver(() => {
      if (styled() !== document.documentElement.classList.contains("vibeos-chat")) restyle();
    });
    keep.observe(document.documentElement, { attributes: true, attributeFilter: ["class"] });
    onCleanup(() => { keep.disconnect(); document.documentElement.classList.remove("vibeos-chat"); css.remove(); });
    return {
      kind: "chat",
      active: o.when,
      actions: {
        // The open conversation's last n messages, "[time] author: text".
        read({ n = 30 } = {}) {
          let who = "";
          const out = all(o.messages).map(m => {
            who = clean(inside(m, o.author, () => "")) || who;
            const text = clean(inside(m, o.text, m => m.innerText));
            const time = clean(inside(m, o.time, hhmm));
            return text ? `${time ? `[${time}] ` : ""}${who ? who + ": " : ""}${text}` : null;
          }).filter(Boolean);
          if (!out.length) throw new Error("no conversation open (or no messages loaded)");
          return out.slice(-n).join("\n");
        },
        // The conversations in the list, unread ones marked ({unread: true}: only those).
        chats({ unread: only = false } = {}) {
          return rows().filter(r => !only || unread(r)).map(r => (unread(r) ? "● " : "  ") + name(r)).join("\n");
        },
        // Open a conversation by name (exact, then contains; case-insensitive).
        open({ name: want = "" } = {}) {
          const w = String(want).toLowerCase(), rs = rows();
          const r = rs.find(r => name(r).toLowerCase() === w) || rs.find(r => name(r).toLowerCase().includes(w));
          if (!w || !r) throw new Error(`no conversation "${want}" in the list`);
          return openRow(r);
        },
        nextUnread() {
          const r = rows().find(unread);
          if (!r) throw new Error("nothing unread");
          return openRow(r);
        },
        // The shared chat look or the app's own.
        look() {
          localStorage.setItem("vibeos-chat-look", styled() ? "off" : "on");
          restyle();
          return styled() ? "vibeOS look" : "app's own look";
        },
        compose() { const c = composer(); if (!c) throw new Error("no message box here"); c.focus(); },
        // Put text in the message box after what's there. It is not sent.
        draft({ text = "" } = {}) {
          const c = composer();
          if (!c) throw new Error("no message box here");
          c.focus();
          const s = String(text);
          if (c.tagName === "TEXTAREA" || c.tagName === "INPUT") {
            const set = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(c), "value").set;
            set.call(c, c.value ? c.value + " " + s : s);
            c.dispatchEvent(new Event("input", { bubbles: true }));
          } else {
            // Rich editors (Discord, Slack, WhatsApp) keep their own model of
            // the text: give them what typing gives (beforeinput), which they
            // take and cancel; insertText only if none did (Discord's ignores
            // insertText: the box shows it, the editor doesn't have it). A
            // newline could mean Enter (send), so none go in.
            const r = document.createRange(); r.selectNodeContents(c); r.collapse(false);
            const sel = getSelection(); sel.removeAllRanges(); sel.addRange(r);
            const t = s.replace(/\s*\n\s*/g, " ");
            const e = new InputEvent("beforeinput", { inputType: "insertText", data: t, bubbles: true, cancelable: true });
            if (c.dispatchEvent(e)) document.execCommand("insertText", false, t);
          }
          return "drafted, not sent";
        },
      },
      // Names and counts only: message text stays out of the bus until asked for.
      record() {
        const c = typeof o.chat === "function" ? o.chat() : pick(o.chat, () => null);
        return {
          chat: (typeof c === "string" ? c : clean(c && (c.innerText || c.textContent))) || null,
          unread: rows().filter(unread).length,
        };
      },
    };
  }

  const V = globalThis.__vibeos = {
    adapters, cleanups, readerAdapter, chatAdapter,
    // The host's answer (a promise in Chrome, absent over CDP): anything but
    // a refusal counts as delivered.
    send(msg) {
      try { return globalThis.__vibeosSend ? globalThis.__vibeosSend(msg) : undefined; } catch { return Promise.resolve(false); }
    },
    // Tell the host what this page is now, if anything changed (or `force`).
    sync(force) {
      const m = merged();
      const msg = { type: "adapter", kind: m.kind, actions: Object.keys(m.actions), record: m.record,
                    focused: document.hasFocus() && document.visibilityState === "visible" };
      const s = JSON.stringify(msg);
      if (force || s !== last) {
        last = s;
        // Not delivered (the extension's worker was starting): send it again next tick.
        Promise.resolve(V.send(msg)).then(ok => { if (ok === false && last === s) last = ""; }, () => { if (last === s) last = ""; });
      }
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
