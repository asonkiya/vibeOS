"""Bodges: a few stages joined with |, each handing its output to the next.

    selection | sh: tr a-z A-Z | paste
    do youtube.com transcript | save ~/notes/{date}-video.txt
    clipboard | do discord.com draft text
    do tmux:vibeos read | ask what went wrong here?

Stages (the first word says which; the text coming in is "the input"):
  selection, clipboard        what is selected / on the clipboard
  text WORDS                  those words
  read PATH                   a file's text
  do ID ACTION [k=v ...]      a surface's action (as `vibe do`); a bare word among the
                              arguments (`text`) is given the input; the output is its answer
  eval ID JS                  a JS expression in a page or app window; `input` is the input
  sh: COMMAND                 a shell command: input on stdin, output from stdout
  copy                        input to the clipboard (and passed on)
  paste                       input pasted into the window in front (never typed: a line
                              break typed into a chat would send the message)
  save PATH, append PATH      input to a file
  open [VERB]                 plumb the input: what `vibe plumb` would do with it
  ask [WORDS]                 to the vibe HUD: the input as the thing asked about
  notify [TITLE]              a notification
{date} and {time} in a PATH are filled in. A saved bodge (bodges.json in
~/.config/vibeos, `vibe bodge`) has a name, a title, and optionally `on` (a
plumbing kind, or "any": it is then a verb for such things, in Spotlight and on
the selection key, and starts with the thing as its input) and `key` (a chord
that runs it). `sh:` stages are the owner's: refused when the vibe agent runs it.
"""
import asyncio, json, os, re, shlex, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import plumb

class Stop(Exception): pass

def own_path():
    return os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "vibeos", "bodges.json")

def saved():
    try: d = json.load(open(own_path(), encoding="utf-8"))
    except (OSError, ValueError): return {}
    return {k: v for k, v in d.items() if isinstance(v, dict) and isinstance(v.get("pipe"), str)}

def split(pipe):
    """Stages: split on | outside quotes; after `sh:` only a ` | ` followed by a stage word ends it."""
    words = "selection|clipboard|text|read|do|eval|sh:|copy|paste|save|append|open|ask|notify"
    out, cur, quote, i = [], "", None, 0
    while i < len(pipe):
        c = pipe[i]
        if quote:
            quote = None if c == quote else quote
        elif c in "'\"":
            quote = c
        elif c == "|" and (not cur.lstrip().startswith("sh:") or re.match(rf"\|\s*({words})(\s|$)", pipe[i:])):
            out.append(cur.strip()); cur = ""; i += 1; continue
        cur += c; i += 1
    out.append(cur.strip())
    if not all(out): raise Stop("an empty stage in: " + pipe)
    return out

def path(p):
    return os.path.expanduser(p.replace("{date}", time.strftime("%Y-%m-%d")).replace("{time}", time.strftime("%H%M%S")))

def as_text(v):
    return v if isinstance(v, str) else "" if v is None else json.dumps(v, ensure_ascii=False, indent=2)

def stage(s, data, bus):
    """One stage: text in, text out. `bus` is (resolve, request) from bin/vibe."""
    head, _, rest = s.partition(" ")
    rest = rest.strip()
    if s.startswith("sh:"):
        if os.environ.get("VIBEOS_AGENT"): raise Stop("sh: stages are the owner's to run, not the agent's")
        r = subprocess.run(["sh", "-c", s[3:].strip()], input=data, capture_output=True, text=True, timeout=120)
        if r.returncode != 0: raise Stop(f"`{s[3:].strip()[:40]}` failed: {r.stderr.strip()[-200:] or r.returncode}")
        return r.stdout
    if head == "selection": return plumb.selection()
    if head == "clipboard": return subprocess.run(["wl-paste", "--no-newline"], capture_output=True, text=True).stdout
    if head == "text": return rest[1:-1] if len(rest) > 1 and rest[0] == rest[-1] and rest[0] in "'\"" else rest
    if head == "read": return open(path(rest), encoding="utf-8", errors="replace").read()
    if head in ("save", "append"):
        if not rest: raise Stop(head + " needs a path")
        p = path(rest); os.makedirs(os.path.dirname(p) or ".", exist_ok=True)
        with open(p, "a" if head == "append" else "w", encoding="utf-8") as f: f.write(data + ("\n" if head == "append" and not data.endswith("\n") else ""))
        return data
    if head == "copy":
        subprocess.run(["wl-copy"], input=data.encode(), check=True); return data
    if head == "paste":
        subprocess.run(["wl-copy"], input=data.encode(), check=True)
        cls = (json.loads(subprocess.run(["hyprctl", "-j", "activewindow"], capture_output=True, text=True).stdout or "{}") or {}).get("class", "")
        term = re.search(r"foot|kitty|alacritty|ghostty|wezterm|terminal", cls, re.I)
        time.sleep(0.15)
        subprocess.run(["wtype", "-M", "ctrl", *(["-M", "shift"] if term else []), "-k", "v", "-m", "ctrl", *(["-m", "shift"] if term else [])])
        return data
    if head == "notify":
        subprocess.run(["notify-send", rest or "vibe", data[:400]]); return data
    if head == "ask":
        shell = os.path.join(plumb.REPO, "shell")
        subprocess.run(["qs", "-p", shell, "ipc", "call", "vibe", "quote", data[:8000]], capture_output=True)
        if rest: subprocess.run(["qs", "-p", shell, "ipc", "call", "vibe", "ask", rest], capture_output=True)
        return data
    if head == "open":
        t = plumb.classify(data, None)
        if not t: raise Stop("nothing to open")
        vs = plumb.verbs(t)
        err = plumb.do(t, rest or (vs[0]["id"] if vs else ""))
        if err: raise Stop(err)
        return data
    if head in ("do", "eval"):
        w = shlex.split(rest)
        if len(w) < 2: raise Stop(f"{head} needs an id and " + ("an action" if head == "do" else "code"))
        resolve, request = bus
        if head == "eval":
            r = request({"type": "eval", "id": resolve(w[0]), "code": "((input) => (" + rest.split(None, 1)[1].strip("'\"") + f"))({json.dumps(data)})"}, "eval-result")
        else:
            args = {}
            for a in w[2:]:
                k, eq, v = a.partition("=")
                try: args[k] = json.loads(v) if eq else data
                except ValueError: args[k] = v
            r = request({"type": "invoke", "id": resolve(w[0]), "action": w[1], "args": args}, "result")
        if not r.get("ok"): raise Stop(f"{w[0]}: {r.get('error')}")
        return as_text(r.get("value"))
    raise Stop(f"no such stage: {head}")

def run(pipe, data="", bus=None):
    """Run a pipe (or a saved bodge's name). Returns its last output."""
    pipe = saved().get(pipe, {}).get("pipe", pipe)
    for s in split(pipe):
        try: data = stage(s, data or "", bus)
        except Stop: raise
        except Exception as e: raise Stop(f"{s.split()[0]}: {e}")
    return data

def save(name, pipe, title="", on="", key=""):
    split(pipe)
    d = saved(); d[name] = {k: v for k, v in {"pipe": pipe, "title": title, "on": on, "key": key}.items() if v}
    os.makedirs(os.path.dirname(own_path()), exist_ok=True)
    json.dump(d, open(own_path(), "w", encoding="utf-8"), indent=2, ensure_ascii=False)
    write_keys(d)

def remove(name):
    d = saved()
    if d.pop(name, None) is None: return False
    json.dump(d, open(own_path(), "w", encoding="utf-8"), indent=2, ensure_ascii=False); write_keys(d)
    return True

def write_keys(d):
    """The chords, as a file compositor/hyprland.lua loads (it has no JSON reader)."""
    vibe = os.path.join(plumb.REPO, "bin", "vibe")
    lines = ["-- Written by `vibe bodge` from bodges.json: don't edit."]
    for name, b in sorted(d.items()):
        if re.fullmatch(r"[A-Za-z0-9 +_]+", b.get("key", "")) and re.fullmatch(r"[\w.-]+", name):
            lines.append(f'hl.bind("{b["key"]}", hl.dsp.exec_cmd("{vibe} run {name}"))')
    open(os.path.join(os.path.dirname(own_path()), "bodge-keys.lua"), "w").write("\n".join(lines) + "\n")
    subprocess.run(["hyprctl", "reload"], capture_output=True)
