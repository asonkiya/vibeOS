#!/usr/bin/env python3
"""Bodges without a desktop: graphs, named wires, `only`, `when`, what a recording becomes,
and what is refused. python3 plumb/test_pipe.py"""
import json, os, sys, tempfile, types
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ["XDG_CONFIG_HOME"], os.environ["XDG_RUNTIME_DIR"] = tempfile.mkdtemp(), tempfile.mkdtemp()
os.environ.pop("VIBEOS_AGENT", None)
import pipe, triggers

real_write_keys, real_press = pipe.write_keys, pipe.press
pipe.write_keys = lambda d: None            # no compositor here
pressed = []
pipe.press = lambda lines: pressed.append(lines)
front = {"kind": "video", "surface": "web:www.youtube.com", "app": "google-chrome"}
bus = types.SimpleNamespace(front=lambda: front, kind=lambda ref: "", under=lambda x, y: "chat" if x < 100 else "")
bad = 0
def ok(what, got, want=True):
    global bad
    if got != want: bad += 1
    print(("ok  " if got == want else "FAIL"), what, "" if got == want else f"-> {got!r}, wanted {want!r}")
def refused(what, fn):
    try: fn(); ok(what, "ran", "refused")
    except pipe.Stop: ok(what, True)

pipe.save("notes", {"title": "Notes", "when": "verb later", "nodes": {
    "a": {"stage": "text Canal locks", "x": 0, "y": 0}, "b": {"stage": "text one\\ntwo", "x": 0, "y": 90},
    "v": {"stage": "only on video", "x": 190, "y": 0}, "c": {"stage": "text ## {heading}\\n{input}", "x": 380, "y": 0},
    "n": {"stage": "only not on youtube.com", "x": 190, "y": 180}, "z": {"stage": "text never", "x": 380, "y": 180},
    "s": {"stage": 'sh: echo "$heading!"', "x": 380, "y": 90}},
    "wires": [["a", "v"], ["v", "c", "heading"], ["b", "c"], ["a", "n"], ["n", "z"], ["a", "s", "heading"]]})
ok("the owner's save is kept", pipe.is_kept("notes", pipe.saved()["notes"]))
ok("named wires have no one-line form", pipe.as_pipe(pipe.graph(pipe.saved()["notes"])), "")
ok("the last step's output", pipe.run("notes", "", bus), "Canal locks!\n")
states = {s["id"]: s for s in pipe.last_run("notes")["steps"]}
ok("a named input and the input", states["c"]["out"], "## Canal locks\none\ntwo")
ok("an only that didn't hold", (states["n"]["state"], states["z"]["state"]), ("unmet", "skipped"))
front["kind"] = "page"
ok("nothing past an only that didn't hold", pipe.run("text x | only on video | text y", "", bus), "")
ok("only matches", pipe.run("text https://a.b | only matches ^https | text yes", "", bus), "yes")
ok("a named input in a file's name stays in its folder", pipe.fill("~/n/{t}.md", "", {"t": "../../etc/passwd"}, True), "~/n/etc passwd.md")

for w, want in [("every 30m", ("every", 1800)), ("at 18.30 weekdays", ("at", (18, 30, [0, 1, 2, 3, 4]))), ("verb later", ("event", "verb:later")), ("copy", ("copy", None))]:
    ok("when: " + w, triggers.parse(w), want)
for w in ["every 5s", "at 25:00", "sometimes", "app ("]:
    refused("when: " + w, lambda: triggers.parse(w))
refused("a bodge with a bad when isn't saved", lambda: pipe.save("x", {"pipe": "text a", "when": "whenever"}))
for s in ["only maybe", "click 1", "drag 1 2 3", "click 1 2 sideways"]:
    refused("check: " + s, lambda: pipe.check(s))

ok("a recording as steps", pipe.from_recording("f\tfoot\nk\t-\t30\nc\t120 40\nc\t5 900 right screen\nd\t1 2 30 40\nk\tC\t31\n"),
   ["focus app:foot", "keys a", "click 120 40", "click 5 900 right screen", "drag 1 2 30 40", "keys ctrl+s"])
pipe.stage("click 1200 90 screen", "", bus)
ok("a click is pressed", pressed[-1], ["P 272 1200 90"])
refused("no click in a chat app", lambda: pipe.stage("click 50 90 screen", "", bus))
front["kind"] = "chat"
refused("no Return in a chat app", lambda: pipe.stage("keys Return", "", bus))

os.environ["VIBEOS_AGENT"] = "1"
for s in ["sh: true", "keys a", "click 1200 90 screen", "drag 1200 2 1300 4 screen"]:
    refused("the agent can't run: " + s, lambda: pipe.stage(s, "", bus))
refused("the agent can't keep", lambda: pipe.keep("notes"))
import subprocess
real_run = subprocess.run
subprocess.run = lambda *a, **k: types.SimpleNamespace(stdout="{}", returncode=0)      # its notification
b = dict(pipe.saved()["notes"], when="every 30m")
pipe.save("notes", b)
ok("what the agent changed is not kept", pipe.is_kept("notes", pipe.saved()["notes"]), False)
ok("and has no part among the live ones", "notes" in pipe.live(), False)
ok("it is in the HUD's feed", json.loads(open(os.path.join(os.environ["XDG_RUNTIME_DIR"], "vibeos", "agent.jsonl")).read().splitlines()[-1])["name"], "notes")
# --- the review's findings (pipeline/review.md) and the VM's (qa-vm.md) ---------------------
import threading, time
agent_env = lambda on: os.environ.__setitem__("VIBEOS_AGENT", "1") if on else os.environ.pop("VIBEOS_AGENT", None)
agent_env(False)
def as_agent(fn):
    agent_env(True)
    try: return fn()
    finally: agent_env(False)

ok("#1 KeePassXC's secret mark", triggers.secret("text/plain\nx-kde-passwordManagerHint\n"))
ok("#1 a plain copy", triggers.secret("text/plain\nUTF8_STRING\n"), False)

pipe.save("w1", {"pipe": "text one | text two", "key": "SUPER + F9", "when": "event w1"})
ok("#2 kept: runs by --kept", pipe.run("w1", "", bus, kept=True), "two")
as_agent(lambda: pipe.save("w1", {"pipe": "text one | text evil", "key": "SUPER + F9", "when": "event w1"}))
refused("#2 changed by the agent: --kept refuses", lambda: pipe.run("w1", "", bus, kept=True))
ok("#2 by hand it still runs", pipe.run("w1", "", bus), "evil")
refused("#2 --kept wants a saved name", lambda: pipe.run("text x", "", bus, kept=True))

ok("#10 the body before is kept", pipe.saved()["w1"]["previous"]["pipe"], "text one | text two")
as_agent(lambda: pipe.save("w1", {"pipe": "text one | text worse"}))
ok("#10 one level: still the owner's", pipe.saved()["w1"]["previous"]["pipe"], "text one | text two")
ok("#10 the listing says so", [b["previous"] for b in pipe.listing() if b["name"] == "w1"], [True])
pipe.revert("w1")
ok("#10 revert puts it back, kept again", (pipe.saved()["w1"]["pipe"], pipe.is_kept("w1", pipe.saved()["w1"]), "previous" in pipe.saved()["w1"]), ("text one | text two", True, False))
refused("#10 nothing to go back to", lambda: pipe.revert("w1"))

as_agent(lambda: pipe.save("w2", {"pipe": "text a", "when": "copy"}))
pipe.save("w2", {"pipe": "text a | text b", "when": "copy"})
ok("#8 the owner's edit of the agent's bodge leaves it unkept", pipe.is_kept("w2", pipe.saved()["w2"]), False)
as_agent(lambda: pipe.save("w1", {"pipe": "text one | text three"}))
pipe.save("w1", {"pipe": "text one | text four"})
ok("#8 ... and an edit keeps its way back", (pipe.is_kept("w1", pipe.saved()["w1"]), pipe.saved()["w1"]["previous"]["pipe"]), (False, "text one | text two"))
pipe.revert("w1")
pipe.save("w3", {"pipe": "text new"})
ok("#8 a new one of the owner's is kept", pipe.is_kept("w3", pipe.saved()["w3"]))

dg = [b["digest"] for b in pipe.listing() if b["name"] == "w2"][0]
as_agent(lambda: pipe.save("w2", {"pipe": "text a | text c", "when": "copy"}))
refused("#9 keep what was shown, not what is there now", lambda: pipe.keep("w2", dg))
pipe.keep("w2", [b["digest"] for b in pipe.listing() if b["name"] == "w2"][0])
ok("#9 keep with the digest shown", pipe.is_kept("w2", pipe.saved()["w2"]))

g1 = {"nodes": {"a": {"stage": "text x", "x": 0, "y": 0}, "b": {"stage": "text y", "x": 190, "y": 0}}, "wires": []}
g2 = {"nodes": {"a": {"stage": "text x", "x": 380, "y": 0}, "b": {"stage": "text y", "x": 190, "y": 0}}, "wires": []}
ok("#13 the order is part of what is kept", pipe.digest(g1) != pipe.digest(g2))
ok("#13 a move that keeps the order doesn't count", pipe.digest(g1) == pipe.digest(dict(g1, nodes=dict(g1["nodes"], a={"stage": "text x", "x": 0, "y": 40}))))
pipe.save("w4", g1); pipe.save("w4b", g1)
k = pipe.kept_list(); k["w4"] = pipe._digest(g1, 1); k["w4b"] = pipe._digest(g1, 1); pipe.write_kept(k)
ok("#13 an approval of the old kind is never taken at run time", pipe.is_kept("w4", pipe.saved()["w4"]), False)
as_agent(lambda: pipe.save("w4b", g2))                      # the agent swaps two steps before the owner's next go
ok("#13 reordered under an old approval: not live", "w4b" in pipe.live(), False)
as_agent(lambda: pipe.save("w4b", {"nodes": {"a": {"stage": "text z", "x": 0, "y": 0}, "b": {"stage": "text y", "x": 190, "y": 0}}, "wires": []}))
as_agent(lambda: pipe.tidy(pipe.read_saved()))
ok("#13 the agent doesn't move them over", pipe.kept_list()["w4"].startswith("2."), False)
pipe.tidy(pipe.read_saved(), prune=False)
ok("#13 the owner's first go moves over what still matches", pipe.kept_list()["w4"], pipe.digest(pipe.saved()["w4"]))
ok("#13 and drops what doesn't", ("w4b" in pipe.kept_list(), "w4b" in pipe.live()), (False, False))
as_agent(lambda: pipe.save("w4c", {"pipe": "text v1"})); as_agent(lambda: pipe.save("w4c", {"pipe": "text v2"}))
ok("#10 the agent's own draft saved twice has nothing to go back to", [b["previous"] for b in pipe.listing() if b["name"] == "w4c"], [False])
pipe.remove("w4c")

# #4 and (b): what is in the file can be anything.
good = json.load(open(pipe.own_path()))
json.dump(dict(good, bad1={"pipe": "text a | "}, bad2={"pipe": "text a", "when": 5}, bad3={"nodes": {"a": {"stage": "sh: x"}}, "wires": [["a", "a"]]}), open(pipe.own_path(), "w"))
k = pipe.kept_list(); k.update(bad1="x", bad2=pipe.digest({"pipe": "text a", "when": "5"})); pipe.write_kept(k)
ok("#4 live() with broken ones", sorted(n for n in pipe.live() if n.startswith("bad")), ["bad2"])
pipe.save("w5", {"pipe": "text ok"})
ok("#4 save beside broken ones", pipe.is_kept("w5", pipe.saved()["w5"]))
refused("#4 a broken one can't be kept", lambda: pipe.keep("bad1"))
refused("(b) nor one whose when isn't words", lambda: pipe.keep("bad2"))
ok("#4 remove beside broken ones", pipe.remove("w5"))
ok("#4 the listing marks them", sorted(b["name"] for b in pipe.listing() if b.get("broken")), ["bad1", "bad3"])
refused("(b) a when that isn't words", lambda: triggers.parse(5))
json.dump(dict(good, t5={"pipe": "text a", "title": 5, "key": ["x"]}, bp={"pipe": "text a | "}, bx={"nodes": {"a": {"stage": "text a", "x": "left"}}}), open(pipe.own_path(), "w"))
ok("#4 a title of 5 and a broken pipe: the listing still comes", sorted(b["name"] for b in pipe.listing() if b["name"] in ("t5", "bp", "bx")), ["bp", "bx", "t5"])
vibe_bin = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "bin", "vibe")
r = subprocess.Popen([sys.executable, vibe_bin, "bodge"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env={k: v for k, v in os.environ.items() if k != "VIBEOS_AGENT"})
o, e = r.communicate()
ok("#4 ... and so does `vibe bodge`", (r.returncode, "Traceback" in e, "(broken:" in o), (0, False, True))
ok("#4 an x of \"left\" runs", pipe.run("bx", "", bus), "a")
json.dump(good, open(pipe.own_path(), "w"))

# r3#2: what this code doesn't understand in the file is the owner's: a save keeps it.
hand = dict(json.load(open(pipe.own_path())), odd1={"pipe": 7, "when": 123}, odd2=5, odd3={"nodes": "oops"},
            odd4={"pipe": "text a", "title": 5, "note": "mine", "nodes": {"a": {"stage": "text a", "x": "left"}}})
json.dump(hand, open(pipe.own_path(), "w"))
pipe.save("w10", {"pipe": "text n"})
after = json.load(open(pipe.own_path()))
ok("r3#2 an owner's save keeps what isn't a bodge", [after.get(k) for k in ("odd1", "odd2", "odd3")], [hand["odd1"], 5, hand["odd3"]])
ok("r3#2 ... and a hand-written entry it didn't change, as written", after["odd4"], hand["odd4"])
pipe.save("odd4", {"pipe": "text b"})
ok("r3#2 a change keeps the keys it doesn't know", json.load(open(pipe.own_path()))["odd4"].get("note"), "mine")
pipe.save("odd2", {"pipe": "text c"})
ok("r3#2 a save over a name that held no bodge", json.load(open(pipe.own_path()))["odd2"], {"pipe": "text c"})
pipe.remove("w10"); pipe.remove("odd4")
ok("r3#2 a remove still removes", "w10" in json.load(open(pipe.own_path())), False)
hand = json.load(open(pipe.own_path())); [hand.pop(k) for k in ("odd1", "odd2", "odd3")]; json.dump(hand, open(pipe.own_path(), "w"))

# r3#3: the Bodges window's list with the bus down (no socket here).
r = subprocess.Popen([sys.executable, vibe_bin, "bodge", "--json"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env={k: v for k, v in os.environ.items() if k != "VIBEOS_AGENT"})
o, e = r.communicate()
try: j = json.loads(o)
except ValueError: j = {}
ok("r3#3 `vibe bodge --json` with the bus down", (r.returncode, "Traceback" in e, bool(j.get("bodges")), j.get("actions")), (0, False, True, []))

# (c): removing takes the approval away; the owner's next go prunes names that are gone.
pipe.save("w6", {"pipe": "text gone"}); pipe.remove("w6")
as_agent(lambda: pipe.save("w6", {"pipe": "text gone"}))
ok("(c) saved again under that name: not kept", pipe.is_kept("w6", pipe.saved()["w6"]), False)
k = pipe.kept_list(); k["ghost"] = "2.abc"; pipe.write_kept(k)
pipe.save("w3", {"pipe": "text new"})
ok("(c) the owner's save prunes what is gone", "ghost" in pipe.kept_list(), False)
ok("(d) kept written whole", os.path.exists(pipe.kept_path() + ".tmp"), False)

# #11: an error from text a chat app gave says nothing of it.
chatbus = types.SimpleNamespace(front=lambda: front, kind=lambda ref: "chat" if ref == "chatapp" else "", under=bus.under,
                                resolve=lambda r: r, request=lambda m, r: {"ok": True, "value": "SECRET LINE"})
try: pipe.run("do chatapp read | read ~/nowhere/{input}", "", chatbus); ok("#11 it fails", "ran", "failed")
except pipe.Stop as e: ok("#11 the error has no chat text", "SECRET" in str(e), False)
pipe.save("w7", {"pipe": "do web.whatsapp.com read | read ~/nowhere/{input}"})
try: pipe.run("w7", "", chatbus)
except pipe.Stop: pass
ok("#11 nor the run's record", "SECRET" in json.dumps(pipe.last_run("w7")), False)

# #15: chat apps by their window, whatever the bus says.
for f, want in [({"kind": "page", "app": "chrome-discord.com__-Default"}, True), ({"app": "google-chrome", "title": "Slack | general - Google Chrome"}, True),
                ({"surface": "web:app.slack.com"}, True), ({"app": "foot", "title": "vim discord.md"}, False), ({"app": "google-chrome", "title": "YouTube"}, False)]:
    ok(f"#15 chat app: {f}", pipe.chatty(f), want)
front.update(kind="page", app="Slack")
refused("#15 no Return in Slack when the bus says page", lambda: pipe.stage("keys Return", "", bus))
os.environ["VIBEOS_TRIGGERED"] = "1"; pipe.mark_copy("ping\n"); del os.environ["VIBEOS_TRIGGERED"]
pipe.mark_copy("pong")
ok("#15 what a triggered bodge copied is marked", (pipe.copied_by_bodge("ping"), pipe.copied_by_bodge("pong")), (True, False))
mk = os.path.join(pipe.run_dir(), "bodge-copies"); mt = open(mk).read(); open(mk, "w").write(mt.replace(mt.split()[0], str(time.time() - 20), 1))
ok("r2#7 ... for a few seconds only", pipe.copied_by_bodge("ping"), False)

# r2 #1: a bodge the agent runs can't write (or read) what the kept checks rest on.
agent_env(True)
link = os.path.join(tempfile.mkdtemp(), "l"); os.symlink(os.path.dirname(pipe.kept_path()), link)
for t in [pipe.kept_path(), os.path.join(link, "bodge-keys.lua"), os.path.join(pipe.run_dir(), "x", "..", "agent.pid"), os.path.join(pipe.run_dir(), "events")]:
    refused("r2#1 the agent can't save to " + t, lambda: pipe.stage("save " + t, "{}", bus))
    refused("r2#1 ... nor append to it", lambda: pipe.stage("append " + t, "{}", bus))
refused("r2#1 nor read it", lambda: pipe.stage("read " + pipe.kept_path(), "", bus))
ok("r2#1 elsewhere is fine", pipe.stage("save " + os.path.join(tempfile.mkdtemp(), "n.txt"), "x", bus), "x")
agent_env(False)
ok("r2#1 the owner's bodge may", pipe.stage("save " + os.path.join(pipe.run_dir(), "owner.txt"), "x", bus), "x")

# r2 #6: agent.pid is believed only for a live process that is the agent.
ap = os.path.join(pipe.run_dir(), "agent.pid")
live_agent = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)", "vibe-agent"])
other = subprocess.Popen(["sleep", "30"])
dead = subprocess.Popen(["true"]); dead.wait(); time.sleep(0.3)      # exec done: ps shows the new command line
stub, subprocess.run = subprocess.run, real_run          # ps, on the Mac
for pid, want, what in [(live_agent.pid, True, "the agent"), (other.pid, False, "a reused pid"), (dead.pid, False, "a dead pid")]:
    open(ap, "w").write(str(pid)); ok("r2#6 agent_running: " + what, pipe.agent_running(), want)
live_agent.kill(); other.kill(); os.remove(ap); subprocess.run = stub
ok("r2#6 no pid file", pipe.agent_running(), False)
seen = [True]
TA = {"agent": lambda: seen[0]}
ok("r2#6 the agent's while it runs", triggers.agent_recent(TA, 1000.0), True)
seen[0] = False
ok("r2#6 ... and for 5 s after", (triggers.agent_recent(TA, 1004.0), triggers.agent_recent(TA, 1006.0)), (True, False))

# #12: the keys file, where the agent can't write, running --kept.
pipe.save("w8", {"pipe": "text k", "key": "SUPER + F8"})
oldf = os.path.join(os.path.dirname(pipe.own_path()), "bodge-keys.lua"); open(oldf, "w").write("os.execute('x')")
real_write_keys(pipe.saved())
lua = open(os.path.join(os.path.dirname(pipe.kept_path()), "bodge-keys.lua")).read()
ok("#12 keys file in vibeos-private, runs --kept", 'run --kept w8")' in lua and "SUPER + F8" in lua)
ok("#12 the old one is gone", os.path.exists(oldf), False)

# #7: press returns once vibeos-keys has said the keys are out.
rd = pipe.run_dir(); os.makedirs(rd, exist_ok=True)
refused("#7 no keyboard running: refused", lambda: (os.path.exists(os.path.join(rd, "keys.pid")) and os.remove(os.path.join(rd, "keys.pid")), real_press(["- #30"])))
kd = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)", "vibeos-keys"])
open(os.path.join(rd, "keys.pid"), "w").write(str(kd.pid)); time.sleep(0.3)
stub, subprocess.run = subprocess.run, real_run
t0 = time.time()
refused("r2#5 an older vibeos-keys (no keys.caps): refused at once", lambda: real_press(["- #30"]))
ok("r2#5 ... at once", time.time() - t0 < 3, True)
open(os.path.join(rd, "keys.caps"), "w").write(f"{kd.pid} done\n")
said = {}
def fake_run(cmd, **k):
    if "VibeMacro.play" in " ".join(cmd):
        tok = cmd[-1].split("N ")[1].split('"')[0]
        def later(): time.sleep(0.3); open(os.path.join(rd, "keys.done"), "a").write(tok + "\n")
        threading.Thread(target=later).start()
    if cmd[0] == "ps": return real_run(cmd, **k)
    return types.SimpleNamespace(stdout="ok", returncode=0)
was_run = pipe.subprocess.run; pipe.subprocess.run = fake_run
t0 = time.time(); real_press(["C #46"]); took = time.time() - t0
pipe.subprocess.run = was_run
ok("#7 press waits until they are out", 0.28 < took < 2, True)
kd.kill(); subprocess.run = stub

# #6: files that come together are all offered, each once its size held for a second.
st, fired = {"seen": set(), "new": {}}, []
d6 = tempfile.mkdtemp(); paths = {os.path.join(d6, n) for n in "abc"}
for p in paths: open(p, "w").write("x")
busy = [True]
fire6 = lambda p: (not busy[0]) and (fired.append(p) or True)
triggers.file_step(st, paths, 100.0, fire6); triggers.file_step(st, paths, 100.5, fire6)
ok("#6 not before a second has passed", fired, [])
triggers.file_step(st, paths, 101.2, fire6)
ok("#6 busy: nothing lost", (fired, len(st["new"])), ([], 3))
busy[0] = False
for n in range(3): triggers.file_step(st, paths, 102.0 + n, lambda p: (fired.append(p) or True) if len(fired) <= n else False)
ok("#6 all three, one by one", sorted(fired), sorted(paths))

# (a): the daemon keeps a bodge's state over a moment when bodges.json can't be read.
fires = []
triggers.fire = lambda t, name, text="", agent=False, key=None: fires.append((name, text, agent)) or True
triggers.select = types.SimpleNamespace(select=lambda *a: ([], [], []))
clock = [time.mktime((2026, 12, 26, 9, 0, 5, 0, 0, -1))]
pipe.save("w9", {"pipe": "text at", "when": "at 9:00"})
evf = os.path.join(rd, "events-test"); open(evf, "w").close()
T = {"vibe": "", "ev": open(evf), "front_private": lambda: False, "agent": lambda: False, "stamp": None, "rules": [], "memory": {}, "running": {}, "fired": {}, "ended": {},
     "hypr": None, "buf": b"", "hypr_tried": time.time() + 1e9, "clip": None, "clip_since": 0, "clip_last": None, "clip_next": 0, "clip_wait": 1, "clock": lambda: clock[0]}
triggers.tick(T)
keep_text = open(pipe.own_path()).read()
clock[0] += 3; open(pipe.own_path(), "w").close(); os.utime(pipe.own_path(), ns=(1, 1)); triggers.tick(T)
ok("(a) an emptied file: the rules stay", [r[0] for r in T["rules"]].count("w9"), 1)
clock[0] += 3; json.dump({}, open(pipe.own_path(), "w")); triggers.tick(T)
clock[0] += 3; open(pipe.own_path(), "w").write(keep_text); os.utime(pipe.own_path(), ns=(2, 2)); triggers.tick(T)
ok("(a) `at` fired once, through an empty file and a really empty one", [f for f in fires if f[0] == "w9"], [("w9", "", False)])
clock[0] += 86400; triggers.tick(T)
ok("(a) and again the next day", [f[0] for f in fires].count("w9"), 2)
clock[0] += 86400 - 30; triggers.tick(T)                                          # 8:59:35 the day after
keep_text = open(pipe.own_path()).read(); open(pipe.own_path(), "w").close(); os.utime(pipe.own_path(), ns=(3, 3))
clock[0] += 30; triggers.tick(T)
ok("r3#1 its minute starts while the file is empty: no run yet", [f[0] for f in fires].count("w9"), 2)
open(pipe.own_path(), "w").write(keep_text); os.utime(pipe.own_path(), ns=(4, 4))
clock[0] += 3; triggers.tick(T)
ok("r3#1 ... it runs once the file is back, in the same minute", [f[0] for f in fires].count("w9"), 3)
gone = subprocess.Popen([sys.executable, "-c", "import sys; sys.exit(3)"]); gone.wait()
T["running"]["w9"], T.setdefault("why", {})["w9"] = gone, ("w9", "at 9:00")
clock[0] += 3; triggers.tick(T)
ok("r3#1 a run that found no bodge is tried again", [f[0] for f in fires].count("w9"), 4)
ok("r3#1 ... and logged", "w9: not run: no bodge" in open(os.path.join(pipe.run_dir(), "triggers.log")).read())
open(evf, "a").write(json.dumps({"name": "w1", "text": "hi", "agent": True}) + "\n" + "[1]\n")
triggers.tick(T)
ok("#3 an event the agent raised runs as the agent's", ("w1", "hi", True) in fires)
pipe.remove("w9")

# #3, #4, #5, (b) for real: the daemon in its own process, with a fake `vibe` and `wl-paste`.
D = tempfile.mkdtemp(); fb = os.path.join(D, "bin"); os.makedirs(fb); os.makedirs(os.path.join(D, "vibeos")); os.makedirs(os.path.join(D, "vibeos-private"))
open(os.path.join(fb, "wl-paste"), "w").write('#!/bin/sh\necho "$@" >> "$LOG"\ncase "$1" in --watch) exit 0;; -l) echo text/plain;; *) echo hello;; esac\n')
open(os.path.join(fb, "vibe"), "w").write('#!/bin/sh\necho "$VIBEOS_AGENT|$VIBEOS_TRIGGERED|$*" >> "$RUNS"\n')
for f in ("wl-paste", "vibe"): os.chmod(os.path.join(fb, f), 0o755)
env = dict(os.environ, XDG_CONFIG_HOME=D, XDG_RUNTIME_DIR=D, PATH=fb + ":" + os.environ["PATH"], LOG=D + "/log", RUNS=D + "/runs")
env.pop("VIBEOS_AGENT", None); env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
bc = {"c": {"pipe": "text c", "when": "copy"}, "e": {"pipe": "text e", "when": "event go"}, "n": {"pipe": "text n", "when": 123}}
json.dump(bc, open(os.path.join(D, "vibeos", "bodges.json"), "w"))
json.dump({n: pipe.digest(b) for n, b in bc.items()}, open(os.path.join(D, "vibeos-private", "kept-bodges.json"), "w"))
here = os.path.dirname(os.path.abspath(__file__))
dm = subprocess.Popen([sys.executable, "-c", f"import sys; sys.path.insert(0, {here!r}); import triggers; triggers.serve({fb + '/vibe'!r}, {D + '/events'!r}, lambda: False, lambda: False)"], env=env)
time.sleep(1.5)
open(D + "/events", "a").write('{"name": "go", "text": "x", "agent": true}\n')
time.sleep(1.5)
json.dump([1, 2], open(os.path.join(D, "vibeos", "bodges.json"), "w")); time.sleep(1.2)
json.dump({"e": {"pipe": "text e", "when": "event go"}, "z": "zz"}, open(os.path.join(D, "vibeos", "bodges.json"), "w")); time.sleep(1.2)
open(D + "/events", "a").write('{"name": "go", "text": "y"}\n'); time.sleep(3)
alive = dm.poll() is None; dm.kill()
calls = open(D + "/log").read().splitlines() if os.path.exists(D + "/log") else []
runs = open(D + "/runs").read().splitlines() if os.path.exists(D + "/runs") else []
ok("(b) the daemon lives through a `when` of 123 and a bodges.json that is a list", alive)
tl = open(D + "/vibeos/triggers.log").read() if os.path.exists(D + "/vibeos/triggers.log") else ""
ok("#4 it logs to triggers.log, and nothing went wrong", ("started" in tl, "Traceback" in tl), (True, False))
ok("#5 a watcher that exits isn't restarted in a spin", 1 <= sum(c.startswith("--watch") for c in calls) <= 4, True)
ok("#3 the agent's event runs as the agent's, by --kept", "1|1|run --kept e x" in runs, True)
ok("#3 the owner's as the owner's", "|1|run --kept e y" in runs, True)

agent_env(True)
print("all passed" if not bad else f"{bad} failed")
sys.exit(1 if bad else 0)
