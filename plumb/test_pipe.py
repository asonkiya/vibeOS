#!/usr/bin/env python3
"""Bodges without a desktop: graphs, named wires, `only`, `when`, what a recording becomes,
and what is refused. python3 plumb/test_pipe.py"""
import json, os, sys, tempfile, types
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ["XDG_CONFIG_HOME"], os.environ["XDG_RUNTIME_DIR"], os.environ["HOME"] = tempfile.mkdtemp(), tempfile.mkdtemp(), tempfile.mkdtemp()      # never the real ones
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
import subprocess as _sp
_real_run, _calls = _sp.run, []
def _fake_run(ws):
    def run(cmd, **k):
        _calls.append(cmd)
        if cmd[:3] == ["hyprctl", "-j", "activewindow"]:
            if ws is None: raise OSError("no hyprctl")
            return types.SimpleNamespace(stdout=json.dumps({"class": "foot", "workspace": {"id": -98, "name": ws}}), returncode=0)
        return types.SimpleNamespace(stdout="", returncode=0)
    return run
for ws, want in ((None, "refused"), ("1", "refused"), ("agent", "pasted")):
    _calls.clear(); pipe.subprocess.run = _fake_run(ws)
    try: pipe.stage("paste", "hi", bus); got = "pasted"
    except pipe.Stop: got = "refused"
    pipe.subprocess.run = _real_run
    ok(f"the agent's paste with the front window on {ws or 'nothing known'}: {want}", (got, any(c[0] == "wl-copy" for c in _calls)), (want, want == "pasted"))
refused("... and in a bodge it runs", lambda: pipe.run("text hi | paste", "", bus))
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
ok("#15 what our code copied is marked, triggered or not", (pipe.copied_by_bodge("ping"), pipe.copied_by_bodge("pong"), pipe.copied_by_bodge("pang")), (True, True, False))
mk = os.path.join(pipe.run_dir(), "bodge-copies"); open(mk, "w").write("".join(f"{time.time() - 20:.1f} {l.split()[1]}\n" for l in open(mk).read().splitlines()))     # every mark 20 s old
ok("r2#7 ... for a few seconds only", pipe.copied_by_bodge("ping"), False)

# `vibe copied` (the clipboard history's re-copy) marks stdin the same way.
r = _real_run([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bin", "vibe"), "copied"], input="old clip\n", text=True, capture_output=True, env=dict(os.environ, XDG_RUNTIME_DIR=os.environ.get("XDG_RUNTIME_DIR", "")))
ok("vibe copied marks what the clipboard history re-copies", (r.returncode, pipe.copied_by_bodge("old clip")), (0, True))
# ... and plumb/mark-copy.sh, its Python-free twin, writes what copied_by_bodge reads: same mark,
# trailing newlines aside, other marks kept, stale ones (and a bad line) dropped.
mk = os.path.join(pipe.run_dir(), "bodge-copies"); open(mk, "a").write(f"{time.time() - 20:.1f} stale\nbad line\n")
sh = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mark-copy.sh")
r = _real_run(["sh", sh, "café\n  two lines\n\n"], capture_output=True, text=True)
ok("mark-copy.sh marks like mark_copy", (r.returncode, r.stderr, pipe.copied_by_bodge("café\n  two lines"), pipe.copied_by_bodge("café\n  two lines\n"), pipe.copied_by_bodge("old clip"), pipe.copied_by_bodge("café")),
   (0, "", True, True, True, False))
ok("... and drops what is 10 s old", [l.split()[1] for l in open(mk).read().splitlines()], [pipe.copy_mark("old clip"), pipe.copy_mark("café\n  two lines")])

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
ok("#12 keys file in vibeos-private, runs --kept, from a key", 'run --kept --from key w8")' in lua and "SUPER + F8" in lua)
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
real_fire = triggers.fire
triggers.fire = lambda t, name, text="", agent=False, cause="", key=None: fires.append((name, text, agent)) or True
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
open(os.path.join(fb, "vibe"), "w").write('#!/bin/sh\necho "$VIBEOS_AGENT|$VIBEOS_TRIGGERED|$*|$(cat)" >> "$RUNS"\n')
for f in ("wl-paste", "vibe"): os.chmod(os.path.join(fb, f), 0o755)
env = dict(os.environ, XDG_CONFIG_HOME=D, XDG_RUNTIME_DIR=D, PATH=fb + ":" + os.environ["PATH"], LOG=D + "/log", RUNS=D + "/runs")
env.pop("VIBEOS_AGENT", None); env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
bc = {"c": {"pipe": "text c", "when": "copy"}, "e": {"pipe": "text e", "when": "event go"}, "n": {"pipe": "text n", "when": 123}}
json.dump(bc, open(os.path.join(D, "vibeos", "bodges.json"), "w"))
json.dump({n: pipe.digest(b) for n, b in bc.items()}, open(os.path.join(D, "vibeos-private", "kept-bodges.json"), "w"))
here = os.path.dirname(os.path.abspath(__file__))
dm = subprocess.Popen([sys.executable, "-c", f"import sys; sys.path.insert(0, {here!r}); import triggers; triggers.serve({fb + '/vibe'!r}, {D + '/events'!r}, lambda: False, lambda: False)"], env=env)
time.sleep(1.5)
st0 = json.load(open(D + "/vibeos/triggers.json")) if os.path.exists(D + "/vibeos/triggers.json") else {}
open(D + "/events", "a").write('{"name": "go", "text": "zz-marker-1", "agent": true}\n')
time.sleep(1.5)
json.dump([1, 2], open(os.path.join(D, "vibeos", "bodges.json"), "w")); time.sleep(1.2)
json.dump({"e": {"pipe": "text e", "when": "event go"}, "z": "zz"}, open(os.path.join(D, "vibeos", "bodges.json"), "w")); time.sleep(1.2)
open(D + "/events", "a").write('{"name": "go", "text": "zz-marker-2"}\n'); time.sleep(3)
alive = dm.poll() is None; dm.kill()
calls = open(D + "/log").read().splitlines() if os.path.exists(D + "/log") else []
runs = open(D + "/runs").read().splitlines() if os.path.exists(D + "/runs") else []
ok("(b) the daemon lives through a `when` of 123 and a bodges.json that is a list", alive)
tl = open(D + "/vibeos/triggers.log").read() if os.path.exists(D + "/vibeos/triggers.log") else ""
ok("#4 it logs to triggers.log, and nothing went wrong", ("started" in tl, "Traceback" in tl), (True, False))
ok("#5 a watcher that exits isn't restarted in a spin", 1 <= sum(c.startswith("--watch") for c in calls) <= 4, True)
ag = [l for l in runs if l.startswith("1|1|") and l.endswith("--kept --stdin e|zz-marker-1")]
ok("#3 the agent's event runs as the agent's, by --kept, the input on stdin", len(ag), 1)
ok("#3 the owner's as the owner's", any(l.startswith("|1|") and l.endswith("--kept --stdin e|zz-marker-2") for l in runs), True)
ok("h16 the run says where it came from", "--from trigger --cause event go, 11 characters --run-id " in (ag or [""])[0])
ok("h16 the status, at the start", (bool(st0.get("pid")), bool(st0.get("beat")), st0.get("bodges", {}).get("e", {}).get("state"), st0.get("bodges", {}).get("n", {}).get("state") != "listening"), (True, True, "listening", True))
jl = open(D + "/vibeos/triggers.jsonl").read() if os.path.exists(D + "/vibeos/triggers.jsonl") else ""
ok("h16 the journal: started, fired twice, no event text", ('"daemon"' in jl and '"started"' in jl, jl.count('"fired"'), "zz-marker" in jl + open(D + "/vibeos/triggers.json").read()), (True, 2, False))

# --- why did or didn't it run? (pipeline/plan-history.md) -------------------------------
triggers.fire = real_fire
front.clear(); front.update(kind="page", surface="", app="foot", title="")
rdir = pipe.runs_dir()
whole = lambda n: open(os.path.join(rdir, n + ".json")).read()
pipe.save("h1", {"pipe": "text a"})
for _ in range(25): pipe.run("h1", "", bus)
r1 = pipe.read_runs("h1")
ids = [int(r["id"]) for r in r1["runs"]]
ok("h1 25 runs: 20 kept, newest first", (r1["v"], len(ids), ids == sorted(ids, reverse=True), len(set(ids))), (2, 20, True, 20))
ok("h1 written whole, only ours", ([f for f in os.listdir(rdir) if f.endswith(".tmp")], oct(os.stat(os.path.join(rdir, "h1.json")).st_mode & 0o777)), ([], "0o600"))
ok("h4 done", r1["runs"][0]["outcome"], "done")

pipe.save("h2", {"pipe": "text b"})
json.dump({"at": 1766750000, "ms": 3, "ok": True, "error": None, "steps": [{"id": "n0", "state": "ok", "size": "1 word", "out": "b"}]}, open(os.path.join(rdir, "h2.json"), "w"))
ok("h2 a file of the first kind is one run", [(r["from"], r["id"], r["outcome"]) for r in pipe.read_runs("h2")["runs"]], [("unknown", "1766750000000", "done")])
pipe.run("h2", "", bus)
ok("h2 ... and moved over on the next write", (json.loads(whole("h2"))["v"], len(json.loads(whole("h2"))["runs"])), (2, 2))

D3 = tempfile.mkdtemp(); open(os.path.join(D3, "there"), "w").write("yes")
pipe.save("h3", {"pipe": f"read {D3}/{{input}}", "title": "Reader"})
pipe.run("h3", "there", bus)
for _ in range(25):
    try: pipe.run("h3", "gone", bus)
    except pipe.Stop: pass
r3 = pipe.read_runs("h3")["runs"]
ok("h3 the last one that worked is pinned", (len(r3), r3[-1]["outcome"]), (21, "done"))
ok("h4 failed: where, and each step's title", (r3[0]["outcome"], r3[0]["failed_at"], r3[0]["failed_title"], r3[0]["steps"][0]["title"], r3[0]["ok"]), ("failed", "n0", "Read file", "Read file", False))
pipe.run("notes", "", bus)
ok("h4 partly", pipe.last_run("notes")["outcome"], "partly")
pipe.save("h4u", {"pipe": "only on video | text x"})
pipe.run("h4u", "", bus)
ok("h4 unmet", pipe.last_run("h4u")["outcome"], "unmet")
pipe.save("h5", {"pipe": "text mine"}); as_agent(lambda: pipe.save("h5", {"pipe": "text theirs"}))
try: pipe.run("h5", "", bus, kept=True, how={"from": "key"}); ok("h4 refused", "ran", "refused")
except pipe.Stop as e: ok("h4 refused, recorded, told", (pipe.last_run("h5")["outcome"], pipe.last_run("h5")["steps"], e.code, e.tell), ("refused", [], 4, False))
try: pipe.run("h5", "", bus, kept=True, how={"from": "key", "tells": True})
except pipe.Stop as e: ok("h4 ... a key's is told every time", e.tell, True)

for _ in range(3):
    try: pipe.run("w7", "", chatbus)
    except pipe.Stop: pass
ok("h5 nothing a chat app said in the whole record", ("SECRET" in whole("w7"), len(pipe.read_runs("w7")["runs"])), (False, 4))

privbus = types.SimpleNamespace(front=lambda: front, kind=lambda ref: "", under=bus.under, private_front=lambda: True)
real_sel, pipe.plumb.selection = pipe.plumb.selection, lambda: "PRIVATE-X"
pipe.save("h6", {"pipe": "selection | text got {input}"})
ok("h6 a private window in front: the run goes on", pipe.run("h6", "", privbus), "got PRIVATE-X")
ok("h6 ... and the record has sizes only", ("PRIVATE-X" in whole("h6"), pipe.last_run("h6")["steps"][0].get("size"), "out" in pipe.last_run("h6")["steps"][1]), (False, "1 word", False))
pipe.plumb.selection = real_sel

def clip_run(cmd, **k):
    if cmd[:2] == ["wl-paste", "-l"]: return types.SimpleNamespace(stdout="text/plain\nx-kde-passwordManagerHint\n", returncode=0)
    if cmd[0] == "wl-paste": return types.SimpleNamespace(stdout="hunter2", returncode=0)
    return stub(cmd, **k)
subprocess.run = clip_run
pipe.save("h7", {"pipe": "clipboard | text {input}!"})
ok("h7 a secret on the clipboard", pipe.run("h7", "", bus), "hunter2!")
ok("h7 ... is not written down", ("hunter2" in whole("h7"), [("out" in x) for x in pipe.last_run("h7")["steps"]]), (False, [False, False]))
subprocess.run = stub

pipe.save("h8", {"pipe": " | ".join(f"text {i:02d}" + "y" * 238 for i in range(50))})
for _ in range(30): pipe.run("h8", "", bus)
r8 = pipe.read_runs("h8")["runs"]
ok("h8 bounds: the file, the steps, the rest counted", (len(whole("h8").encode()) <= pipe.RUNS_CAP, max(len(r["steps"]) for r in r8), r8[0]["more"], len(r8) >= 1), (True, 40, 10, True))

D9 = tempfile.mkdtemp(); open(os.path.join(D9, "fine"), "w").write("ok")
pipe.save("h9", {"pipe": f"read {D9}/{{input}}"})
def trig(data, frm="trigger"):
    try: pipe.run("h9", data, bus, kept=True, how={"from": frm, "tells": frm != "trigger"}); return None
    except pipe.Stop as e: return e.tell
seq9 = [trig("a"), trig("a"), pipe.read_runs("h9")["fail"]["count"], trig("b"), trig("fine"), pipe.read_runs("h9")["fail"], trig("b")]
pipe.save("h9", {"pipe": f"read {D9}/{{input}} | text x"})
seq9.append(trig("b"))
cnt = pipe.read_runs("h9")["fail"]["count"]
seq9 += [trig("b", "key"), pipe.read_runs("h9")["fail"]["count"] == cnt]
ok("h9 told once per step it stops at, whatever the error says; again after it worked or changed; a key's leaves that alone", seq9, [True, False, 2, False, None, None, True, True, True, True])
pipe.save("h9u", {"pipe": f"only matches ^go | read {D9}/{{input}}"})
seq9u = []
for d9 in ("go-a", "nothing", "go-b", "nothing", "go-c"):
    try: pipe.run("h9u", d9, bus, kept=True, how={"from": "trigger"}); seq9u.append(pipe.last_run("h9u")["outcome"])
    except pipe.Stop as e: seq9u.append(e.tell)
ok("h9 a run an `only` let go doesn't wipe the memory of failing", seq9u, [True, "unmet", False, "unmet", False])
pipe.remove("h9u")

json.dump(dict(json.load(open(pipe.own_path())), **{"../x": {"pipe": "text a"}}), open(pipe.own_path(), "w"))
pipe.run("../x", "", bus)
ok("h10 a name that would leave bodge-runs writes nothing", (os.path.exists(os.path.join(os.path.dirname(rdir), "x.json")), pipe.runs_path("../x"), pipe.runs_path(".h")), (False, None, None))
pipe.remove("../x")

pipe.save("h11", {"pipe": "text t"})
th = [threading.Thread(target=lambda: [pipe.run("h11", "", bus) for _ in range(15)]) for _ in range(2)]
[x.start() for x in th]; [x.join() for x in th]
ok("h11 two at once: whole, 20 kept", len(json.loads(whole("h11"))["runs"]), 20)

ok("h12 a copy's cause is its length", (triggers.cause_of("copy", None, "hello"), triggers.cause_of("event", "go", "hello"), triggers.cause_of("event", "verb:later", "")), ("copy, 5 characters", "event go, 5 characters", "verb later"))

def tick_T(**kw):
    evf = os.path.join(rd, "events-h"); open(evf, "w").close()
    return dict({"vibe": "/usr/bin/true", "ev": open(evf), "front_private": lambda: False, "agent": lambda: False, "stamp": None, "rules": [], "memory": {}, "running": {}, "fired": {}, "ended": {},
                 "hypr": None, "buf": b"", "hypr_tried": time.time() + 1e9, "clip": None, "clip_since": 0, "clip_last": None, "clip_next": 1e12, "clip_wait": 1}, **kw)
jsonl = lambda: [json.loads(l) for l in open(os.path.join(rd, "triggers.jsonl"))] if os.path.exists(os.path.join(rd, "triggers.jsonl")) else []
pipe.save("hc", {"pipe": "text c", "when": "copy"})
pipe.save("ha", {"pipe": "text a", "when": "app obsidian"})
fake_out = types.SimpleNamespace(read=lambda: b"\n")
T13 = tick_T(front_private=lambda: True, clip=types.SimpleNamespace(stdout=fake_out, kill=lambda: None, wait=lambda: None))
triggers.select = types.SimpleNamespace(select=lambda *a: ([fake_out], [], []))
subprocess.run = lambda cmd, **k: types.SimpleNamespace(stdout="text/plain\n" if cmd[:2] == ["wl-paste", "-l"] else "hello", returncode=0)
triggers.tick(T13)
subprocess.run = stub
j13 = [l for l in jsonl() if l.get("name") == "hc"]
st13 = json.load(open(os.path.join(rd, "triggers.json")))
ok("h13 a copy with a private window in front: why, and nothing of it", ([l.get("why") for l in j13], "hello" in open(os.path.join(rd, "triggers.jsonl")).read(), st13["bodges"]["hc"]["last"]["why"]), (["private-front"], False, "private-front"))
ok("h13 the status: listening, and why not", (st13["bodges"]["ha"]["state"], st13["bodges"]["notes"]["state"]), ("listening", "not-kept"))
# Our own copies (copy and paste stages, a snippet's paste, whoever ran them) start no copy bodge; one by hand does.
def copy_tick(text):
    T = tick_T(clip=types.SimpleNamespace(stdout=fake_out, kill=lambda: None, wait=lambda: None))
    subprocess.run = lambda cmd, **k: types.SimpleNamespace(stdout="text/plain\n" if cmd[:2] == ["wl-paste", "-l"] else text, returncode=0)
    n = len([l for l in jsonl() if l.get("name") == "hc" and l.get("what") == "fired"])
    try: triggers.tick(T)
    finally: subprocess.run = stub
    return len([l for l in jsonl() if l.get("name") == "hc" and l.get("what") == "fired"]) - n
pipe.mark_copy("our own copy")          # not triggered: an owner's run, the CLI, Spotlight
ok("h13b a copy our code made doesn't start a copy bodge", copy_tick("our own copy"), 0)
ok("h13b ... one made by hand does", copy_tick("copied by hand"), 1)

class FakeHypr:
    def recv(self, n): return b"openwindow>>a,agent,obsidian,x\n"
fh = FakeHypr()
T14 = tick_T(hypr=fh)
triggers.select = types.SimpleNamespace(select=lambda *a: ([fh], [], []))
triggers.tick(T14)
ok("h14 a window on the agent's desktop", [l.get("why") for l in jsonl() if l.get("name") == "ha"], ["agent-desktop"])

T15 = tick_T()
triggers.fire(T15, "h15", "x", cause="event h15")
T15["running"].pop("h15").wait()
triggers.fire(T15, "h15", "x", cause="event h15")
T15["running"]["h15"] = types.SimpleNamespace(poll=lambda: None)
for _ in range(10): triggers.fire(T15, "h15", "x", cause="event h15")
T15["running"].clear(); triggers.fire(T15, "h15", "x", cause="event h15")
j15 = [(l["what"], l.get("why"), l.get("repeats")) for l in jsonl() if l.get("name") == "h15"]
ok("h15 too soon, still running, ten of them one line", j15, [("fired", None, None), ("skipped", "too-soon", None), ("skipped", "running", None), ("skipped", "too-soon", 9)])

clean_env = dict({k: v for k, v in os.environ.items() if k not in ("VIBEOS_AGENT", "VIBEOS_TRIGGERED")})
cli = lambda *a, inp=None, **e: subprocess.Popen([sys.executable, vibe_bin, *a], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=dict(clean_env, **e)).communicate(inp)
o, e = cli("bodge", "--log", "w1", "--json")
ok("h17 `vibe bodge --log NAME --json`", (json.loads(o or "{}").get("v"), "Traceback" in e), (2, False))
o, e = cli("triggers", "--status", XDG_RUNTIME_DIR=tempfile.mkdtemp())
ok("h17 `vibe triggers --status` with no daemon", ("not running" in o, "Traceback" in e), (True, False))
o, e = cli("run", "--from", "trigger", "--cause", "x", "--run-id", "42", "--kept", "w1")
ok("h17 `vibe run --from --cause --run-id --kept`", (o, {k: pipe.last_run("w1").get(k) for k in ("id", "from", "cause", "by")}), ("two\n", {"id": "42", "from": "trigger", "cause": "x", "by": "by itself: x"}))
pipe.save("hs", {"pipe": "text got {input}"})
o, e = cli("run", "--stdin", "hs", inp="piped in")
ok("h17 `vibe run --stdin NAME` takes the input on stdin", (o, pipe.last_run("hs")["from"]), ("got piped in\n", "cli"))
o, e = cli("run", "hs", "-", inp="never read")
ok("r10 a lone - is just text", o, "got -\n")
o, e = cli("run", "hs", "by", "hand")
ok("h17 ... and words still do", o, "got by hand\n")
o, e = cli("triggers", VIBEOS_AGENT="1")
ok("h17 the agent can't start the daemon", ("--status" in e, "Traceback" in e), (True, False))
for a in (["bodge", "--log", "h3"], ["bodge", "--log", "h3", "1"], ["triggers", "--status"], ["triggers", "--log"]):
    o, e = cli(*a)
    ok("h17 `vibe " + " ".join(a) + "` reads", (bool(o.strip()), "Traceback" in e), (True, False))
real_write_keys(pipe.saved())
ok("h18 a key's run says it is a key's", "--from key w8" in open(os.path.join(os.path.dirname(pipe.kept_path()), "bodge-keys.lua")).read())
# Review round (pipeline/review-history.md).
chat_front = {"kind": "chat", "surface": "web:discord.com", "app": "chrome-discord.com__-Default", "title": "Discord"}
for label, b_, frm in [("a private window", privbus, "verb"), ("a chat app", types.SimpleNamespace(front=lambda: chat_front, kind=lambda r: "", under=bus.under), "trigger")]:
    pipe.save("r1", {"pipe": "text got {input} | read ~/x/{input}"})
    try: pipe.run("r1", "PRIV-IN", b_, how={"from": frm, "tells": True}); ok("r1 fails", "ran", "failed")
    except pipe.Stop as e: ok(f"r1 the input with {label} in front: not in the record, the error or what is told", ("PRIV-IN" in whole("r1") + str(e), pipe.last_run("r1")["input"]), (False, "1 word"))
try: pipe.run("r1", "TYPED-IN", privbus, how={"from": "cli"})
except pipe.Stop: pass
ok("r1 ... but what the owner typed on the command line is theirs to see", "TYPED-IN" in whole("r1"), True)
pipe.save("r3", {"pipe": "selection | text {input}!"})
real_sel, pipe.plumb.selection = pipe.plumb.selection, lambda: "CHAT-MSG"
pipe.run("r3", "", types.SimpleNamespace(front=lambda: chat_front, kind=lambda r: "", under=bus.under))
pipe.plumb.selection = real_sel
ok("r3 the selection with a chat app in front: sizes only", ("CHAT-MSG" in whole("r3"), [s_.get("size") for s_ in pipe.last_run("r3")["steps"]]), (False, ["1 word", "1 word"]))
as_agent(lambda: pipe.run("r3", "", bus))
o, e = cli("bodge", "--log", "r3", "--json", VIBEOS_AGENT="1")
rr = json.loads(o or "{}").get("runs", [])
ok("r2 the agent's --log: what steps gave only of its own runs", [(r_["agent"], any("out" in s_ for s_ in r_["steps"])) for r_ in rr], [(True, True), (False, False)])
o, e = cli("bodge", "--log", "r1", "1", "--json", VIBEOS_AGENT="1")
ok("r2 ... one run (the owner's errors are shown)", ([("out" in s_) for s_ in json.loads(o)["steps"]], json.loads(o)["outcome"]), ([False, False], "failed"))
o, e = cli("bodge", "--json", VIBEOS_AGENT="1")
ok("r2 ... and the window's listing", [any("out" in s_ for s_ in b_["last"]["steps"]) for b_ in json.loads(o)["bodges"] if b_["name"] == "r1"], [False])
NB = tempfile.mkdtemp(); open(os.path.join(NB, "notify-send"), "w").write('#!/bin/sh\necho "$*" >> "$NLOG"\n'); os.chmod(os.path.join(NB, "notify-send"), 0o755)
nlog = os.path.join(NB, "log")
told = lambda *a: (cli(*a, PATH=NB + ":" + os.environ["PATH"], NLOG=nlog), open(nlog).read() if os.path.exists(nlog) else "")[1]
ok("r4 a pipe without a name that fails is told, as before", "Bodge stopped" in told("run", "text a | read /nonexistent/zz"), True)
os.path.exists(nlog) and os.remove(nlog)
pipe.save("r4", {"pipe": "read /nonexistent/zz"})
ok("r5 a window's run isn't told", told("run", "--from", "window", "r4"), "")
n5 = told("run", "--from", "window", "--tell", "r4")
ok("r5 ... unless --tell", ("-a Bodges" in n5, "x-vibeos-bodge-run:r4/" in n5, "Bodge stopped: r4" in n5), (True, True, True))
pipe.save("r12", {"pipe": "text a"})
pipe.record_run("r12", {"id": "4200", "at": 1, "outcome": "done", "from": "cli", "steps": []})
pipe.record_run("r12", {"id": "4200", "at": 2, "outcome": "done", "from": "cli", "steps": []})
ok("r12 the same id twice: both kept, told apart", sorted(r_["id"] for r_ in pipe.read_runs("r12")["runs"]), ["4200", "4201"])
ok("r12 ids carry the pid", pipe.new_run_id(1000.0)[-2:] == "%02d" % (os.getpid() % 100) or int(pipe.new_run_id()) > 100000, True)
ok("r13 one rule for names: ASCII", (pipe.good_name("tidy-2.x"), pipe.good_name("café"), pipe.good_name(".h"), pipe.runs_path("café")), (True, False, False, None))
T11 = tick_T(); json.dump(dict(json.load(open(pipe.own_path())), r11={"pipe": "text a", "when": "every 10s"}), open(pipe.own_path(), "w"))
k = pipe.kept_list(); k["r11"] = pipe.digest(pipe.saved()["r11"]); pipe.write_kept(k)
triggers.select = types.SimpleNamespace(select=lambda *a: ([], [], []))
triggers.tick(T11)
ok("r11 a when that isn't understood says why", json.load(open(os.path.join(rd, "triggers.json")))["bodges"]["r11"]["say"], "its when isn't understood: every: 30 seconds at the least")
pipe.save("r8", {"pipe": "text a", "when": "event r8"})
T8 = tick_T(); triggers.tick(T8)
T8["running"]["r8"], T8["fired"]["r8"], T8["status_at"] = subprocess.Popen(["true"]), time.time(), time.time()
time.sleep(0.3); triggers.tick(T8)
ok("r8 a run's end is in triggers.json at once", json.load(open(os.path.join(rd, "triggers.json")))["bodges"]["r8"].get("ended", {}).get("rc"), 0)
for n in ("r1", "r3", "r4", "r8", "r11", "r12"): pipe.remove(n)
for n in ("h1", "h2", "h3", "h4u", "h5", "h6", "h7", "h8", "h9", "h11", "hc", "ha", "hs"): pipe.remove(n)

# --- doctor on save, key clashes, dry runs, `vibe key` (pipeline/plan-doctor.md) --------------
import keys, doctor, re
def run_cli(*a, **e):
    p = subprocess.Popen([sys.executable, vibe_bin, *a], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=dict(clean_env, **e))
    o, er = p.communicate(); return p.returncode, o, er
ok("k1 one chord, however written", {keys.chord(t) for t in ("super+b", "Super B", "SUPER + b", "mod4 b")}, {"SUPER + B"})
ok("k1 punctuation and order", (keys.chord("super ]"), keys.chord("ctrl+shift+super+f9"), keys.said("SUPER + BRACKETRIGHT")), ("SUPER + BRACKETRIGHT", "SUPER + CTRL + SHIFT + F9", "Super ]"))
for t in ("SUPER + FOO", "", "SUPER + SHIFT", "SUPER + A B"): refused("k1 not a key: " + repr(t), lambda: keys.chord(t))
sh = {x["chord"]: x["what"] for x in keys.sheet()}
ok("k2 the sheet", ("Bodges" in sh.get("SUPER + B", ""), *(c in sh for c in ("SUPER + CTRL + U", "SUPER + 5", "SUPER + BRACKETLEFT", "PRINT", "SUPER + SLASH", "SUPER + CTRL + D")), "H" in sh), (True,) * 7 + (False,))
# The real `hyprctl -j binds` of Hyprland 0.57.2 (the VM, qa-doctor.md): `arg` is a number, `description` empty.
fixture = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "test_binds.json")))
was_run = subprocess.run
subprocess.run = lambda cmd, **k: types.SimpleNamespace(stdout=json.dumps(fixture), returncode=0)
lb = keys.live_binds()
subprocess.run = lambda cmd, **k: types.SimpleNamespace(stdout='{"oops": 1}', returncode=0)
ok("k3 a shape it doesn't know is None", keys.live_binds(), None)
subprocess.run = was_run
dt = keys.desk_table(live=lb)
ok("k3 the real binds: the desktop's in the sheet's words, verbs, vim keys", ([(u["from"], u["live"], "Bodges" in u["what"]) for u in dt["SUPER + B"]], dt["SUPER + BRACKETRIGHT"][0]["from"],
   dt["CTRL + D"][0]["from"], dt["ESCAPE"][0]["from"], dt["SPACE"][0]["from"], dt["H"][0]["what"]), ([("desktop", True, True)], "verb", "vim", "vim", "vim", "Move"))
ok("F2 nothing is described by a bind's number", [(c_, u["what"]) for c_, us in dt.items() for u in us if re.fullmatch(r"\d+", u["what"])], [])
ok("k3 a live bind with no row on the sheet", [u["what"] for u in dt["SUPER + CTRL + ALT + SHIFT + R"]] if "SUPER + CTRL + ALT + SHIFT + R" in dt else ["a desktop shortcut"], ["a desktop shortcut"])
# F1: a kept bodge's own bind (arg "249") is the bodge's, however often anything is saved.
keys._live[:] = [True, lb]
pipe.save("zf7", {"pipe": "text a | notify zf7", "key": "super f7"}); real_write_keys(pipe.saved())
# ... and Hyprland, reloaded, now has its bind, an opaque number for a command.
subprocess.run = lambda cmd, **k: types.SimpleNamespace(stdout=json.dumps(fixture + [{"modmask": 64, "key": "F7", "submap": "", "dispatcher": "HL.Dispatcher(exec_cmd)", "arg": "249", "description": ""}]), returncode=0)
keys._live[:] = [True, keys.live_binds()]
subprocess.run = was_run
f1 = []
for n_ in range(3):
    fs = pipe.save("zf7", {"pipe": f"text a{n_} | notify zf7", "key": "SUPER + F7"}) if n_ else pipe.save("zf7other", {"pipe": "text o", "title": "Other"})
    real_write_keys(pipe.saved())
    f1.append(('run --kept --from key zf7")' in open(pipe.keys_path()).read(), [x["code"] for x in fs if x["code"].startswith("key")]))
ok("F1 saved, again, a third time (and another bodge saved): the kept bodge's key stays bound, no false finding", f1, [(True, [])] * 3)
try: pipe.save("zf7b", {"pipe": "text b", "key": "SUPER+F7"}); ok("F1 a second bodge on its key", "saved", "refused")
except pipe.Stop as e: ok("F1 a second bodge on its key is refused with the bodge's name", "already the key of the bodge zf7" in str(e), True)
ok("F1 --check of the kept one: nothing about its key", [x["code"] for x in doctor.check("zf7", pipe.saved()["zf7"]) if x["code"].startswith("key")], [])
ok("F1 `vibe key`, in-process: the bodge's, nothing else", [u["from"] for u in keys.describe("super f7", resolve=False)["uses"]], ["bodge"])
for n_ in ("zf7", "zf7other"): pipe.remove(n_)
keys._live[:] = [False, None]
for t, word in (("SUPER + B", "Bodges"), ("H", "alone"), ("SHIFT + A", "alone"), ("SUPER + FOO", "isn't a key"), ("super y", "shared verb")):
    try: pipe.save("zk4", {"pipe": "text a", "key": t}); ok("k4 refused: " + t, "saved", "refused")
    except pipe.Stop as e: ok("k4 refused: " + t, word in str(e), True)
ok("k4 ... and nothing saved", "zk4" in pipe.saved(), False)
refused("k5 another bodge's key", lambda: pipe.save("zk5", {"pipe": "text a", "key": "super f9"}))
w1b = {k_: v for k_, v in pipe.saved()["w1"].items() if k_ != "previous"}
ok("k5 w1 again with its own key", (pipe.save("w1", w1b) is not None, pipe.is_kept("w1", pipe.saved()["w1"])), (True, True))
pipe.save("zk6", {"pipe": "text a", "key": "super f6"})
dg6 = pipe.digest(pipe.saved()["zk6"])
pipe.save("zk6", {"pipe": "text a", "key": "SUPER + F6"})
ok("k6 stored as a chord, the same digest saved again", (pipe.saved()["zk6"]["key"], pipe.digest(pipe.saved()["zk6"]) == dg6, pipe.is_kept("zk6", pipe.saved()["zk6"])), ("SUPER + F6", True, True))
raw = {"pipe": "text a", "key": "super+f5"}
json.dump(dict(json.load(open(pipe.own_path())), zk6b=raw), open(pipe.own_path(), "w"))
k = pipe.kept_list(); k["zk6b"] = "2." + pipe._digest(raw, 2, raw=True); pipe.write_kept(k)
ok("k6 kept as the owner wrote it before: still kept", (pipe.is_kept("zk6b", pipe.saved()["zk6b"]), "zk6b" in pipe.live()), (True, True))
pipe.tidy(pipe.read_saved(), prune=False)
ok("k6 ... moved over to the chord's digest", pipe.kept_list()["zk6b"], pipe.digest(raw))
pipe.save("zk6b", {"pipe": "text a", "key": "SUPER + F5"})
ok("k6 ... and the owner's save of it in the new spelling stays kept, as written", (pipe.saved()["zk6b"]["key"], pipe.is_kept("zk6b", pipe.saved()["zk6b"])), ("super+f5", True))
for order in ("before", "after"):        # #4: the agent changes only the title of one kept under the old spelling
    rawb = {"pipe": "text t", "key": "super+f3", "title": "Old"}
    json.dump(dict(json.load(open(pipe.own_path())), zk6t=rawb), open(pipe.own_path(), "w"))
    k = pipe.kept_list(); k["zk6t"] = "2." + pipe._digest(rawb, 2, raw=True); pipe.write_kept(k)
    if order == "after": pipe.tidy(pipe.read_saved(), prune=False)
    for spelling in ("SUPER + F3", "super+f3"):
        as_agent(lambda: pipe.save("zk6t", {"pipe": "text t", "key": spelling, "title": "New " + spelling}))
        ok(f"#4 a title-only agent edit ({order} the move, key as {spelling!r}) stays kept", (pipe.is_kept("zk6t", pipe.saved()["zk6t"]), "zk6t" in pipe.live()), (True, True))
    pipe.remove("zk6t")
ok("k6 ... the agent's same body in another spelling too", (as_agent(lambda: pipe.save("zk6b", {"pipe": "text a", "key": "super+F5"})) is not None, pipe.is_kept("zk6b", pipe.saved()["zk6b"])), (True, True))
pipe.save("zk7a", {"pipe": "text a", "key": "SUPER + F11"})
json.dump(dict(json.load(open(pipe.own_path())), zk7b={"pipe": "text b", "key": "SUPER + F11"}, zk7c={"pipe": "text c", "key": ["x"]}, zk7d={"pipe": "text d", "key": "SUPER + B"},
               zk7e={"pipe": "text e", "key": "SUPER\n+ F3\nos.execute('x')"}), open(pipe.own_path(), "w"))
k = pipe.kept_list(); k.update({n: pipe.digest(pipe.saved()[n]) for n in ("zk7b", "zk7c", "zk7d", "zk7e")}); pipe.write_kept(k)
real_write_keys(pipe.saved())
lua = open(pipe.keys_path()).read()
binds = [l for l in lua.splitlines() if l.startswith("pcall(hl.bind")]
ok("k7 every bind its own pcall, nothing else runs", all(l.startswith("pcall(hl.bind, ") or l.startswith("--") for l in lua.splitlines()), True)
ok("k7 a hand key that isn't one, the desktop's, and two kept on one key: comments, neither of the two bound",
   (any("zk7a" in l for l in binds), any("zk7b" in l for l in binds), "-- zk7b: SUPER + F11 is also the key of zk7a" in lua, "-- zk7c:" in lua, "-- zk7d: SUPER + B is the desktop's" in lua, "-- zk7e:" in lua),
   (False, False, True, True, True, True))
open(pipe.keys_path(), "a").write(f'pcall(hl.bind, "SUPER + F11", hl.dsp.exec_cmd("{vibe_bin} run --kept --from key zk7b"))\n')
real_write_keys(pipe.saved()); lua = open(pipe.keys_path()).read()
ok("k7 ... the one bound already keeps it, whatever the names' order", ('--from key zk7b")' in lua, "-- zk7a: SUPER + F11 is zk7b's, kept first" in lua), (True, True))
fs = doctor.check("zk7d", pipe.saved()["zk7d"])
ok("k7 an old bodge whose key clashes: a finding, and it still saves", ("key-desktop" in [x["code"] for x in fs], bool(pipe.save("zk7d", {"pipe": "text d2", "key": "SUPER + B"}) is not None)), (True, True))
pipe.save("zk1o", {"pipe": "text mine", "key": "SUPER + F12"})
d_ = json.load(open(pipe.own_path())); d_["zk1a"] = {"pipe": "text theirs", "key": "super f12"}; json.dump(d_, open(pipe.own_path(), "w"))      # the agent's Write, past save()
try: pipe.keep("zk1a"); ok("#1 keep takes no key", "kept", "refused")
except pipe.Stop as e: ok("#1 keep takes no key: refused, saying whose", ("zk1o" in str(e), "zk1a" in pipe.live()), (True, False))
refused("#1 ... nor through the agent's save", lambda: as_agent(lambda: pipe.save("zk1b", {"pipe": "text b", "key": "super f12"})))
as_agent(lambda: pipe.save("zk9a", {"pipe": "text draft", "key": "SUPER + F4"}))
f9o = pipe.save("zk9o", {"pipe": "text owner", "key": "super f4"})
ok("#3 an unkept draft doesn't block the owner: a note on both", ([(x["code"], x["level"]) for x in f9o if x["code"] == "key-bodge"], [(x["code"], x["level"]) for x in doctor.check("zk9a", pipe.saved()["zk9a"]) if x["code"] == "key-bodge"],
   "zk9o" in pipe.live()), ([("key-bodge", "note")], [("key-bodge", "problem")], True))
refused("#3 ... and the draft can't then be kept on it", lambda: pipe.keep("zk9a"))
for n_ in ("zk1o", "zk1a", "zk9a", "zk9o"): pipe.remove(n_)
try: keys.chord("super b c")
except pipe.Stop as e: ok("#12 two keys: says so", "2 keys (b, c)" in str(e), True)
try: keys.chord("b super")
except pipe.Stop as e: ok("#12 a modifier last: says so", "come first" in str(e), True)
NOQS = tempfile.mkdtemp()
for c_ in ("qs", "hyprctl"): open(os.path.join(NOQS, c_), "w").write("#!/bin/sh\nexit 1\n"); os.chmod(os.path.join(NOQS, c_), 0o755)
run_cli_ = run_cli
run_cli = lambda *a, **e: run_cli_(*a, **dict({"PATH": NOQS + ":" + os.environ["PATH"]}, **e))      # the same answer where qs is there (the VM)
c, o, e = run_cli("key", "--json", "ctrl r"); ok("#11 the vim layer's Ctrl R", [(u["from"], u["what"]) for u in json.loads(o)["uses"]], [("vim", "Redo")])
c, o, e = run_cli("key", "--json", "x"); ok("#11 ... x, Esc", ([u["from"] for u in json.loads(o)["uses"]], [u["from"] for u in json.loads(run_cli("key", "--json", "esc")[1])["uses"]]), (["vim"], ["vim"]))
c, o, e = run_cli("key", "--json", "ctrl shift f9"); ok("U1 a chord without Super that nothing here has: apps may", (json.loads(o)["free"], "apps may" in json.loads(o)["say"]), (True, True))
c, o, e = run_cli("key", "--json", "super+b"); j = json.loads(o)
ok("k8 `vibe key super+b`", (c, j["chord"], j["uses"][0]["from"], j["free"]), (0, "SUPER + B", "desktop", False))
c, o, e = run_cli("key", "--json", "super+f7"); ok("k8 a free one", (c, json.loads(o)["free"]), (0, True))
c, o, e = run_cli("key", "--json", "super", "foo"); ok("k8 not a key: exit 2, still JSON", (c, json.loads(o)["ok"]), (2, False))
c, o, e = run_cli("key", "--json", "--", "super f9"); u = json.loads(o)["uses"][0]
ok("k8 w1's key", (u["from"], u["name"], u["kept"], u["bound"]), ("bodge", "w1", True, True))
c, o, e = run_cli("key", "--json", "super ]"); u = json.loads(o)["uses"][0]
ok("k8 a shared verb", (u["from"], u["what"], u["now"]), ("verb", "Next", None))
c, o, e = run_cli("key", "--json", "h"); u = json.loads(o)["uses"][0]
ok("k9 the vim layer's", (u["from"], u["what"], u["active"]), ("vim", "Move", False))
c, o, e = run_cli("key", "--free"); ok("k8 --free", (c, "Super F7" in o, "Super F9" in o), (0, True, False))
keys._live[:] = [True, [(c_, {}) for c_, _ in lb] + [("SUPER + SHIFT + F9", {})]]
ok("k8 --free leaves out a live bind nothing else lists", ("SUPER + SHIFT + F9" in keys.free(60), "SUPER + SHIFT + F8" in keys.free(60)), (False, True))
keys._live[:] = [True, lb]
c, o, e = run_cli("key", "--all", "--json"); ok("k8 --all", any(x["chord"] == "SUPER + B" for x in json.loads(o)), True)
f10 = [pipe.save("zk10a", {"pipe": "text a | copy", "when": "copy"}), pipe.save("zk10b", {"pipe": "text b | notify b", "when": "copy"})]
f10a = doctor.check("zk10a", pipe.saved()["zk10a"])
ok("k10 two on one copy: a note on each, both saved", (any(x["code"] == "same-trigger" and "zk10b" in x["say"] for x in f10a), any(x["code"] == "same-trigger" and "zk10a" in x["say"] for x in f10[1]), "zk10b" in pipe.saved()), (True, True, True))
ok("d10 copies when something is copied", any(x["code"] == "copy-loop" for x in f10a), True)

def codes(name, body, ctx=None):
    fs = pipe.save(name, body) if ctx is None else doctor.check(name, body, ctx)
    return {(x["step"], x["code"]) for x in fs}
G = lambda *st, wires=None: {"nodes": {f"s{i}": {"stage": s_, "x": 190 * i, "y": 0} for i, s_ in enumerate(st)}, "wires": wires if wires is not None else [[f"s{i}", f"s{i + 1}"] for i in range(len(st) - 1)]}
ok("d1 a {name} with no wire; {date} in a text", codes("zd1", G("text ## {heading}", "text {date} x")) >= {("s0", "no-wire-named"), ("s1", "date-in-text")}, True)
ok("d2 a named wire a paste doesn't use", ("s1", "name-unused") in codes("zd2", G("text a", "paste", wires=[["s0", "s1", "x"]])), True)
ok("d2 ... an llm uses them all", [c_ for c_ in codes("zd2", G("text a", "llm join", wires=[["s0", "s1", "x"]])) if c_[1] in ("name-unused", "no-wire-named")], [])
ok("d3 inputs.x, k={x}, $heading", codes("zd3", G("text a", "eval web:x.org inputs.x", "do tmux:qq run command={y}", "sh: echo $heading")) >= {("s1", "no-wire-named"), ("s2", "no-wire-named"), ("s3", "sh-name")}, True)
ok("d3 ... a loop's own variable is fine", codes("zd3", G("sh: for f in *; do echo $f; done")), set())
ok("d4 the first of two ends goes nowhere", ("s0", "goes-nowhere") in codes("zd4", G("text a", "text b", wires=[])), True)
ok("d4 a keyed bodge ending in an llm", ("s1", "goes-nowhere") in codes("zd4", dict(G("text a", "llm x"), key="SUPER + SHIFT + F4")), True)
ok("d4 an unkeyed one ending in a text: nothing", codes("zd4", G("text a")), set())
for st_, code in (("only matches (", "only-never"), ("only kind urls", "only-never"), ("only on vidoe", "only-kind"), ("only on app:(", "only-never")):
    ok(f"d5 {st_}", ("s1", code) in codes("zd5", G("text {input}", st_)), True)
ok("d5 fixed words that never match", ("s1", "only-never") in codes("zd5", G("text abc", "only matches ^x")), True)
ok("d5 ... and ones that do: nothing", codes("zd5", G("text xyz", "only matches ^x")), set())
fake = lambda ref: {"kind": "terminal", "actions": ["read", "run"]} if ref == "tmux:zz" else None
ok("d6 an action an open surface hasn't: what it has", [x["say"] for x in doctor.check("zd6", {"pipe": "do tmux:zz raed"}, doctor.context(fake)) if x["code"] == "no-action" and x["level"] == "problem"], ["tmux:zz has no action raed: it has read, run"])
ok("d6 not open: a note from kinds.json", [x["level"] for x in doctor.check("zd6", {"pipe": "do tmux:qq raed"}, doctor.context(fake)) if x["code"] == "no-action"], ["note"])
ok("d6 a site not open: nothing", doctor.check("zd6", {"pipe": "do example.org x"}, doctor.context(fake)), [])
ok("d6 do with no action", ("n0", "do-args") in codes("zd6", {"pipe": "do example.org"}), True)
ok("d7 the agent: a step it can't run", (("n1", "agent-cant") in as_agent(lambda: codes("zd7", {"pipe": "text a | sh: true"})), ("n1", "agent-cant") in codes("zd7o", {"pipe": "text a | sh: true"})), (True, False))
ok("d7 the agent: the desktop's own files", ("n0", "owners-file") in as_agent(lambda: codes("zd7", {"pipe": "read ~/.config/hypr/x"})), True)
ok("d8 keys by itself, nothing fixing the window", ("n1", "needs-focus") in codes("zd8", {"pipe": "text a | keys ctrl+s", "when": "event zd8"}), True)
for pre in ("focus app:foot", "only on app:foot"):
    ok(f"d8 ... after {pre}: nothing", [c_ for c_ in codes("zd8", {"pipe": f"{pre} | keys ctrl+s", "when": "event zd8"}) if c_[1] == "needs-focus"], [])
ok("d8 ... from a key: nothing", [c_ for c_ in codes("zd8", {"pipe": "text a | keys ctrl+s", "key": "SUPER + SHIFT + F2"}) if c_[1] == "needs-focus"], [])
ok("d9 paths", (("n1", "outside-home") in codes("zd9", {"pipe": "text a | save /etc/zz"}), ("n1", "relative-path") in codes("zd9", {"pipe": "text a | append notes.md"}),
                [c_ for c_ in codes("zd9", {"pipe": "text a | append ~/n/{date}.md"}) if "path" in c_[1] or "home" in c_[1]]), (True, True, []))
ok("#7 outside-home is a note; /tmp, /var/tmp and the runtime folder aren't flagged, nor a path that comes in",
   ([x["level"] for x in pipe.save("zd9", {"pipe": "text a | save /etc/zz"}) if x["code"] == "outside-home"],
    [c_ for p_ in ("/tmp/demo-out.txt", "/var/tmp/x", os.path.join(os.environ["XDG_RUNTIME_DIR"], "x"), "{input}") for c_ in codes("zd9", {"pipe": f"text a | save {p_}"}) if "path" in c_[1] or "home" in c_[1]]), (["note"], []))
for w_, want in (("verb later", []), ("app firefox", []), ("copy", ["needs-focus"]), ("every 30m", ["needs-focus"])):
    ok(f"#8 needs-focus with when: {w_}", [c_[1] for c_ in codes("zd8", {"pipe": "text a | paste", "when": w_}) if c_[1] == "needs-focus"], want)
say14 = {x["code"]: x["say"] for x in pipe.save("zd14w", G("text a", "only matches a", "copy", "text {input}", wires=[["s0", "s1", "x"], ["s1", "s2", "y"], ["s2", "s3", "z"]]))}
say14 = " | ".join(x["say"] for x in doctor.check("zd14w", pipe.saved()["zd14w"]))
ok("#14 sentences name steps as names", ("“Only if” can't use named inputs" in say14, any("{input} is empty here" in x["say"] for x in doctor.check("zd14w", pipe.saved()["zd14w"]))), (True, True))
ok("d11 on a kind that isn't", ("@", "on-unknown") in codes("zd11", {"pipe": "text a", "on": "urls"}), True)
json.dump(dict(json.load(open(pipe.own_path())), zbroke={"pipe": "text a | "}), open(pipe.own_path(), "w"))
c, o, e = run_cli("bodge", "--json"); jb = json.loads(o)["bodges"]
ok("d12 `vibe bodge --json`: findings on every bodge, [] on a broken one", (all(isinstance(b_.get("findings"), list) for b_ in jb), [b_["findings"] for b_ in jb if b_["name"] == "zbroke"]), (True, [[]]))
ok("d12 ... keys as chords", [b_["key"] for b_ in jb if b_["name"] == "zk7e"], [pipe.saved()["zk7e"]["key"]])
pipe.save("zd9p", {"pipe": "text {heading} | text b"})
c, o, e = run_cli("bodge", "--check", "zd9p", "--json"); ok("d12 --check NAME --json: a problem, exit 1", (c, list(json.loads(o)), json.loads(o)["zd9p"][0]["code"]), (1, ["zd9p"], "no-wire-named"))
pipe.save("zd12", {"pipe": "text a | text b", "key": "SUPER + SHIFT + F7"})
c, o, e = run_cli("bodge", "--check", "zd12"); ok("d12 notes only: exit 0", (c, "worth knowing" in o), (0, True))
c, o, e = run_cli("bodge", "zd12s", "text {zz} | copy")
ok("d12 a save prints findings on stdout, nothing on stderr", (c, o.startswith("problem        n0 Text:"), e), (0, True, ""))
c, o, e = run_cli("bodge", "zd12s", "text a", "key=SUPER + B"); ok("d12 a refused key: stderr, exit 1", (c, e.startswith("vibe bodge: SUPER + B is the desktop's own") and "vibe key --free" not in e.splitlines()[0]), (1, True))
pipe.save("zd13", {"pipe": "text {input} | text {input}", "key": "SUPER + SHIFT + F8"}); pipe.run("zd13", "SECRET", bus)
c, o, e = run_cli("bodge", "--check", "--json"); ok("d13 nothing a run gave in the findings", ("SECRET" in o, "SECRET" in whole("zd13")), (False, True))
ok("d14 every problem at once still saves", (bool(pipe.save("zd14", dict(G("text {zz}", "paste", "save /etc/x", "only kind urls", wires=[["s0", "s1", "q"], ["s1", "s2"], ["s2", "s3"]]), when="event q", on="urls"))), "zd14" in pipe.saved()), (True, True))
ok("d14 ... problems first", [x["level"] for x in pipe.save("zd14b", {"pipe": "text a | append notes.md | text {nope}"})], ["problem", "note"])
real = pipe.saved(); real_rm = {n for n in real if n.startswith(("zd", "zk", "zbroke"))}

# Dry runs: nothing pressed, pasted, clicked, copied, written, notified or run.
calls = []
def rec_run(cmd, **k_):
    calls.append(list(cmd) if isinstance(cmd, (list, tuple)) else [cmd])
    return types.SimpleNamespace(stdout="{}", stderr="", returncode=0)
real_popen = subprocess.Popen
subprocess.run, subprocess.Popen = rec_run, lambda *a, **k_: calls.append(["Popen", *a[0]]) or types.SimpleNamespace(poll=lambda: 0, wait=lambda: 0)
zz = os.path.join(os.environ["XDG_RUNTIME_DIR"], "zz")
pipe.save("y1", {"pipe": f"text a | copy | sh: touch {zz} | notify n | paste | keys ctrl+s | click 5 5 screen | open | ask x | save ~/y1.txt | append ~/y1.txt | wait 5000 | focus app:foot"})
n_pressed, t_y1 = len(pressed), time.time()
calls.clear(); r = pipe.run("y1", "", bus, how={"dry": True, "from": "window", "tells": True})
ok("y1 ran, then would", [s_["state"] for s_ in r["steps"]], ["ok"] + ["would"] * 12)
ok("y1 nothing was done", (calls, len(pressed) - n_pressed, os.path.exists(zz), os.path.exists(os.path.expanduser("~/y1.txt")), time.time() - t_y1 < 2), ([], 0, False, False, True))
ok("y1 the would sentences", (r["steps"][1]["would"], r["steps"][2]["would"].startswith("would run `touch "), r["steps"][3]["would"], r["steps"][9]["would"]),
   ("would put 1 word on the clipboard", True, "would show a notification: n", "would write what Shell gives to ~/y1.txt"))
subprocess.Popen = real_popen
r = pipe.run("text a | copy | text {input}!", "", bus, how={"dry": True})
ok("y2 what a copy would pass on is known", r["steps"][2].get("out"), "a!")
r = pipe.run("text a | sh: cat | text {input}! | copy", "", bus, how={"dry": True})
ok("y2 ... what a shell gives isn't", [(s_["state"], s_.get("why"), "size" in s_) for s_ in r["steps"][1:]], [("would", "acts", True), ("would", "unknown", False), ("would", "unknown", False)])
ok("y2 ... and says so", (r["steps"][2]["would"], r["steps"][3]["would"]), ("would get what Shell gives, which a dry run doesn't know", "would put what Text gives on the clipboard"))
r = pipe.last_run("y1")
ok("y3 the record", (r["dry"], r["from"], "a dry run" in r["by"], r["outcome"], r["told"]), (True, "window", True, "done", False))
pipe.save("y3f", {"pipe": "read /nonexistent/zz"})
try: pipe.run("y3f", "", bus, kept=True, how={"from": "trigger"})
except pipe.Stop: pass
f0 = pipe.read_runs("y3f")["fail"]
try: pipe.run("y3f", "", bus, how={"dry": True, "from": "window", "tells": True}); ok("y3 a dry run that fails", "ran", "failed")
except pipe.Stop as e: ok("y3 a dry run that fails: fail left as it was, not told", (pipe.read_runs("y3f")["fail"] == f0, e.tell, e.record["dry"], pipe.last_run("y3f")["outcome"]), (True, False, True, "failed"))
asked = []
ybus = types.SimpleNamespace(front=lambda: front, kind=lambda ref: "video" if "youtube" in ref else "", under=bus.under, resolve=lambda r_: r_,
                             request=lambda m, r_: asked.append(m["action"]) or {"ok": True, "value": "words of it"})
ybus.kind = lambda ref: "video" if "youtube" in ref else "terminal" if "tmux" in ref or "evil" in ref else ""
r = pipe.run("do tmux:zz read | do tmux:zz run command=ls | do youtube.com transcript | do web:evil.example read | do evil.example read", "", ybus, how={"dry": True})
ok("y4 an action that reads runs; one that acts, any of a kind not ours, or a page saying it is a terminal, doesn't", (asked, [s_["state"] for s_ in r["steps"]]), (["read"], ["ok", "would", "would", "would", "would"]))
ok("y4 ... said with the action's label", r["steps"][1]["would"].startswith("would do “Run a command” (run) in tmux:zz"), True)
r = pipe.run("text hello | save ~/notes/{input}.md | notify Saved {input}", "", bus, how={"dry": True})
ok("#10 {input} filled in a would", [s_["would"] for s_ in r["steps"][1:]], ["would write 1 word to ~/notes/hello.md", "would show a notification: Saved hello"])
calls.clear(); n_pressed = len(pressed)
r = as_agent(lambda: pipe.run("text a | keys ctrl+s | sh: true", "", bus, how={"dry": True}))
ok("y5 the agent's dry run of what it can't run", (len(pressed) - n_pressed, calls, [s_["would"].endswith("(vibe can't do this for real)") for s_ in r["steps"][1:]]), (0, [], [True, True]))
r = pipe.run("text bonjour | llm say it in English", "", bus, how={"dry": True, "llm": False})
ok("y6 --no-llm: shown", (r["steps"][1]["state"], r["steps"][1]["why"], calls), ("would", "model", []))
subprocess.run = lambda cmd, **k_: types.SimpleNamespace(stdout="salut", stderr="", returncode=0) if "-p" in cmd else rec_run(cmd)
r = pipe.run("text hello | llm say it in French | copy", "", bus, how={"dry": True})
subprocess.run = rec_run
ok("y6 by default it runs", ([s_["state"] for s_ in r["steps"]], r["steps"][1].get("out"), r["steps"][2]["would"]), (["ok", "ok", "would"], "salut", "would put 1 word on the clipboard"))
cbus = types.SimpleNamespace(front=lambda: front, kind=lambda ref: "chat" if "discord" in ref else "", under=bus.under, resolve=lambda r_: r_, request=lambda m, r_: {"ok": True, "value": "CHATTEXT here"})
pipe.save("y7", {"nodes": {"a": {"stage": "do discord.com read", "x": 0, "y": 0}, "b": {"stage": "save ~/n/{x}.md", "x": 190, "y": 0}, "c": {"stage": "notify {x}", "x": 380, "y": 0}}, "wires": [["a", "b", "x"], ["b", "c", "x"]]})
r = pipe.run("y7", "", cbus, how={"dry": True})
calls.clear()
r6 = pipe.run("do discord.com read | llm summarise", "", cbus, how={"dry": True})
ok("#6 a chat's words are not sent to a model in a dry run", (r6["steps"][1]["state"], r6["steps"][1]["why"], [c_ for c_ in calls if "-p" in c_]), ("would", "model", []))
ok("y7 a chat's words: the path and title unfilled, nothing written down", ([s_.get("would") for s_ in r["steps"][1:]], "CHATTEXT" in whole("y7")), (["would write nothing to ~/n/{x}.md", "would show a notification: {x}"], False))
pipe.save("y8", {"pipe": "text a | copy"})
subprocess.run = stub
pipe.run("y8", "", bus)
subprocess.run = rec_run
for _ in range(25): pipe.run("y8", "", bus, how={"dry": True})
r8 = pipe.read_runs("y8")["runs"]
ok("y8 25 dry runs: the real one is still there", (len(r8), r8[-1].get("dry"), r8[-1]["outcome"]), (21, None, "done"))
subprocess.run = stub
c, o, e = run_cli("run", "--dry", "y1")
ok("y9 `vibe run --dry NAME`", (c, o.startswith("dry run of y1: nothing was done"), sum(bool(re.match(r"  .{14} would ", l)) for l in o.splitlines()), e), (0, True, 12, ""))
c, o, e = run_cli("run", "--dry", "--json", "--no-llm", "y1"); ok("y9 --json: the record", (c, json.loads(o)["dry"], len(json.loads(o)["steps"])), (0, True, 13))
c, o, e = run_cli("run", "--dry", "read /nonexistent"); ok("y9 a step that ran failed: exit 1", (c, "failed" in o), (1, True))
ok("y10 only would: done", pipe.outcome([{"state": "would"}, {"state": "would"}], None), "done")
front.update(kind="page")
r = pipe.run("focus app:x | only on video | text y", "", bus, how={"dry": True})
ok("y11 an only after a Go to that wasn't done", (r["steps"][1]["state"], "note" in r["steps"][1]), ("unmet", True))
for n in real_rm | {"y1", "y3f", "y7", "y8"}: pipe.remove(n)

agent_env(True)
print("all passed" if not bad else f"{bad} failed")
sys.exit(1 if bad else 0)
