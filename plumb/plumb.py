"""Plumbing: what a piece of text is, and what can be done with it.

    thing = classify("shell/Theme.qml:12", cwd="/home/me/vibeOS")
      -> {"kind": "file", "text": ..., "title": "Theme.qml:12", "fields": {"path": ..., "line": "12", ...}}
    verbs(thing)   -> [{"id": "edit", "label": "Edit Theme.qml at line 12", "glyph": ...}, ...]
    do(thing, "edit")

The table is plumb/rules.json (its comment explains the format), with the
owner's ~/.config/vibeos/plumb.json in front. Everything that offers "do
something with this" goes through here (Spotlight, the selection key,
`vibe plumb`), so a new kind or verb is one entry and shows up everywhere.
Nothing here guesses with a model, and nothing leaves the machine unless a
verb's own command does.
"""
import json, os, re, subprocess, urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MAX = 20000         # longer than this is only ever "text"

def own_path():
    return os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "vibeos", "plumb.json")

def _read(p):
    """A rules file and what became of it: used, missing, broken (not JSON) or not an object."""
    try: d = json.load(open(p, encoding="utf-8"))
    except FileNotFoundError: return {}, "missing"
    except OSError as e: return {}, f"unreadable: {e.strerror}"
    except ValueError as e: return {}, f"broken: {e}"
    return (d, "used") if isinstance(d, dict) else ({}, "not an object")

def rules():
    """The table: the owner's kinds first, then ours; per kind the owner's verbs, then ours whose id
    they didn't take. Each rule and verb says where it came from (`_from`: yours | vibeOS); one
    entry the owner got wrong is skipped (explain() says why), never the whole table."""
    (base, bs), (own, ost) = _read(os.path.join(HERE, "rules.json")), _read(own_path())
    def kinds(d, frm):
        k = d.get("kinds")
        return [dict(r, _from=frm) if isinstance(r, dict) else {"_bad": True, "_from": frm} for r in (k if isinstance(k, list) else [])]
    def vs(d, frm):
        v = d.get("verbs")
        return {k: [dict(x, _from=frm) for x in l if isinstance(x, dict) and isinstance(x.get("id"), str)]
                for k, l in (v.items() if isinstance(v, dict) else ()) if isinstance(l, list)}
    b, o = vs(base, "vibeOS"), vs(own, "yours")
    verbs, shadowed = {}, {}
    for kind in {*b, *o}:
        ids = {m["id"] for m in o.get(kind, [])}
        verbs[kind] = o.get(kind, []) + [v for v in b.get(kind, []) if v["id"] not in ids]
        shadowed[kind] = [v for v in b.get(kind, []) if v["id"] in ids]
    home = os.path.expanduser("~")
    files = [{"path": own_path().replace(home, "~", 1) if own_path().startswith(home + "/") else own_path(), "state": ost},
             {"path": "plumb/rules.json", "state": bs}]
    return {"kinds": kinds(own, "yours") + kinds(base, "vibeOS"), "verbs": verbs, "shadowed": shadowed, "files": files}

def _paths(path, cwd):
    """Where a path as written could be: as is, under the given directory, under home."""
    p = os.path.expanduser(path)
    if os.path.isabs(p): return [p]
    return [os.path.join(d, p) for d in dict.fromkeys(filter(None, [cwd, os.path.expanduser("~")]))]

def _check(test, f, cwd):
    """A rule's `when`: "" when it holds (and the fields are filled in from disk), else why not."""
    if test in ("file", "dir"):
        if len(f.get("path", "")) < 2: return "too short to be a path"
        if "/" not in f["path"] and "." not in f["path"] and not cwd: return "a bare name and no folder to look in"
        ps = _paths(f["path"], cwd)
        for p in ps:
            if (os.path.isfile if test == "file" else os.path.isdir)(p):
                f["path"] = os.path.normpath(p); f["name"] = os.path.basename(f["path"]) or f["path"]
                return ""
        return f"no such {'file' if test == 'file' else 'folder'}: tried " + ", ".join(ps)
    if test == "commit":
        if not cwd: return "no folder to look for a repository in"
        r = subprocess.run(["git", "-C", cwd, "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        if r.returncode != 0: return f"{cwd} is not in a git repository"
        f["repo"] = r.stdout.strip()
        ok = subprocess.run(["git", "-C", cwd, "cat-file", "-e", f.get("sha", "") + "^{commit}"], capture_output=True).returncode == 0
        return "" if ok else f"no commit {f.get('sha', '')} in {f['repo']}"
    return f"unknown when: {test} (file, dir, commit)"

def _try(r, text, cwd):
    """One rule against the text: (fields, "") or (None, why it didn't take it)."""
    if r.get("_bad"): return None, "broken rule: not an object"
    if not isinstance(r.get("match"), str): return None, "broken rule: no match pattern"
    if not isinstance(r.get("kind"), str) or not r["kind"]: return None, "broken rule: no kind"
    try: m = re.fullmatch(r["match"], text)
    except re.error as e: return None, f"its pattern doesn't compile: {e}"
    if not m: return None, "the text doesn't match its pattern"
    f = {k: v for k, v in m.groupdict().items() if v is not None}
    why = _check(str(r["when"]), f, cwd) if r.get("when") else ""
    return (None, why) if why else (f, "")

LONG = {"kind": "text", "match": "(?s)(?P<text>.+)", "_from": "vibeOS"}

def _thing(r, text, f, cwd):
    for k, t in (r.get("set") if isinstance(r.get("set"), dict) else {}).items(): f[k] = fill(str(t), f)
    if r["kind"] == "color" and f.get("hex"):
        h = f["hex"].lstrip("#"); h = "".join(c * 2 for c in h) if len(h) == 3 else h
        try: f["rgb"] = "rgb(%d, %d, %d)" % tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
        except ValueError: pass
    if cwd: f.setdefault("cwd", cwd)
    title = f.get("name") or f.get("url") or f.get("email") or f.get("sha") or f.get("hex") or " ".join(text.split())
    if f.get("line"): title += ":" + f["line"]
    return {"kind": r["kind"], "text": text, "title": short(title, 60), "fields": f}

def classify(text, cwd=None):
    text = (text or "").strip()
    if not text: return None
    for r in rules()["kinds"] if len(text) <= MAX else [LONG]:
        f, _ = _try(r, text, cwd)
        if f is not None: return _thing(r, text, f, cwd)
    return None

NEEDS = {"line": "a line number"}

def explain(text, cwd=None):
    """Why TEXT is what classify() says: each rule in the order tried and why it failed, the one
    that took it, and each verb for that kind, where it came from, and why one isn't offered."""
    text = (text or "").strip()
    rs = rules()
    out = {"text": short(text, 80), "length": len(text), "long": len(text) > MAX, "files": rs["files"],
           "kind": None, "rule": None, "rules": [], "fields": None, "verbs": []}
    if not text: return out
    thing = None
    for n, r in enumerate(rs["kinds"] if not out["long"] else [LONG], 1):
        row = {"n": n, "kind": r.get("kind") if isinstance(r.get("kind"), str) else None, "from": r["_from"],
               "match": str(r.get("match", ""))[:80], "when": r.get("when")}
        if thing: row.update(verdict="not tried", why="")
        else:
            f, why = _try(r, text, cwd)
            if f is None: row.update(verdict="failed", why=why)
            else:
                thing = _thing(r, text, f, cwd)
                out.update(kind=thing["kind"], rule=n, fields=thing["fields"])
                row.update(verdict="matched", why="")
        out["rules"].append(row)
    if not thing: return out
    offered, skipped = [], []
    for v in rs["verbs"].get(thing["kind"], []):
        x = {"id": v["id"], "label": fill(str(v.get("label", v["id"])), thing["fields"]), "glyph": v.get("glyph", ""), "from": v["_from"]}
        if v.get("if") and not thing["fields"].get(v["if"]):
            skipped.append(dict(x, offered=False, why=f"needs {NEEDS.get(v['if'], 'a ' + str(v['if']))} (`if`: {v['if']})"))
        else: offered.append(dict(x, offered=True))
    out["verbs"] = offered + skipped + [{"id": v["id"], "label": str(v.get("label", v["id"])), "from": "vibeOS", "offered": False, "why": "replaced by yours"}
                                        for v in rs["shadowed"].get(thing["kind"], [])]
    return out

def short(s, n=36):
    s = re.sub(r"^https?://(www\.)?", "", " ".join(str(s).split()))
    return s if len(s) <= n else s[:n - 1] + "…"

def fill(template, f):
    def one(m):
        v = f.get(m.group(1), "")
        return urllib.parse.quote(v, safe="") if m.group(2) == "q" else short(v, 12 if m.group(1) == "sha" else 36) if m.group(2) == "short" else v
    return re.sub(r"\{(\w+)(?::(\w+))?\}", one, template)

def verbs(thing):
    out = []
    for v in rules()["verbs"].get(thing["kind"], []):
        if v.get("if") and not thing["fields"].get(v["if"]): continue
        out.append({"id": v["id"], "label": fill(v.get("label", v["id"]), thing["fields"]), "glyph": v.get("glyph", "")})
    return out

def do(thing, verb_id):
    """Run a verb. Returns "" or what went wrong."""
    v = next((v for v in rules()["verbs"].get(thing["kind"], []) if v.get("id") == verb_id), None)
    if not v: return f"no verb {verb_id!r} for a {thing['kind']}"
    f = thing["fields"]
    try:
        if "copy" in v:
            subprocess.run(["wl-copy"], input=fill(v["copy"], f).encode(), check=True)
        elif "ipc" in v:
            subprocess.Popen(["qs", "-p", os.path.join(REPO, "shell"), "ipc", "call", *[fill(a, f) for a in v["ipc"]]],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        else:
            subprocess.Popen([fill(a, f) for a in v["run"]], cwd=f.get("cwd") if os.path.isdir(f.get("cwd", "")) else None,
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    except (OSError, subprocess.CalledProcessError, KeyError) as e:
        return str(e)
    return ""

def selection():
    """What is selected right now, in whatever app: the primary selection."""
    try: return subprocess.run(["wl-paste", "--primary", "--no-newline"], capture_output=True, text=True, timeout=2).stdout
    except (OSError, subprocess.TimeoutExpired): return ""
