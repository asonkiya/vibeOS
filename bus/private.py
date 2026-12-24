"""The private list: sites and apps nothing on the bus may read or drive.

Two files, read together: the defaults (bus/private-hosts.txt, in the repo)
and the owner's own (~/.config/vibeos-private/hosts: outside the repo, and
outside the directories the vibe agent may edit). The bus enforces it
(bus/vibeos-bus), the browser extension keeps scripts out of those pages, and
`vibe shot` blacks their windows out of screenshots.
"""
import os, re

DEFAULTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "private-hosts.txt")

def own_path():
    return os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "vibeos-private", "hosts")

def entry(text):
    """One line as an entry: a bare host (scheme, path and www. dropped), or app:/tmux: as written."""
    e = text.split("#")[0].strip()
    if not e: return ""
    if re.match(r"^(app|tmux):\S+$", e): return e
    e = re.sub(r"^[a-z]+://", "", e.lower()).split("/")[0].split(":")[0]
    e = e[4:] if e.startswith("www.") else e
    return e if re.match(r"^[a-z0-9-]+(\.[a-z0-9-]+)+$", e) else ""

def load():
    out = set()
    for path in (DEFAULTS, own_path()):
        try: lines = open(path, encoding="utf-8").read().splitlines()
        except OSError: continue
        out.update(filter(None, map(entry, lines)))
    return out

def stamp():
    """Changes when either file does."""
    def one(p):
        try: s = os.stat(p); return (s.st_mtime_ns, s.st_size)
        except OSError: return None
    return (one(DEFAULTS), one(own_path()))

def is_private(surface, entries):
    """surface: web:<host>, app:<id>, tmux:<session>."""
    if not isinstance(surface, str): return False
    if surface.startswith("web:"):
        host = surface[4:].lower()
        return any(host == e or host.endswith("." + e) for e in entries if ":" not in e)
    return surface in entries

def hosts(entries):
    return sorted(e for e in entries if ":" not in e)

def add(text):
    """Append to the owner's file. Returns the entry, or "" if it isn't one."""
    e = entry(text)
    if not e: return ""
    path = own_path()
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    if e not in load():
        with open(path, "a", encoding="utf-8") as f: f.write(e + "\n")
        os.chmod(path, 0o600)
    return e
