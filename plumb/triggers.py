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
never twice within two seconds. A run is `vibe run NAME INPUT`, so it leaves the
same record of its steps and a notification when it stops on an error; an `only`
step is how one is made to apply to some things and not others.
"""
import glob, json, os, re, select, socket, subprocess, time
import pipe

DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
HELP = "when: every 30m, at 9:00 [weekdays], file GLOB, app CLASS, copy, verb NAME or event NAME"

def parse(when):
    """A `when` as (kind, what); pipe.Stop if it isn't one."""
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

def hypr_events():
    """Hyprland's event socket, or None."""
    try:
        s = socket.socket(socket.AF_UNIX)
        s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], "hypr", os.environ["HYPRLAND_INSTANCE_SIGNATURE"], ".socket2.sock"))
        s.setblocking(False)
        return s
    except (OSError, KeyError): return None

def serve(vibe, events, front_private):
    stamp, rules, state = None, [], {}
    running, fired, ended = {}, {}, {}
    open(events, "w").close()
    os.chmod(events, 0o600)
    ev = open(events)
    hypr, hypr_buf, hypr_tried = hypr_events(), b"", time.time()
    clip, clip_since, clip_last = None, 0, None

    def fire(name, text=""):
        now = time.time()
        if name in running or now - fired.get(name, 0) < 2: return
        fired[name] = now
        text = (text or "").encode()[:100000].decode("utf-8", "ignore")
        running[name] = subprocess.Popen([vibe, "run", name, text], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    while True:
        now = time.time()
        for n in [n for n, p in running.items() if p.poll() is not None]: del running[n]; ended[n] = now
        st = (mtime(pipe.own_path()), mtime(pipe.kept_path()))
        if st != stamp:
            stamp, rules, old = st, [], state
            state = {}
            for name, b in pipe.live().items():
                if not b.get("when"): continue
                try: kind, what = parse(b["when"])
                except pipe.Stop: continue
                key = (name, b["when"])
                rules.append((name, kind, what, key))
                state[key] = old.get(key) or ({"next": now + what} if kind == "every" else {"day": ""} if kind == "at"
                                              else {"seen": set(glob.glob(what)), "new": {}} if kind == "file" else {})
            want = any(k == "copy" for _, k, _, _ in rules)
            if want and not clip:
                clip = subprocess.Popen(["wl-paste", "--watch", "echo"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
                os.set_blocking(clip.stdout.fileno(), False)
                clip_since = now
            elif clip and not want: clip.kill(); clip = None

        lt = time.localtime(now)
        for name, kind, what, key in rules:
            s = state[key]
            if kind == "every" and now >= s["next"]:
                s["next"] = now + what; fire(name)
            elif kind == "at" and (lt.tm_hour, lt.tm_min) == what[:2] and lt.tm_wday in what[2] and s["day"] != time.strftime("%F", lt):
                s["day"] = time.strftime("%F", lt); fire(name)
            elif kind == "file":
                there = {p for p in glob.glob(what) if not re.search(r"\.(part|crdownload|tmp)$", p) and not os.path.basename(p).startswith(".")}
                s["seen"] &= there
                for p in there - s["seen"]:
                    size = os.path.getsize(p) if os.path.exists(p) else -1
                    if s["new"].get(p) == size: s["seen"].add(p); s["new"].pop(p); fire(name, p)   # the same size twice: it is all there
                    else: s["new"][p] = size
                for p in [p for p in s["new"] if p not in there]: s["new"].pop(p)

        for line in ev.read().splitlines():
            try: e = json.loads(line)
            except ValueError: continue
            for name, kind, what, _ in rules:
                if kind == "event" and what == e.get("name"): fire(name, str(e.get("text") or ""))

        if not hypr and now - hypr_tried > 5: hypr, hypr_tried = hypr_events(), now
        r, _, _ = select.select([x for x in (hypr, clip and clip.stdout) if x], [], [], 1.0)
        if hypr in r:
            try: d = hypr.recv(65536)
            except OSError: d = b""
            if not d: hypr.close(); hypr = None
            hypr_buf += d
            *lines, hypr_buf = hypr_buf.split(b"\n")
            for l in lines:
                if not l.startswith(b"openwindow>>"): continue
                w = l.decode("utf-8", "replace")[12:].split(",", 3)
                if len(w) < 3 or w[1] == "agent": continue
                for name, kind, what, _ in rules:
                    if kind == "app" and re.search(what, w[2], re.I): fire(name, w[2])
        if clip and clip.stdout in r:
            if clip.stdout.read() is None or time.time() - clip_since < 1.5: continue     # what was there at the start
            try:
                types = subprocess.run(["wl-paste", "-l"], capture_output=True, text=True, timeout=2).stdout
                if "PasswordManagerHint" in types or not re.search(r"^(text/plain|UTF8_STRING|STRING|TEXT)", types, re.M) or front_private(): continue
                text = subprocess.run(["wl-paste", "-n", "-t", "text"], capture_output=True, text=True, timeout=2).stdout
            except (OSError, subprocess.SubprocessError): continue
            if not text.strip() or text == clip_last: continue
            clip_last = text
            for name, kind, _, _ in rules:
                # Not what the bodge itself just copied.
                if kind == "copy" and name not in running and time.time() - ended.get(name, 0) > 1.5: fire(name, text)
