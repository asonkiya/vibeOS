"""Who has a key: the desktop (compositor/hyprland.lua, as the shortcut sheet says and as
`hyprctl -j binds` shows), a shared verb (shell/bus/verbs.json), the vim layer in native apps
(compositor/vim.lua), or a bodge. `vibe key CHORD` asks; saving a bodge with a key someone else
has is refused (plumb/pipe.py).

Chords are written as Hyprland takes them, `SUPER + SHIFT + F9`: modifiers in that order, then
one key by name. People get `Super Shift F9`.
"""
import json, os, re, subprocess, time
import pipe, plumb

MODS = ("SUPER", "CTRL", "ALT", "SHIFT")
MOD_ALIAS = {"MOD4": "SUPER", "WIN": "SUPER", "CMD": "SUPER", "META": "SUPER", "LOGO": "SUPER", "CONTROL": "CTRL", "MOD1": "ALT", "OPTION": "ALT"}
NAMES = {*"ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", *(f"F{n}" for n in range(1, 25)), "SPACE", "RETURN", "TAB", "ESCAPE", "BACKSPACE", "DELETE",
         "INSERT", "HOME", "END", "PRIOR", "NEXT", "UP", "DOWN", "LEFT", "RIGHT", "PRINT", "COMMA", "PERIOD", "SLASH", "BACKSLASH", "SEMICOLON",
         "APOSTROPHE", "GRAVE", "MINUS", "EQUAL", "BRACKETLEFT", "BRACKETRIGHT"}
ALIAS = {"ENTER": "RETURN", "ESC": "ESCAPE", "PAGEUP": "PRIOR", "PAGEDOWN": "NEXT", "]": "BRACKETRIGHT", "[": "BRACKETLEFT", "/": "SLASH", ",": "COMMA",
         ".": "PERIOD", "\\": "BACKSLASH", "-": "MINUS", "=": "EQUAL", ";": "SEMICOLON", "'": "APOSTROPHE", "`": "GRAVE",
         "↑": "UP", "↓": "DOWN", "←": "LEFT", "→": "RIGHT", "DEL": "DELETE", "BKSP": "BACKSPACE"}
SHOW = {"BRACKETRIGHT": "]", "BRACKETLEFT": "[", "SLASH": "/", "COMMA": ",", "PERIOD": ".", "BACKSLASH": "\\", "MINUS": "-", "EQUAL": "=",
        "SEMICOLON": ";", "APOSTROPHE": "'", "GRAVE": "`", "UP": "↑", "DOWN": "↓", "LEFT": "←", "RIGHT": "→", "ESCAPE": "Esc",
        "PRIOR": "Page Up", "NEXT": "Page Down", "RETURN": "Return", "BACKSPACE": "Backspace"}
PUNCT = {"COMMA", "PERIOD", "SLASH", "BACKSLASH", "SEMICOLON", "APOSTROPHE", "GRAVE", "MINUS", "EQUAL", "BRACKETLEFT", "BRACKETRIGHT"}
NAME_HELP = "letters, digits, F1-F24, SPACE, RETURN, TAB, arrows, punctuation by name like SLASH"

def chord(text):
    """A chord as Hyprland takes it; pipe.Stop (the key-malformed sentence) if it isn't one."""
    t = " ".join(str(text or "").split())
    words = [w for w in re.split(r"\s*\+\s*|\s+", t) if w]
    mods = []
    while words and MOD_ALIAS.get(words[0].upper(), words[0].upper()) in MODS:
        m = MOD_ALIAS.get(words[0].upper(), words[0].upper()); words.pop(0)
        if m not in mods: mods.append(m)
    if not words: raise pipe.Stop(f"`{t}` isn't a key: " + ("it is empty" if not t else "it has only modifiers") + f" (a key is like SUPER + F9: {NAME_HELP})")
    if len(words) > 1:
        late = [w for w in words if MOD_ALIAS.get(w.upper(), w.upper()) in MODS]
        raise pipe.Stop(f"`{t}` isn't a key: " + (f"the modifiers ({', '.join(late)}) come first, then one key" if late else f"it has {len(words)} keys ({', '.join(words)}): a chord is modifiers and one key"))
    key = ALIAS.get(words[0].upper(), words[0].upper())
    if key not in NAMES: raise pipe.Stop(f"`{t}` isn't a key: {words[0]} isn't a key's name ({NAME_HELP})")
    return " + ".join([m for m in MODS if m in mods] + [key])

def canon(text):
    """The chord, or what was written when it isn't one (pipe.digest: one spelling for one key)."""
    try: return chord(text)
    except pipe.Stop: return str(text or "").strip()

def said(c):
    """For people: Super Shift F9, Super ]."""
    *mods, key = c.split(" + ")
    return " ".join([m.capitalize() for m in mods] + [SHOW.get(key, key if len(key) > 1 and key[0] == "F" and key[1:].isdigit() else key.capitalize() if len(key) > 1 else key)])

# --- what the desktop has --------------------------------------------------------------
BITS = ((64, "SUPER"), (4, "CTRL"), (8, "ALT"), (1, "SHIFT"))

def live_binds():
    """[(chord, entry)] from `hyprctl -j binds`, or None when that isn't there or isn't a list of
    the shape this expects (the field names are a guess for 0.57: see the VM test list)."""
    try: r = subprocess.run(["hyprctl", "-j", "binds"], capture_output=True, text=True, timeout=2); j = json.loads(r.stdout)
    except (OSError, ValueError, subprocess.SubprocessError): return None
    if not isinstance(j, list) or not j or not all(isinstance(e, dict) and isinstance(e.get("key"), str) and isinstance(e.get("modmask"), int) for e in j): return None
    out = []
    for e in j:
        if e.get("submap") not in (None, "") or e["key"].lower().startswith("mouse") or not e["key"]: continue
        mods = [m for b, m in BITS if e["modmask"] & b]
        try: out.append((chord(" + ".join(mods + [e["key"]])), e))
        except pipe.Stop: continue          # XF86 keys and the like: nothing a bodge could take
    return out

def sheet():
    """[{chord, what, group}] from shell/system/Shortcuts.qml (the vim groups left out: vim_table)."""
    try: src = open(os.path.join(plumb.REPO, "shell", "system", "Shortcuts.qml"), encoding="utf-8").read()
    except OSError: return []
    groups = [(m.start(), m[1]) for m in re.finditer(r'\["([^"]+)",\s*\[', src)]
    out = []
    for m in re.finditer(r'\["((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"\]', src):
        g = next((n for at, n in reversed(groups) if at < m.start()), "")
        if g.startswith("Vim"): continue
        out += [dict(c, group=g) for c in row(m[1], m[2])]
        for x in re.findall(r"\((Super[^:)]*): ([^)]*)\)", m[2]): out += [dict(c, group=g) for c in row(x[0], m[2].split(" (")[0] + ": " + x[1])]     # (Super Ctrl D: automatic)
    return out

def row(label, what):
    w = label.replace("–", " – ").split()
    mods = []
    while w and w[0].upper() in ("SUPER", "SHIFT", "CTRL", "ALT"): mods.append(w.pop(0))
    toks = [t for t in w if t != "/"] or w          # `/` parts keys (] / [), unless it is the key
    if "–" in toks:                  # 1 – 9
        i = toks.index("–")
        if 0 < i < len(toks) - 1 and toks[i - 1].isdigit() and toks[i + 1].isdigit(): toks[i - 1:i + 2] = [str(n) for n in range(int(toks[i - 1]), int(toks[i + 1]) + 1)]
    out = []
    for t in toks:
        if t in ("drag", "right-drag"): continue
        try: out.append({"chord": chord(" + ".join(mods + [t])), "what": what})
        except pipe.Stop: continue
    return out

# compositor/vim.lua's Normal mode in native apps: every letter and digit, with and without
# Shift, the punctuation, Space, Backspace, Escape (it enters Normal mode) and these.
VIM_MORE = {"CTRL + D": "Half a page down", "CTRL + U": "Half a page up", "CTRL + R": "Redo", "ESCAPE": "Normal mode (vim keys in native apps)",
            "X": "Delete a character", "W": "Next word", "B": "Previous word", "E": "End of the word", "U": "Undo", "R": "Replace a character",
            "SHIFT + J": "Join lines", "SPACE": "A vim key (Normal mode)", "BACKSPACE": "Left"}

def vim_table():
    """{chord: what} for the vim layer's Normal mode in native apps: the sheet's group's words,
    then the rest of what vim.lua binds."""
    try: src = open(os.path.join(plumb.REPO, "shell", "system", "Shortcuts.qml"), encoding="utf-8").read()
    except OSError: src = ""
    m = re.search(r'\["Vim, in Files and native apps[^"]*",\s*\[(.*?)\]\],', src, re.S)
    out = {}
    for label, what in re.findall(r'\["((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"\]', m[1] if m else ""):
        w = label.split()
        for n, t in enumerate(w):
            if len(t) == 1 and (t != "/" or n == len(w) - 1):
                try: out.setdefault(chord(("SHIFT + " if t.isupper() else "") + t), what)
                except pipe.Stop: pass
    for c, what in VIM_MORE.items(): out.setdefault(c, what)
    for k in [*"ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", *PUNCT]:
        for c in (k, "SHIFT + " + k): out.setdefault(c, "A vim key (Normal mode)")
    return out

def vimlike(c):
    k = c.split(" + ")[-1]
    return "SUPER" not in c and (len(k) == 1 or k in PUNCT or k in ("ESCAPE", "SPACE", "BACKSPACE"))

def verbs_json():
    try: v = json.load(open(os.path.join(plumb.REPO, "shell", "bus", "verbs.json"), encoding="utf-8"))
    except (OSError, ValueError): return {}
    return {k: x for k, x in v.items() if not k.startswith("_") and isinstance(x, dict)}

_live = [False, None]
def live_cached():
    if not _live[0]: _live[:] = [True, live_binds()]
    return _live[1]

def bound_now():
    """{name: chord} bound by the keys file as it is now (pipe.write_keys)."""
    try: t = open(pipe.keys_path(), encoding="utf-8").read()
    except OSError: return {}
    return {m[2]: m[1] for m in re.finditer(r'^pcall\(hl\.bind, "([A-Z0-9 +]+)", .*--from key ([\w.-]+)"\)\)$', t, re.M)}

def desk_table(live=None, d=None):
    """{chord: [USE]}: the desktop's own, the shared verbs', the vim layer's (bodges: bodge_uses).
    Nothing about a live bind is read but its chord: `hyprctl -j binds` gives no command (`arg`
    is a number) and no description. A live bind on a chord a kept bodge has, or that the keys
    file binds, is that bodge's; what a desktop bind does is the shortcut sheet's words."""
    lv = live_cached() if live is None else live
    d = pipe.saved() if d is None else d
    mine = set(bound_now().values()) | {canon(b["key"]) for b in pipe.live(d).values() if b.get("key")}
    t = {}
    def add(c, use):
        us = t.setdefault(c, [])
        same = next((u for u in us if u["from"] == use["from"]), None)
        if not same: us.append(use)
        elif use.get("sheet"): same["what"] = use["what"]        # the sheet's words over "a desktop shortcut"
    vj = verbs_json()
    vkeys = {}
    for name, v in vj.items():
        try: vkeys[chord(v["key"])] = name
        except (pipe.Stop, KeyError): pass
    for c, _ in lv or []:
        if c in mine or c in vkeys: continue
        if vimlike(c): add(c, {"from": "vim", "what": "A vim key (Normal mode)", "where": "compositor/vim.lua", "live": True})
        else: add(c, {"from": "desktop", "what": "a desktop shortcut", "where": "compositor/hyprland.lua", "live": True})
    for s in sheet():
        if s["chord"] in vkeys: continue
        add(s["chord"], {"from": "desktop", "what": s["what"], "where": "compositor/hyprland.lua", "live": False, "sheet": True})
    for c, name in vkeys.items():
        add(c, {"from": "verb", "verb": name, "what": vj[name].get("label") or name, "where": "shell/bus/verbs.json", "live": False, "sheet": True})
    for c, what in vim_table().items():
        add(c, {"from": "vim", "what": what, "where": "compositor/vim.lua", "live": False, "sheet": True})
    bound = {c for c, _ in lv or []}
    for c, us in t.items():
        for u in us: u.pop("sheet", None); u["live"] = bool(u.get("live")) or c in bound
    return t

def bindable(d, live, table):
    """{name: chord} of the live (kept) bodges whose key write_keys binds, and {name: why not}: a
    key that isn't one, or one the desktop or a verb has. Two kept bodges on one key (keep()
    refuses that, so only older data): the one bound now keeps it, else neither is bound."""
    ok, why, by, now = {}, {}, {}, bound_now()
    for name in sorted(live):
        k = live[name].get("key")
        if not k: continue
        try: c = chord(k)
        except pipe.Stop: why[name] = f"{k} is not a key"; continue
        u = next((u for u in table.get(c, []) if u["from"] in ("desktop", "verb")), None)
        if u: why[name] = f"{c} is the " + ("desktop's" if u["from"] == "desktop" else "shared verb " + u["what"] + "'s"); continue
        if not pipe.good_name(name): why[name] = "a name that can't be bound"; continue
        by.setdefault(c, []).append(name)
    for c, ns in by.items():
        held = [n for n in ns if now.get(n) == c]
        win = ns[0] if len(ns) == 1 else held[0] if len(held) == 1 else None
        for n in ns:
            if n == win: ok[n] = c
            elif win: why[n] = f"{c} is {win}'s, kept first"
            else: why[n] = f"{c} is also the key of {', '.join(x for x in ns if x != n)}: none is bound until all but one change key"
    return ok, why

def bodge_uses(d, table=None):
    """{chord: [USE]} of every saved bodge with a key."""
    live = pipe.live(d)
    bound, _ = bindable(d, live, desk_table(d=d) if table is None else table)
    out = {}
    for name, b in sorted(d.items()):
        try: c = chord(b.get("key")) if b.get("key") else None
        except pipe.Stop: c = None
        if not c: continue
        out.setdefault(c, []).append({"from": "bodge", "what": str(b.get("title") or name), "where": "bodge " + name, "live": name in bound,
                                      "name": name, "title": str(b.get("title") or name), "kept": name in live, "bound": name in bound})
    return out

def refusal(f): return dict(f, refuse=True)

def check_key(key, name, saved, table, kept=None):
    """(canonical chord or None, [FINDING]); the ones that refuse a save or a keep carry `refuse`:
    a key that isn't one or has no modifier, or that the desktop, a shared verb or another kept
    bodge has. Another bodge not kept: a note (whichever is kept first gets the key)."""
    kept = set(pipe.live(saved)) if kept is None else kept
    f = lambda code, say, level="problem", **kw: dict({"step": "@", "title": "Key", "level": level, "code": code, "say": say}, **kw)
    try: c = chord(key)
    except pipe.Stop as e: return None, [refusal(f("key-malformed", str(e)))]
    out, mods = [], c.split(" + ")[:-1]
    if not set(mods) & {"SUPER", "CTRL", "ALT"} and not re.fullmatch(r"F\d+", c.split(" + ")[-1]):
        out.append(refusal(f("key-bare", f"`{c}` alone would take {said(c)} from every app: add SUPER (SUPER + {c})")))
    for u in table.get(c, []):
        if u["from"] == "desktop": out.append(refusal(f("key-desktop", f"{c} {own(u)} ({u['where']}). Pick another key", **{"with": [u]})))
        elif u["from"] == "verb": out.append(refusal(f("key-verb", f"{c} is the shared verb {u['what']} ({u['where']}). Pick another key", **{"with": [u]})))
        elif u["from"] == "vim" and not any(x["code"] == "key-bare" for x in out):
            out.append(f("key-vim", f"in Normal mode in a native app, {c} is the vim layer's ({u['what']}): there it does that instead", "note", **{"with": [u]}))
    for n, b in sorted(saved.items()):
        if n == name or not b.get("key") or canon(b["key"]) != c: continue
        who = f"the bodge {n}" + (f" ({b['title']})" if b.get("title") and b["title"] != n else "")
        use = {"with": [{"from": "bodge", "what": str(b.get("title") or n), "where": "bodge " + n, "name": n}]}
        if n in kept: out.append(refusal(f("key-bodge", f"{c} is already the key of {who}: pick another, or take it off that one first", **use)))
        else: out.append(f("key-bodge", f"{who}, not kept, has {c} too: whichever is kept first gets it, and the other can't be kept with it", "note", **use))
    if "SUPER" not in mods and not any(x["code"] == "key-bare" for x in out):
        out.append(f("key-plain", f"apps use Ctrl and Alt chords and F-keys: this takes {said(c)} from all of them", "note"))
    return c, out

# --- describing one ----------------------------------------------------------------------
def when_words(at):
    lt = time.localtime(at)
    return time.strftime("today %H:%M", lt) if time.strftime("%F", lt) == time.strftime("%F") else time.strftime("%-d %b %H:%M", lt)

ENDED = {"done": "every step passed", "partly": "done, though part of it didn't apply", "unmet": "it didn't apply", "failed": "it stopped at a step", "refused": "it wasn't run"}

def ask(cmd):
    try: return subprocess.run(cmd, capture_output=True, text=True, timeout=2).stdout
    except (OSError, subprocess.SubprocessError): return ""

def uses_of(c, d=None):
    d = pipe.saved() if d is None else d
    return desk_table(d=d).get(c, []) + bodge_uses(d).get(c, [])

def describe(text, resolve=True):
    """`vibe key`: what a chord does now (pinned in pipeline/plan-doctor.md 2.3)."""
    asked = " ".join(str(text or "").split())
    try: c = chord(asked)
    except pipe.Stop as e: return {"asked": asked, "ok": False, "error": str(e)}
    uses = [dict(u) for u in uses_of(c)]
    shell = os.path.join(plumb.REPO, "shell")
    for u in uses:
        if u["from"] == "bodge":
            r = pipe.last_run(u["name"])
            if r: u["last"] = when_words(r.get("at", 0)) + ", " + ENDED.get(r.get("outcome"), "?") + (" (a dry run)" if r.get("dry") else "")
        elif u["from"] == "verb":
            u["now"] = None
            if resolve and u.get("verb"):
                try: n = json.loads(ask(["qs", "-p", shell, "ipc", "call", "verbs", "resolve", u["verb"]]) or "null")
                except ValueError: n = None
                if isinstance(n, dict):
                    try: app = (json.loads(ask(["hyprctl", "-j", "activewindow"]) or "{}") or {}).get("class", "")
                    except ValueError: app = ""
                    u["now"] = {"how": n.get("how", ""), "what": str(n.get("what", ""))[:120], "app": app}
        elif u["from"] == "vim":
            u["active"] = False
            if resolve:
                try: u["active"] = (json.loads(ask(["qs", "-p", shell, "ipc", "call", "vim", "state"]) or "{}") or {}).get("mode") in ("normal", "files", "visual")
                except (ValueError, AttributeError): pass
    s = said(c)
    if not uses: return {"asked": asked, "ok": True, "chord": c, "said": s, "free": True, "uses": [],
                         "say": f"{s} is free: no shortcut, bodge or shared verb uses it." if "SUPER" in c else
                                f"No desktop shortcut, bodge or shared verb uses {s}, but apps may: chords without Super are theirs."}
    def one(u):
        if u["from"] == "desktop": return f"{s} {own(u)} ({u['where']})"
        if u["from"] == "verb":
            n = u.get("now")
            return f"{s} is the shared verb {u['what']} ({u['where']})" + (f": here it {'presses ' + n['what'] if n['how'] == 'keys' else 'does ' + n['what'] if n['how'] == 'action' else 'runs a bodge' if n['how'] == 'pipe' else 'does nothing'}" if n else "")
        if u["from"] == "vim": return f"in Normal mode in a native app, {s} is the vim layer's: {u['what']} ({u['where']})"
        return f"{s} runs the bodge {u['name']}" + (f" ({u['title']})" if u["title"] != u["name"] else "") + ("" if u["bound"] else ", which isn't kept as it is now, so the key does nothing yet" if not u["kept"] else ", but it isn't bound: another has the key")
    say = one(uses[0]) + "."
    if len(uses) > 1: say += " Also: " + "; ".join(one(u) for u in uses[1:]) + "."
    return {"asked": asked, "ok": True, "chord": c, "said": s, "free": False, "uses": uses, "say": say[:1].upper() + say[1:]}

def candidates():
    return [f"SUPER + F{n}" for n in range(1, 13)] + [f"SUPER + SHIFT + F{n}" for n in range(1, 13)] + [f"SUPER + {x}" for x in "ABCDEFGHIJKLMNOPQRSTUVWXYZ"]

def own(u):
    """'is ...' for a desktop bind, without saying desktop twice."""
    return "is a desktop shortcut" if u["what"] == "a desktop shortcut" else f"is the desktop's own: {u['what']}"

def free(n=20):
    d = pipe.saved()
    taken = set(desk_table(d=d)) | set(bodge_uses(d)) | {c for c, _ in live_cached() or []}     # every live bind, listed anywhere or not
    return [c for c in candidates() if c not in taken][:n]

def every():
    t = {}
    d = pipe.saved()
    for c, us in list(desk_table(d=d).items()) + list(bodge_uses(d).items()): t.setdefault(c, []).extend(us)
    return t
