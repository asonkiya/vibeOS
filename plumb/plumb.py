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

def rules():
    def read(p):
        try: return json.load(open(p, encoding="utf-8"))
        except (OSError, ValueError): return {}
    base, own = read(os.path.join(HERE, "rules.json")), read(own_path())
    verbs = {}
    for kind in {*base.get("verbs", {}), *own.get("verbs", {})}:
        mine = own.get("verbs", {}).get(kind, [])
        verbs[kind] = mine + [v for v in base.get("verbs", {}).get(kind, []) if v.get("id") not in {m.get("id") for m in mine}]
    return {"kinds": own.get("kinds", []) + base.get("kinds", []), "verbs": verbs}

def _paths(path, cwd):
    """Where a path as written could be: as is, under the given directory, under home."""
    p = os.path.expanduser(path)
    if os.path.isabs(p): return [p]
    return [os.path.join(d, p) for d in dict.fromkeys(filter(None, [cwd, os.path.expanduser("~")]))]

def _when(test, f, cwd):
    if test in ("file", "dir"):
        if len(f["path"]) < 2 or ("/" not in f["path"] and "." not in f["path"] and not cwd): return False
        for p in _paths(f["path"], cwd):
            if (os.path.isfile if test == "file" else os.path.isdir)(p):
                f["path"] = os.path.normpath(p); f["name"] = os.path.basename(f["path"]) or f["path"]
                return True
        return False
    if test == "commit":
        if not cwd: return False
        r = subprocess.run(["git", "-C", cwd, "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        if r.returncode != 0: return False
        f["repo"] = r.stdout.strip()
        return subprocess.run(["git", "-C", cwd, "cat-file", "-e", f["sha"] + "^{commit}"], capture_output=True).returncode == 0
    return False

def classify(text, cwd=None):
    text = (text or "").strip()
    if not text: return None
    table = rules()["kinds"] if len(text) <= MAX else [{"kind": "text", "match": "(?s)(?P<text>.+)"}]
    for r in table:
        try: m = re.fullmatch(r["match"], text)
        except re.error: continue
        if not m: continue
        f = {k: v for k, v in m.groupdict().items() if v is not None}
        if r.get("when") and not _when(r["when"], f, cwd): continue
        for k, t in (r.get("set") or {}).items(): f[k] = fill(t, f)
        if r["kind"] == "color":
            h = f["hex"].lstrip("#"); h = "".join(c * 2 for c in h) if len(h) == 3 else h
            f["rgb"] = "rgb(%d, %d, %d)" % tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
        if cwd: f.setdefault("cwd", cwd)
        title = f.get("name") or f.get("url") or f.get("email") or f.get("sha") or f.get("hex") or " ".join(text.split())
        if f.get("line"): title += ":" + f["line"]
        return {"kind": r["kind"], "text": text, "title": short(title, 60), "fields": f}
    return None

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
