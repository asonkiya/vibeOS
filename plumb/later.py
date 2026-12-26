"""Saved for later: ~/.local/share/vibeos/later.jsonl, written by the shared verb `later`
(Super+D, shell/bus/verbs.json) a line {"title", "url", "at": ms} per save, and read by Spotlight.

Removing appends a tombstone, {"url", "removed": true, "at"}, instead of rewriting the file: the
verb's append takes no lock, and a rewrite could lose a save made at that moment. Reading (the same
in shell/launcher/Providers.qml): newest line first, the first line for each url decides, a
tombstone drops it, then the first 40. Saving it again brings it back. URLs are compared exactly
(github.com/x and github.com/x/ are two).
"""
import json, os, time

SHOWN = 40

def path(): return os.path.expanduser("~/.local/share/vibeos/later.jsonl")

def _lines():
    try: f = open(path(), encoding="utf-8", errors="replace")
    except OSError: return []
    out = []
    with f:
        for l in f:
            try: d = json.loads(l)
            except ValueError: continue
            if isinstance(d, dict) and isinstance(d.get("url"), str) and d["url"]: out.append(d)
    return out

def _latest():
    seen, out = set(), []
    for d in reversed(_lines()):
        if d["url"] in seen: continue
        seen.add(d["url"])
        if not d.get("removed"): out.append({"url": d["url"], "title": str(d.get("title") or ""), "at": d.get("at")})
    return out

def items(): return _latest()[:SHOWN]

def has(url): return any(d["url"] == url for d in _latest())

def _append(d):
    os.makedirs(os.path.dirname(path()), exist_ok=True)
    fd = os.open(path(), os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f: f.write(json.dumps(dict(d, at=int(time.time() * 1000)), ensure_ascii=False) + "\n")

def add(url, title=""):
    url = url.strip()
    if not url or any(c in url for c in "\r\n\t "): raise ValueError("not an address: " + url[:60])
    _append({"title": " ".join(title.split()), "url": url})

def remove(x):
    """By address, or by its number in items(). Lines appended: 0 when nothing matched."""
    x = x.strip()
    its = items()
    if x.isdigit() and 0 < int(x) <= len(its): x = its[int(x) - 1]["url"]
    if not has(x): return 0
    _append({"url": x, "removed": True})
    return 1
