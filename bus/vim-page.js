// Vim in every text field, and vim-style keys for the page around them.
// Runs after the mod runtime in every web page and Electron window
// (bus/vibeos-mods appends it; saved again, it replaces itself in open pages).
//
// Text fields. Escape in a field enters Normal mode and is not passed on.
// From then on keys go to the vim engine (apps/vim-engine.lua, a headless
// Neovim on the bus), which answers with the field's new text, cursor and
// mode; this file only reads and writes the field. Commands that insert
// (i, a, o, cw...) hand typing back to the field itself until the next Escape.
// In Normal mode with nothing pending, Escape goes to the app as usual.
// Inputs and textareas are written through the browser's own editing commands
// (undo history and the page's listeners keep working); rich editors
// (Discord, WhatsApp, Slack...) get `beforeinput` events for the changed range,
// which is what typing gives them. Nothing here ever makes a key event, so
// nothing here can press Enter.
// Left alone: password fields, editors with their own text model and usually
// their own vim (VS Code, CodeMirror, terminals, Google Docs), and fields in frames.
//
// The page. Escape with no field focused turns Page mode on or off (and still
// reaches the app): j k d u gg G scroll, f/F show a letter on everything
// clickable (F opens links in a new tab), gi focuses the first field, H L go
// back and forward, yy copies the address. Other keys go to the page.
//
// jk typed quickly in a field does what Escape does (the owner's own Neovim mapping).
//
// Settings (~/.config/vibeos/settings.json): vim, vimPage, vimJk, vimKey.
(() => {
  try { globalThis.__vibeosVim && globalThis.__vibeosVim.dispose(); } catch (e) {}
  globalThis.__vibeosVim = null;
  const V = globalThis.__vibeos, P = globalThis.__vibeosPrefs || {};
  if (!V || P.vim === false) return;
  const TRIGGER = P.vimKey || "Escape";
  const undo = [];
  const on = (target, type, fn, opts = true) => { target.addEventListener(type, fn, opts); undo.push(() => target.removeEventListener(type, fn, opts)); };
  const frame = () => new Promise(r => requestAnimationFrame(() => r()));
  const tick = () => new Promise(r => setTimeout(r, 0));

  // --- which element, if any, is a field we edit ---------------------------
  const OWN = ".monaco-editor, .cm-editor, .CodeMirror, .xterm, .ace_editor, .kix-appview-editor, .docs-texteventtarget-iframe, [data-vibeos-novim]";
  function active() {
    let a = document.activeElement;
    while (a && a.shadowRoot && a.shadowRoot.activeElement) a = a.shadowRoot.activeElement;
    return a;
  }
  function fieldOf(el) {
    if (!el || !el.closest || el.closest(OWN)) return null;
    if (el.tagName === "TEXTAREA") return el.readOnly || el.disabled ? null : el;
    if (el.tagName === "INPUT") return /^(text|search|url|tel)$/.test(el.type) && !el.readOnly && !el.disabled ? el : null;
    if (el.isContentEditable) {
      let h = el;
      while (h.parentElement && h.parentElement.isContentEditable) h = h.parentElement;
      return h;
    }
    return null;
  }
  const ids = new WeakMap(), page = Math.random().toString(36).slice(2, 10);
  let made = 0;
  const idOf = el => ids.get(el) || (ids.set(el, `${page}-${++made}`), ids.get(el));

  // --- reading and writing a field -----------------------------------------
  // The smallest edit that turns o into n: replace o[a, b) with r.
  function diff(o, n) {
    let a = 0, eo = o.length, en = n.length;
    const m = Math.min(eo, en);
    while (a < m && o[a] === n[a]) a++;
    while (eo > a && en > a && o[eo - 1] === n[en - 1]) { eo--; en--; }
    const hi = c => c >= 0xD800 && c <= 0xDBFF, lo = c => c >= 0xDC00 && c <= 0xDFFF;
    if (a > 0 && hi(o.charCodeAt(a - 1))) a--;                       // never split a surrogate pair
    if (eo < o.length && lo(o.charCodeAt(eo))) { eo++; en++; }
    return { a, b: eo, r: n.slice(a, en) };
  }

  function inputIO(el) {
    return {
      read() { return { text: el.value, a: el.selectionStart, b: el.selectionEnd }; },
      select(a, b) { try { el.setSelectionRange(a, b); } catch (e) {} },
      async write(text) {
        const d = diff(el.value, text);
        if (d.a === d.b && !d.r) return;
        el.setSelectionRange(d.a, d.b);
        try { document.execCommand(d.r ? "insertText" : "delete", false, d.r); } catch (e) {}
        if (el.value !== text) {      // the command was refused: set it the blunt way
          Object.getOwnPropertyDescriptor(Object.getPrototypeOf(el), "value").set.call(el, text);
          el.dispatchEvent(new Event("input", { bubbles: true }));
        }
      },
    };
  }

  // A rich editor's text as lines, and for every offset the DOM point before it.
  const BLOCK = /^(block|flex|grid|list-item|table|table-row|table-cell|flow-root)$/;
  function model(root) {
    let text = "", end = [root, 0], lineStart = true, breakDue = false;
    const pos = [];
    const newline = at => { pos.push(at); text += "\n"; lineStart = true; breakDue = false; };
    const pre = new Map();            // does this element keep the newlines in its text?
    const keeps = e => pre.has(e) ? pre.get(e) : (pre.set(e, /pre|break-spaces/.test(getComputedStyle(e).whiteSpace)), pre.get(e));
    const index = n => Array.prototype.indexOf.call(n.parentNode.childNodes, n);
    const lastIn = (br) => {          // a <br> that only holds an empty line open
      for (let n = br; n && n !== root; n = n.parentNode) {
        for (let s = n.nextSibling; s; s = s.nextSibling) if (s.nodeType !== 3 || s.data.replace(/[﻿​]/g, "")) return false;
        if (n.parentNode !== root && n.parentNode.nodeType === 1 && BLOCK.test(getComputedStyle(n.parentNode).display)) return true;
      }
      return true;
    };
    (function walk(node) {
      for (const c of node.childNodes) {
        if (c.nodeType === 3) {
          const s = c.data;
          for (let i = 0; i < s.length; i++) {
            if (s[i] === "﻿" || s[i] === "​") continue;
            if (breakDue) newline(end);
            if (s[i] === "\n" && keeps(node)) { newline([c, i]); end = [c, i + 1]; continue; }
            pos.push([c, i]); text += s[i] === "\n" ? " " : s[i]; end = [c, i + 1]; lineStart = false;
          }
        } else if (c.nodeType === 1) {
          if (c.tagName === "BR") {
            if (!lastIn(c)) { if (breakDue) newline(end); newline([node, index(c)]); end = [node, index(c) + 1]; }
            continue;
          }
          const st = getComputedStyle(c);
          if (st.display === "none") continue;
          if (st.position === "absolute" && st.pointerEvents === "none") continue;   // placeholder text ("Message...")
          if (c.contentEditable === "false" || c.tagName === "IMG") {   // an emoji, a mention: one character
            if (breakDue) newline(end);
            const i = index(c);
            pos.push([node, i]); text += "￼"; end = [node, i + 1]; lineStart = false;
            continue;
          }
          const block = BLOCK.test(st.display);
          if (block && (!lineStart || breakDue)) newline(end);
          if (block) end = [c, 0];
          walk(c);
          if (block) breakDue = true;
        }
      }
    })(root);
    pos.push(end);
    return { text, pos };
  }
  function offsetOf(m, node, off) {     // DOM point -> offset: the first position not before it
    if (!node) return 0;
    const r = document.createRange();
    let lo = 0, hi = m.pos.length - 1;
    while (lo < hi) {
      const mid = (lo + hi) >> 1;
      r.setStart(m.pos[mid][0], m.pos[mid][1]); r.collapse(true);
      let c;
      try { c = r.comparePoint(node, off); } catch (e) { c = 0; }
      if (c > 0) lo = mid + 1; else hi = mid;
    }
    return lo;
  }
  function ceIO(root) {
    const sel = () => root.getRootNode().getSelection ? root.getRootNode().getSelection() : getSelection();
    const point = (m, i) => m.pos[Math.max(0, Math.min(i, m.pos.length - 1))];
    function select(a, b, m = model(root)) {
      const s = sel(), p = point(m, a), q = point(m, b);
      try { s.setBaseAndExtent(p[0], p[1], q[0], q[1]); } catch (e) {}
    }
    // What typing would send. An editor with its own model takes the event and
    // cancels it; a plain editable area doesn't, so the browser does the edit.
    function fire(inputType, data, range) {
      const init = { inputType, data: data || null, bubbles: true, cancelable: true, composed: true };
      if (range) init.targetRanges = [new StaticRange({ startContainer: range[0][0], startOffset: range[0][1], endContainer: range[1][0], endOffset: range[1][1] })];
      const e = new InputEvent("beforeinput", init);
      if (root.dispatchEvent(e)) {
        try { document.execCommand(inputType === "insertText" ? "insertText" : inputType === "insertLineBreak" ? "insertLineBreak" : "delete", false, data || undefined); } catch (err) {}
      }
    }
    return {
      read() {
        const m = model(root), s = sel();
        if (!s || !s.rangeCount || !root.contains(s.anchorNode)) return { text: m.text, a: m.text.length, b: m.text.length };
        const x = offsetOf(m, s.anchorNode, s.anchorOffset), y = offsetOf(m, s.focusNode, s.focusOffset);
        return { text: m.text, a: Math.min(x, y), b: Math.max(x, y) };
      },
      select,
      async write(text) {
        const m = model(root), d = diff(m.text, text);
        if (d.a === d.b && !d.r) return;
        select(d.a, d.b, m);
        await tick();                 // editors read the selection on selectionchange, which comes a moment later
        const parts = d.r.replace(/￼/g, "").split("\n");
        if (d.r === "") fire("deleteContentBackward", null, [point(m, d.a), point(m, d.b)]);
        else for (let i = 0; i < parts.length; i++) {
          // Lines are joined with a line break (Shift+Enter), never a paragraph (Enter).
          if (i) { fire("insertLineBreak"); await tick(); }
          if (parts[i]) { fire("insertText", parts[i], i === 0 && d.a !== d.b ? [point(m, d.a), point(m, d.b)] : null); await tick(); }
          else if (i === 0 && d.a !== d.b) { fire("deleteContentBackward", null, [point(m, d.a), point(m, d.b)]); await tick(); }
        }
        await frame();                // let the editor draw before we read it back
      },
    };
  }
  const ioOf = el => el.isContentEditable ? ceIO(el) : inputIO(el);

  // --- what is drawn: the mode badge, the block cursor, link letters -------
  const host = document.createElement("vibeos-vim");
  host.style.cssText = "all: initial !important; position: fixed !important; inset: 0 !important; pointer-events: none !important; z-index: 2147483647 !important;";
  const shadow = host.attachShadow({ mode: "closed" });
  shadow.innerHTML = `<style>
    .badge { position: fixed; font: 600 11px/1 var(--vibe-font, system-ui, sans-serif); letter-spacing: .01em; padding: 3px 7px 4px; border-radius: 6px;
      background: var(--vibe-accent, #e0a765); color: var(--vibe-on-accent, #1b1408); box-shadow: 0 1px 4px rgba(0,0,0,.25); white-space: nowrap; display: none; }
    .badge.visual { background: var(--vibe-link, #8fb8e8); }
    .badge.warn { background: var(--vibe-urgent, #e07a6a); color: #fff; }
    .badge kbd { font: 500 11px/1 "JetBrainsMono Nerd Font", ui-monospace, monospace; margin-left: 6px; opacity: .8; }
    .hint { position: fixed; font: 700 11px/1 var(--vibe-font, system-ui, sans-serif); padding: 2px 4px 3px; border-radius: 4px; text-transform: uppercase;
      background: var(--vibe-accent, #e0a765); color: var(--vibe-on-accent, #1b1408); box-shadow: 0 1px 3px rgba(0,0,0,.35); }
    .hint i { font-style: normal; opacity: .45; }
  </style><div class="badge"></div><div class="hints"></div>`;
  const badge = shadow.querySelector(".badge"), hintBox = shadow.querySelector(".hints");
  const caret = document.createElement("style");
  // The cursor sits on a character in Normal mode: a block, where the browser can draw one.
  const BLOCKS = typeof CSS !== "undefined" && CSS.supports && CSS.supports("caret-shape", "block");
  caret.textContent = `[data-vibeos-vim], [data-vibeos-vim] * { caret-shape: block !important; caret-color: var(--vibe-accent, #e0a765) !important; }`;
  const mount = () => { if (!host.isConnected) document.documentElement.appendChild(host); if (!caret.isConnected) (document.head || document.documentElement).appendChild(caret); };
  undo.push(() => { host.remove(); caret.remove(); });

  // --- state ---------------------------------------------------------------
  let mode = "insert";        // "insert": keys are the page's. "normal": a field's keys are vim's. "page": page keys.
  let field = null, io = null, id = "";
  let last = null;            // the field as we last left it: anything else means it changed behind our back
  let seq = 0, got = 0, out = 0, applying = false, chain = Promise.resolve();
  let emode = "n", pending = "", idle = true, lastKey = "", stuck = 0;
  let hints = null, pageKey = "", warn = 0;
  const eaten = new Set();

  function draw() {
    mount();
    let label = "", cls = "badge";
    if (warn) { label = "Vim isn't answering"; cls += " warn"; }
    else if (mode === "normal") {
      const v = /^[vV\x16]/.test(emode);
      label = v ? (emode[0] === "V" ? "Visual line" : "Visual") : "Normal";
      if (v) cls += " visual";
    } else if (mode === "page") label = hints ? "Jump" : "Page";
    badge.className = cls;
    if (!label) { badge.style.display = "none"; return; }
    badge.textContent = label;
    const keys = mode === "page" ? (hints ? hints.typed : pageKey) : pending;
    if (keys) { const k = document.createElement("kbd"); k.textContent = keys; badge.appendChild(k); }
    badge.style.display = "block";
    const w = badge.offsetWidth, h = badge.offsetHeight;
    let x = innerWidth - w - 12, y = innerHeight - h - 12;
    if (mode === "normal" && field && field.isConnected) {     // hanging on the field's lower edge, clear of its text
      const r = field.getBoundingClientRect();
      x = Math.max(4, Math.min(r.right - w - 10, innerWidth - w - 4));
      y = Math.max(4, Math.min(r.bottom - h / 2, innerHeight - h - 4));
    }
    badge.style.left = x + "px"; badge.style.top = y + "px";
  }

  function setMode(m) {
    if (mode === "normal" && m !== "normal" && field) field.removeAttribute("data-vibeos-vim");
    if (m !== "page") { endHints(); pageKey = ""; }
    mode = m;
    if (m !== "normal") { field = null; io = null; pending = ""; emode = "n"; idle = true; clearTimeout(stuck); }
    draw();
  }

  // --- the engine ----------------------------------------------------------
  function post(msg) {
    msg.type = "vim"; msg.field = id; msg.host = location.hostname; msg.seq = ++seq;
    out = seq - got; sent.set(seq, performance.now()); if (sent.size > 40) sent.delete(sent.keys().next().value);
    Promise.resolve(V.send(msg)).catch(() => {});
    clearTimeout(stuck);
    stuck = setTimeout(() => {    // no engine: give the keys back rather than swallow them
      if (mode !== "normal" || seq === got) return;
      setMode("insert"); warn = setTimeout(() => { warn = 0; draw(); }, 2500); draw();
    }, 1500);
  }
  const changed = cur => !last || cur.text !== last.text || cur.a !== last.a || cur.b !== last.b;
  function withField(msg, cur) {
    msg.text = cur.text;
    // A selection made by hand becomes Visual mode; the caret is the cursor.
    if (cur.a !== cur.b) { msg.anchor = cur.a; msg.cursor = cur.b; } else msg.cursor = cur.a;
    return msg;
  }
  function enter(el) {
    setMode("insert");
    field = el; io = ioOf(el); id = idOf(el); mode = "normal"; emode = "n"; pending = ""; idle = true; last = null;
    if (BLOCKS) el.setAttribute("data-vibeos-vim", "");
    const cur = io.read();
    if (cur.text.length > 300000) return setMode("insert");
    post({ op: "enter", text: cur.text, cursor: cur.b });
    draw();
  }
  // jk: take the j back out, then it is Escape.
  let typedJ = null;
  async function leaveByJk(el) {
    const my = ioOf(el), cur = my.read();
    if (cur.a === cur.b && cur.text[cur.a - 1] === "j") {
      await my.write(cur.text.slice(0, cur.a - 1) + cur.text.slice(cur.a));
      my.select(cur.a - 1, cur.a - 1);
    }
    if (fieldOf(active()) === el) enter(el);
  }
  function keys(k) {
    const msg = { keys: k };
    if (out === 0 && !applying) { const cur = io.read(); if (changed(cur)) withField(msg, cur); }
    post(msg);
  }
  function resync() { if (mode === "normal" && io) post(withField({ op: "sync" }, io.read())); }

  const log = [], sent = new Map();
  async function apply(s) {
    log.push({ ms: Math.round(performance.now() - (sent.get(s.seq) || 0)), seq: s.seq, mode: s.mode, cursor: s.cursor, pending: s.pending, waiting: s.waiting, resync: s.resync, error: s.error, text: typeof s.text === "string" ? s.text.length : undefined }); if (log.length > 30) log.shift();
    if (mode !== "normal" || s.field !== id || s.seq < got) return;
    got = s.seq; out = seq - got;
    if (seq === got) clearTimeout(stuck);
    if (s.error === "too long") return setMode("insert");
    if (s.resync) return resync();
    if (s.waiting) { pending = s.pending || "…"; idle = false; return draw(); }
    applying = true;
    try {
      const el = field, my = io;
      let ok = true;
      if (typeof s.text === "string" && my.read().text !== s.text) {
        await my.write(s.text);
        if (mode !== "normal" || field !== el) return;
        ok = my.read().text === s.text;
      }
      emode = s.mode; pending = s.pending || ""; idle = s.mode === "n" && !s.pending;
      if (s.mode[0] === "i") {              // typing is the field's again; the engine waits in Insert mode
        my.select(s.cursor, s.cursor);
        mode = "insert"; el.removeAttribute("data-vibeos-vim"); field = null; io = null;
        return draw();
      }
      if (s.sel) my.select(s.sel[0], s.sel[1]);
      else if (BLOCKS) my.select(s.cursor, s.cursor);
      else my.select(s.cursor, s.cursorEnd);
      last = my.read();
      draw();
      // The editor didn't take the edit as given: the field is the truth, start again from it.
      if (!ok && out === 0) resync();
    } finally { applying = false; }
  }

  // --- page mode: scrolling and jumping ------------------------------------
  function scroller() {
    const can = e => e && e.scrollHeight > e.clientHeight + 8 && /auto|scroll|overlay/.test(getComputedStyle(e).overflowY);
    for (let e = document.elementFromPoint(innerWidth / 2, innerHeight / 2); e && e !== document.documentElement; e = e.parentElement) if (can(e)) return e;
    return document.scrollingElement || document.documentElement;
  }
  const CLICKABLE = "a[href], button, input:not([type=hidden]), textarea, select, summary, label[for], [contenteditable=true], [contenteditable=''], [role=button], [role=link], [role=tab], [role=menuitem], [role=option], [role=checkbox], [role=radio], [role=switch], [role=treeitem], [role=listitem][tabindex], [role=row][tabindex], [onclick], [tabindex]:not([tabindex='-1'])";
  const LETTERS = "sadfjklewcmpgh";
  function startHints(newTab) {
    const seen = new Set(), found = [];
    for (const e of document.querySelectorAll(CLICKABLE)) {
      const r = e.getBoundingClientRect();
      if (r.width < 4 || r.height < 4 || r.bottom < 0 || r.top > innerHeight || r.right < 0 || r.left > innerWidth) continue;
      const x = Math.min(Math.max(r.left + r.width / 2, 1), innerWidth - 1), y = Math.min(Math.max(r.top + r.height / 2, 1), innerHeight - 1);
      const top = document.elementFromPoint(x, y);
      if (!top || !(e === top || e.contains(top) || top.contains(e))) continue;      // covered by something else
      if ([...seen].some(s => s.contains(e) && s.getBoundingClientRect().width - r.width < 8)) continue;   // the same target twice
      seen.add(e); found.push({ e, r, x, y });
    }
    if (!found.length) return;
    let len = 1;
    while (Math.pow(LETTERS.length, len) < found.length) len++;
    hintBox.textContent = "";
    found.forEach((h, i) => {
      let n = i, label = "";
      for (let k = 0; k < len; k++) { label = LETTERS[n % LETTERS.length] + label; n = Math.floor(n / LETTERS.length); }
      h.label = label;
      h.tag = document.createElement("div"); h.tag.className = "hint"; h.tag.textContent = label;
      h.tag.style.left = Math.max(0, Math.min(h.r.left - 8, innerWidth - 30)) + "px"; h.tag.style.top = Math.max(0, h.r.top - 6) + "px";   // on the corner, off the first letter
      hintBox.appendChild(h.tag);
    });
    hints = { found, typed: "", newTab };
    draw();
  }
  function endHints() { if (hints) { hints = null; hintBox.textContent = ""; } }
  function press(h, newTab) {
    const e = h.e, link = e.closest && e.closest("a[href]");
    if (newTab && link) { window.open(link.href, "_blank", "noopener"); return; }
    if (fieldOf(e) || e.tagName === "SELECT" || (e.tagName === "INPUT" && /^(email|number|password|date|time)$/.test(e.type))) { e.focus(); return; }
    // What a click is made of, at the point shown: some apps listen for the parts.
    const at = document.elementFromPoint(h.x, h.y) || e, o = { bubbles: true, cancelable: true, composed: true, view: window, clientX: h.x, clientY: h.y, button: 0 };
    at.dispatchEvent(new PointerEvent("pointerdown", o)); at.dispatchEvent(new MouseEvent("mousedown", o));
    at.dispatchEvent(new PointerEvent("pointerup", o)); at.dispatchEvent(new MouseEvent("mouseup", o));
    at.click();
  }
  function hintKey(e) {
    swallow(e);
    if (e.key === "Escape") { endHints(); return draw(); }
    if (e.key === "Backspace") hints.typed = hints.typed.slice(0, -1);
    else if (e.key.length === 1 && LETTERS.includes(e.key.toLowerCase())) hints.typed += e.key.toLowerCase();
    else return;
    const t = hints.typed, left = hints.found.filter(h => h.label.startsWith(t));
    for (const h of hints.found) {
      const show = h.label.startsWith(t);
      h.tag.style.display = show ? "" : "none";
      if (show) h.tag.innerHTML = `<i>${t}</i>${h.label.slice(t.length)}`;
    }
    if (!left.length) { endHints(); return draw(); }
    if (left.length === 1 && left[0].label === t) { const h = left[0], nt = hints.newTab; endHints(); draw(); press(h, nt); return; }
    draw();
  }
  function pageKeys(e) {
    const k = e.key, s = scroller(), two = pageKey + k;
    const by = dy => s.scrollBy({ top: dy, behavior: "instant" });
    pageKey = "";
    if (two === "gg") s.scrollTo({ top: 0, behavior: "instant" });
    else if (two === "gi") { const f = [...document.querySelectorAll("input, textarea, [contenteditable=true], [contenteditable='']")].find(x => fieldOf(x) && x.getClientRects().length); if (f) f.focus(); }
    else if (two === "yy") navigator.clipboard && navigator.clipboard.writeText(location.href).catch(() => {});
    else if (k === "g" || k === "y") pageKey = k;
    else if (k === "j") by(70);
    else if (k === "k") by(-70);
    else if (k === "d") by(s.clientHeight / 2);
    else if (k === "u") by(-s.clientHeight / 2);
    else if (k === "G") s.scrollTo({ top: s.scrollHeight, behavior: "instant" });
    else if (k === "f" || k === "F") startHints(k === "F");
    else if (k === "H") history.back();
    else if (k === "L") history.forward();
    else { draw(); return false; }
    draw();
    return true;
  }

  // --- keys ----------------------------------------------------------------
  function swallow(e) { e.preventDefault(); e.stopImmediatePropagation(); eaten.add(e.code); }
  function keyOf(e) {
    if (e.metaKey || e.altKey) return null;
    const k = e.key;
    if (e.ctrlKey) return k === "[" ? "<Esc>" : k.length === 1 && "rduey".includes(k.toLowerCase()) ? `<C-${k.toLowerCase()}>` : null;
    if ([...k].length === 1) return k === "<" ? "<lt>" : k === " " ? "<Space>" : k < " " || k === "\x7f" ? null : k;
    return { Backspace: "<BS>", Enter: "<CR>", Delete: "<Del>" }[k] || null;
  }
  function onKeyDown(e) {
    if (!e.isTrusted || e.isComposing || e.keyCode === 229) return;    // only keys a person pressed
    const f = fieldOf(active());
    const plain = !e.ctrlKey && !e.metaKey && !e.altKey && !e.shiftKey;
    if (mode === "normal" && (f !== field || !field.isConnected)) setMode("insert");
    if (mode === "page" && f) setMode("insert");
    if (mode === "insert") {
      const was = typedJ; typedJ = null;
      if (f && plain && P.vimJk !== false) {
        if (e.key === "k" && was && was.f === f && performance.now() - was.t < 400) { swallow(e); return void leaveByJk(f); }
        if (e.key === "j") typedJ = { f, t: performance.now() };
      }
      if (e.key !== TRIGGER || !plain) return;
      if (f) { swallow(e); enter(f); }
      else if (P.vimPage !== false) setMode("page");
      return;
    }
    if (mode === "page") {
      if (hints) return hintKey(e);
      if (e.key === TRIGGER && plain) return setMode("insert");
      if (e.ctrlKey || e.metaKey || e.altKey || e.key.length !== 1) return;
      if (pageKeys(e)) swallow(e);
      return;
    }
    // Normal mode in a field.
    if (e.key === "Escape" && plain) {
      if (idle && out === 0) return;          // nothing pending: the app's Escape
      swallow(e); keys("<Esc>"); return;
    }
    const k = keyOf(e);
    if (k === null) return;                   // arrows, Tab, shortcuts: the browser's
    swallow(e);
    if (k === "Z" && lastKey === "Z" && P.vimPage !== false) {      // ZZ: leave the field
      lastKey = ""; keys("<Esc>");
      const el = field; setMode("page"); el.blur(); return;
    }
    lastKey = k;
    keys(k);
  }
  function onKeyOther(e) { if (eaten.has(e.code)) { e.preventDefault(); e.stopImmediatePropagation(); if (e.type === "keyup") eaten.delete(e.code); } }
  // Key listeners go on once per page and stay, so they keep their place at
  // the front (this file first runs before the page's own scripts) when a
  // newer version of this file replaces the handlers behind them.
  let hook = globalThis.__vibeosVimKeys;
  if (!hook) {
    hook = globalThis.__vibeosVimKeys = {};
    for (const t of ["keydown", "keyup", "keypress"]) window.addEventListener(t, e => { if (hook[t]) hook[t](e); }, true);
  }
  hook.keydown = onKeyDown; hook.keyup = onKeyOther; hook.keypress = onKeyOther;
  undo.push(() => { hook.keydown = hook.keyup = hook.keypress = null; });
  on(window, "focusin", () => {
    const f = fieldOf(active());
    if (mode === "normal" && f !== field) setMode("insert");
    else if (mode === "page" && f) setMode("insert");
  });
  on(window, "focusout", () => setTimeout(() => {
    if (mode === "normal" && document.hasFocus() && fieldOf(active()) !== field) setMode("insert");
  }, 0));
  on(window, "scroll", () => { if (mode === "normal") draw(); else if (hints) { endHints(); draw(); } }, { capture: true, passive: true });
  on(window, "resize", () => { if (mode !== "insert") draw(); });

  globalThis.__vibeosVim = {
    state(s) { chain = chain.then(() => apply(s)).catch(e => { applying = false; console.error("vibeOS vim:", e); }); },
    get mode() { return hints ? "jump" : mode === "normal" ? emode : mode; },
    // For looking from outside (vibe eval): the field as vim sees it, and the last answers.
    read() { const f = field || fieldOf(active()); return f ? ioOf(f).read() : null; },
    get log() { return log; },
    dispose() { setMode("insert"); clearTimeout(warn); clearTimeout(stuck); for (const f of undo) { try { f(); } catch (e) {} } },
  };
})();
