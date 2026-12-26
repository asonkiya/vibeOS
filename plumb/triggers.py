"""A bodge's `when`: running it by itself (`vibe triggers`, started with the shell).

    every 30m | every 2h        again and again (counted from when the desktop started)
    at 9:00 [weekdays|weekends|mon,thu]
                                at that time of day; a time that passed while the
                                desktop was off is not made up for
    file ~/Downloads/*.pdf      a file of that name appears (and has stopped growing);
                                the bodge's input is its path
    app CLASS                   a window of that app opens (a regex on its class; not on
                                the agent's desktop); the input is the class
    copy                        something new is copied; the input is the text. Not what a
                                password manager marks as secret, nor anything copied
                                while a private window is in front
    verb NAME                   after that shared verb was used (shell/bus/Verbs.qml says so)
    event NAME                  `vibe event NAME [TEXT]` was run; the input is TEXT

Only bodges the owner has kept run (pipe.live), one run of each at a time, and
never twice within two seconds. A run is `vibe run --kept NAME INPUT` (refused if
what is saved has changed since it was kept), so it leaves the same record of its
steps and a notification when it stops on an error; an `only` step is how one is
made to apply to some things and not others. What a vibe agent run may have caused
(an event it raised, or a copy, a file, a window while one is going) runs as the
agent's: no `sh:`, `keys` or clicks. What a bodge run from here copies starts no
other. The input goes to the run on stdin, not in its command line (`ps` would show it).

Why a bodge did or didn't run, in $XDG_RUNTIME_DIR/vibeos/: triggers.jsonl, a journal (each
run started and how it ended, each time one was not started and why; the same reason again
within a minute is counted, not written; what was copied or sent with an event is never
written, only its length), and triggers.json, the state now (each bodge with a `when`:
listening, or why not; its last decision; the next time; a heartbeat every 30 s).
`vibe triggers --status` and `--log` read them. Errors go to triggers.log and the daemon goes on.
"""
import glob, json, os, re, select, socket, subprocess, tempfile, time, traceback
import pipe

DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
HELP = "when: every 30m, at 9:00 [weekdays], file GLOB, app CLASS, copy, verb NAME or event NAME"

def parse(when):
    """A `when` as (kind, what); pipe.Stop if it isn't one."""
    if not isinstance(when, str): raise pipe.Stop(HELP)
    w = " ".join(when.split())
    m = re.fullmatch(r"every (\d+) ?(s|m|h)\w*", w)
    if m:
        secs = int(m[1]) * {"s": 1, "m": 60, "h": 3600}[m[2]]
        if secs < 30: raise pipe.Stop("every: 30 seconds at the least")
        return "every", secs
    m = re.fullmatch(r"at (\d{1,2})[:.](\d\d)(?: (.+))?", w)
    if m and int(m[1]) < 24 and int(m[2]) < 60:
        d = (m[3] or "").lower()
        days = list(range(7)) if not d else [0, 1, 2, 3, 4] if d == "weekdays" else [5, 6] if d == "weekends" else \
               [DAYS.index(x[:3]) for x in re.split(r"[ ,]+", d) if x[:3] in DAYS]
        if not days: raise pipe.Stop("at: the days are weekdays, weekends, or mon,tue...")
        return "at", (int(m[1]), int(m[2]), days)
    head, _, arg = w.partition(" ")
    if head == "file" and arg: return "file", os.path.expanduser(arg)
    if head == "app" and arg:
        try: re.compile(arg)
        except re.error as e: raise pipe.Stop(f"app: {e}")
        return "app", arg
    if w == "copy": return "copy", None
    if head == "verb" and re.fullmatch(r"\w+", arg): return "event", "verb:" + arg
    if head == "event" and re.fullmatch(r"[\w:.-]+", arg): return "event", arg
    raise pipe.Stop(HELP)

def mtime(p):
    try: return os.stat(p).st_mtime_ns
    except OSError: return 0

def log(msg):
    p = os.path.join(pipe.run_dir(), "triggers.log")
    try:
        if os.path.exists(p) and os.path.getsize(p) > 200000: os.replace(p, p + ".1")      # two files of 200 kB at most
        with open(p, "a") as f: f.write(time.strftime("%F %T ") + msg.rstrip("\n") + "\n")
    except OSError: pass

def hypr_events():
    """Hyprland's event socket, or None."""
    try:
        s = socket.socket(socket.AF_UNIX)
        s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], "hypr", os.environ["HYPRLAND_INSTANCE_SIGNATURE"], ".socket2.sock"))
        s.setblocking(False)
        return s
    except (OSError, KeyError): return None

secret = pipe.secret_types

WHY = {"running": "it was still running", "too-soon": "it had run less than 2 s before", "not-kept": "it isn't kept as it is now",
       "bad-when": "its when isn't understood", "private-front": "a private window was in front", "secret": "a password manager marked it secret",
       "agent-desktop": "the window opened on the agent's desktop"}

def cause_of(kind, what, text=""):
    """What set it off, in words: never what was copied or sent, only how long it was."""
    n = len(text or "")
    if kind == "copy": return f"copy, {n:,} character{'s' * (n != 1)}" if text else "copy"
    if kind == "event": return ("verb " + what[5:] if what.startswith("verb:") else "event " + what) + (f", {n:,} character{'s' * (n != 1)}" if text else "")
    if kind == "file":
        h = os.path.expanduser("~")
        return "file " + ("~" + text[len(h):] if text.startswith(h + "/") else text)
    if kind == "app": return "app " + (text or what)
    return what if isinstance(what, str) else ""

def private_file(p, size):
    """Append-only, only ours, two files of `size` at most."""
    try:
        if os.path.exists(p) and os.path.getsize(p) > size: os.replace(p, p + ".1")
        return os.fdopen(os.open(p, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600), "a")
    except OSError: return None

def journal(t, name, what, why="", cause="", **kw):
    """A line in triggers.jsonl, and the bodge's `last` in triggers.json. A skip for the same
    reason within 60 s of the last one written is counted into the next line instead."""
    now = time.time()
    e = {"at": round(now, 2), "name": name, "when": t.get("whens", {}).get(name, ""), "what": what}
    if why: e["why"], e["say"] = why, kw.pop("say", None) or WHY.get(why, why)
    elif what == "fired": e["say"] = "it ran"
    if cause: e["cause"] = cause
    e.update(kw)
    if name and what in ("fired", "skipped"):
        t.setdefault("last", {})[name] = {k: e.get(k) for k in ("at", "what", "why", "say", "cause", "run")}
        t["dirty"] = True
    jl = t.setdefault("jlast", {})
    w = jl.get(name)
    if what == "skipped" and w and w[0] == why and now - w[1] < 60: w[2] += 1; return
    if w and w[2]: e["repeats"] = w[2]
    jl[name] = [why if what == "skipped" else None, now, 0]
    f = private_file(os.path.join(pipe.run_dir(), "triggers.jsonl"), 256000)
    if f:
        with f: f.write(json.dumps(e, ensure_ascii=False) + "\n")

def next_time(kind, what, s, now):
    if kind == "every": return s.get("next")
    if kind != "at": return None
    b = time.localtime(now)
    for n in range(8):
        lt = time.localtime(time.mktime((b.tm_year, b.tm_mon, b.tm_mday + n, what[0], what[1], 0, 0, 0, -1)))
        if lt.tm_wday in what[2] and time.mktime(lt) + 60 > now and s.get("day") != time.strftime("%F", lt): return time.mktime(lt)
    return None

def write_status(t, now, force=False):
    """triggers.json: after a decision (once a second at most), when the rules change, and
    every 30 s, so a reader can tell the daemon is alive (the shell: `beat` under 90 s old)."""
    wall = time.time()
    if not (force or wall - t.get("status_at", 0) >= 30 or (t.get("dirty") and wall - t.get("decided_at", 0) >= 1)): return
    if t.get("dirty"): t["decided_at"] = wall
    t["dirty"], t["status_at"], bodges = False, wall, {}
    for name, kind, what, key in t["rules"]:
        m = t["memory"].get(key)
        b = {"when": key[1], "state": "listening", "next": next_time(kind, what, m[0], now) if m else None}
        if name in t.get("last", {}): b["last"] = t["last"][name]
        if name in t["fired"]: b["fired"] = round(t["fired"][name], 2)
        if name in t.get("ends", {}): b["ended"] = t["ends"][name]
        bodges[name] = b
    for name, kind, what, why, when in t.get("idle", []):
        b = {"when": when, "state": why, "say": WHY[why] + (": " + str(what) if why == "bad-when" else "")}
        if name in t.get("last", {}): b["last"] = t["last"][name]
        bodges[name] = b
    p = os.path.join(pipe.run_dir(), "triggers.json")
    try:
        with os.fdopen(os.open(p + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
            json.dump({"v": 1, "pid": os.getpid(), "started": t.get("started", wall), "beat": wall, "hypr": bool(t["hypr"]), "copy": bool(t["clip"]), "bodges": bodges}, f, ensure_ascii=False)
        os.replace(p + ".tmp", p)
    except OSError: pass

def fresh(kind, what, now):
    return {"next": now + what} if kind == "every" else {"day": ""} if kind == "at" else \
           {"seen": set(glob.glob(what)), "new": {}} if kind == "file" else {}

def file_step(s, there, now, fire):
    """New files that have kept one size for a second are offered, one by one; one that
    can't be fired yet (the bodge is busy) is offered again on the next round."""
    s["seen"] &= there
    for p in sorted(there - s["seen"]):
        size = os.path.getsize(p) if os.path.exists(p) else -1
        was = s["new"].get(p)
        if not was or was[0] != size: s["new"][p] = (size, now)
        elif now - was[1] >= 1 and fire(p): s["seen"].add(p); s["new"].pop(p)
    for p in [p for p in s["new"] if p not in there]: s["new"].pop(p)

def serve(vibe, events, front_private, agent_running=pipe.agent_running):
    open(events, "w").close()
    os.chmod(events, 0o600)
    t = {"vibe": vibe, "ev": open(events), "front_private": front_private, "agent": agent_running,
         "stamp": None, "rules": [], "memory": {}, "running": {}, "fired": {}, "ended": {},
         "hypr": hypr_events(), "buf": b"", "hypr_tried": time.time(),
         "clip": None, "clip_since": 0, "clip_last": None, "clip_next": 0, "clip_wait": 1,
         "pid": os.getpid(), "started": time.time(), "jlast": {}, "idle": [], "rid": {}, "status_at": 0, "last": {}, "ends": {}, "whens": {}}
    log("started")
    journal(t, "", "daemon", "started", say="the trigger daemon started")
    while True:
        try: tick(t)
        except Exception:
            log(traceback.format_exc()); time.sleep(1)

def fire(t, name, text="", agent=False, cause="", key=None):
    now = time.time()
    if name in t["running"] or now - t["fired"].get(name, 0) < 2:
        journal(t, name, "skipped", "running" if name in t["running"] else "too-soon", cause); return False
    t["fired"][name] = now
    text = (text or "").encode()[:100000].decode("utf-8", "ignore")
    env = {k: v for k, v in os.environ.items() if k != "VIBEOS_AGENT"}
    env["VIBEOS_TRIGGERED"] = "1"
    if agent: env["VIBEOS_AGENT"] = "1"
    t.setdefault("why", {})[name] = key
    rid = t.setdefault("rid", {})[name] = pipe.new_run_id(now)
    # The input on stdin, from a file already unlinked: never in the command line, and the
    # daemon never waits on a pipe the run doesn't read.
    os.makedirs(pipe.run_dir(), exist_ok=True)
    with tempfile.TemporaryFile(dir=pipe.run_dir()) as f:
        f.write(text.encode()); f.seek(0)
        t["running"][name] = subprocess.Popen([t["vibe"], "run", "--from", "trigger", "--cause", cause, "--run-id", rid, "--kept", "--stdin", name],
                                              stdin=f, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env)
    journal(t, name, "fired", cause=cause, run=rid, agent=bool(agent))
    return True

def rules_from(t, now):
    st = (mtime(pipe.own_path()), mtime(pipe.kept_path()))
    if st == t["stamp"]: return
    d = pipe.read_saved()
    # Half written, emptied by an editor, not JSON: keep what was there, fire nothing (the run
    # would find no bodge), and look again next round.
    t["transient"] = d is None and bool(t["rules"]) and os.path.exists(pipe.own_path())
    if t["transient"]: return
    t["stamp"], rules, live = st, [], pipe.live(d or {})
    t["idle"], t["whens"] = [], {n: b["when"] for n, b in (d or {}).items() if b.get("when")}
    for name, b in (d or {}).items():
        if b.get("when") and name not in live:
            try: kind, what = parse(b["when"])
            except Exception: kind, what = None, None
            t["idle"].append((name, kind, what, "not-kept", b["when"]))
    for name, b in live.items():
        if not b.get("when"): continue
        try: kind, what = parse(b["when"])
        except Exception as e: t["idle"].append((name, None, str(e) or HELP, "bad-when", b["when"])); continue
        key = (name, b["when"])
        # Remembered by name and `when`, so a bodge that comes back as it was keeps its day, clock and files.
        if key not in t["memory"]: t["memory"][key] = [fresh(kind, what, now), now]
        rules.append((name, kind, what, key))
    t["rules"] = rules
    want = any(k == "copy" for _, k, _, _ in rules)
    if t["clip"] and not want: t["clip"].kill(); t["clip"].wait(); t["clip"] = None
    write_status(t, now, force=True)

def idle(t, kind, test, cause):
    """Something that would have set off a bodge not kept as it is now."""
    for name, k, what, why, _ in t.get("idle", []):
        if k == kind and why == "not-kept" and test(what): journal(t, name, "skipped", why, cause)

def agent_recent(t, now):
    """The agent's doing: a run is going, or one was going within the last 5 s (a window it
    opened, a file it saved, may show up a moment after it has finished)."""
    if t["agent"](): t["agent_seen"] = now
    return now - t.get("agent_seen", -1e9) < 5

def tick(t):
    now = t["clock"]() if "clock" in t else time.time()
    for n in [n for n, p in t["running"].items() if p.poll() is not None]:
        rc = t["running"].pop(n).returncode; t["ended"][n] = now
        rid = t.get("rid", {}).get(n)
        r = next((r for r in pipe.read_runs(n)["runs"] if r.get("id") == rid), None) if rid else None
        o = r.get("outcome", "none") if r else "none"
        t.setdefault("ends", {})[n] = {"at": round(time.time(), 2), "run": rid, "rc": rc, "outcome": o}
        journal(t, n, "ended", run=rid, rc=rc, outcome=o, secs=round(time.time() - t["fired"].get(n, time.time()), 1))
        t["dirty"], t["decided_at"] = True, 0        # into triggers.json this round, not at the next beat
        if rc in (3, 4):
            log(f"{n}: not run: " + ("no bodge of that name (bodges.json mid-write?)" if rc == 3 else "not kept as it is now"))
            m = t["memory"].get(t.get("why", {}).get(n))
            if rc == 3 and m and "day" in m[0] and m[0].get("tries", 0) < 3: m[0]["day"] = ""; m[0]["tries"] = m[0].get("tries", 0) + 1     # an `at`: again this minute
        elif rc: log(f"{n}: the run stopped (exit {rc}; its notification and bodge-runs/{n}.json say why)")
    rules_from(t, now)
    rules = t["rules"]
    active = {key for *_, key in rules}
    for k in [k for k, m in t["memory"].items() if k not in active and now - m[1] > 60]: del t["memory"][k]
    if any(k == "copy" for _, k, _, _ in rules) and not t["clip"] and now >= t["clip_next"]:
        try:
            t["clip"] = subprocess.Popen(["wl-paste", "--watch", "echo"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            os.set_blocking(t["clip"].stdout.fileno(), False)
            t["clip_since"] = now
        except OSError as e:
            log(f"wl-paste: {e}"); t["clip_next"], t["clip_wait"] = now + t["clip_wait"], min(t["clip_wait"] * 2, 60)

    agent_recent(t, now)                # looked at every round, so a run that just ended still counts
    lt = time.localtime(now)
    if t.get("transient"): rules = []      # times wait (an `at` has its whole minute), events stay in the file
    for name, kind, what, key in rules:
        t["memory"][key][1] = now
        s = t["memory"][key][0]
        if kind == "every" and now >= s["next"]:
            s["next"] = now + what; fire(t, name, cause=cause_of(kind, key[1]))
        elif kind == "at" and (lt.tm_hour, lt.tm_min) == what[:2] and lt.tm_wday in what[2] and s["day"] != time.strftime("%F", lt):
            if s.get("tday") != time.strftime("%F", lt): s["tday"], s["tries"] = time.strftime("%F", lt), 0
            if fire(t, name, cause=cause_of(kind, key[1]), key=key): s["day"] = time.strftime("%F", lt)
        elif kind == "file":
            there = {p for p in glob.glob(what) if not re.search(r"\.(part|crdownload|tmp)$", p) and not os.path.basename(p).startswith(".")}
            file_step(s, there, now, lambda p: fire(t, name, p, agent_recent(t, now), cause_of(kind, what, p)))

    for line in ([] if t.get("transient") else t["ev"].read().splitlines()):
        try: e = json.loads(line)
        except ValueError: continue
        if not isinstance(e, dict): continue
        txt = str(e.get("text") or "")
        cause = cause_of("event", str(e.get("name")), txt)
        for name, kind, what, _ in rules:
            if kind == "event" and what == e.get("name"): fire(t, name, txt, bool(e.get("agent")) or agent_recent(t, now), cause)
        idle(t, "event", lambda what: what == e.get("name"), cause)

    if not t["hypr"] and now - t["hypr_tried"] > 5: t["hypr"], t["hypr_tried"] = hypr_events(), now
    hypr, clip = t["hypr"], t["clip"]
    r, _, _ = select.select([x for x in (hypr, clip and clip.stdout) if x], [], [], 1.0)
    if hypr and hypr in r:
        try: d = hypr.recv(65536)
        except OSError: d = b""
        if not d: hypr.close(); t["hypr"] = None
        t["buf"] += d
        *lines, t["buf"] = t["buf"].split(b"\n")
        for l in lines:
            if not l.startswith(b"openwindow>>"): continue
            w = l.decode("utf-8", "replace")[12:].split(",", 3)
            if len(w) < 3: continue
            hit = [(name, what) for name, kind, what, _ in rules if kind == "app" and re.search(what, w[2], re.I)]
            for name, what in hit:
                if w[1] == "agent": journal(t, name, "skipped", "agent-desktop", "app " + w[2])
                else: fire(t, name, w[2], agent_recent(t, now), "app " + w[2])
            if w[1] != "agent": idle(t, "app", lambda what: bool(re.search(what, w[2], re.I)), "app " + w[2])
    if clip and clip.stdout in r:
        got = clip.stdout.read()
        if got == b"":                       # the watcher is gone (Wayland went away): again later, waiting longer each time
            try: clip.wait(timeout=1)
            except subprocess.TimeoutExpired: clip.kill()
            if time.time() - t["clip_since"] > 30: t["clip_wait"] = 1
            t["clip"], t["clip_next"], t["clip_wait"] = None, time.time() + t["clip_wait"], min(t["clip_wait"] * 2, 60)
            log("wl-paste --watch stopped")
            return write_status(t, now)
        if got is None or time.time() - t["clip_since"] < 1.5: return write_status(t, now)     # what was there at the start
        copiers = [name for name, kind, _, _ in rules if kind == "copy"]
        try:
            types = subprocess.run(["wl-paste", "-l"], capture_output=True, text=True, timeout=2).stdout
            # Neither is read: the journal says only that a copy was let go.
            why = "secret" if secret(types) else "private-front" if t["front_private"]() else None
            if why:
                for name in copiers: journal(t, name, "skipped", why, "copy")
                return write_status(t, now)
            if not re.search(r"^(text/plain|UTF8_STRING|STRING|TEXT)", types, re.M): return write_status(t, now)
            text = subprocess.run(["wl-paste", "-n", "-t", "text"], capture_output=True, text=True, timeout=2).stdout
        except (OSError, subprocess.SubprocessError): return write_status(t, now)
        if not text.strip() or text == t["clip_last"]: return write_status(t, now)
        t["clip_last"] = text
        if pipe.copied_by_bodge(text): return write_status(t, now)          # a bodge's own copy: no ping-pong between two
        agent, cause = agent_recent(t, now), cause_of("copy", None, text)
        for name in copiers:
            # Not what the bodge itself just copied.
            if time.time() - t["ended"].get(name, 0) > 1.5: fire(t, name, text, agent, cause)
        idle(t, "copy", lambda what: True, cause)
    write_status(t, now)
