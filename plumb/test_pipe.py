#!/usr/bin/env python3
"""Bodges without a desktop: graphs, named wires, `only`, `when`, what a recording becomes,
and what is refused. python3 plumb/test_pipe.py"""
import json, os, sys, tempfile, types
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ["XDG_CONFIG_HOME"], os.environ["XDG_RUNTIME_DIR"] = tempfile.mkdtemp(), tempfile.mkdtemp()
os.environ.pop("VIBEOS_AGENT", None)
import pipe, triggers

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
subprocess.run = lambda *a, **k: types.SimpleNamespace(stdout="{}", returncode=0)      # its notification
b = dict(pipe.saved()["notes"], when="every 30m")
pipe.save("notes", b)
ok("what the agent changed is not kept", pipe.is_kept("notes", pipe.saved()["notes"]), False)
ok("and has no part among the live ones", "notes" in pipe.live(), False)
ok("it is in the HUD's feed", json.loads(open(os.path.join(os.environ["XDG_RUNTIME_DIR"], "vibeos", "agent.jsonl")).read().splitlines()[-1])["name"], "notes")
print("all passed" if not bad else f"{bad} failed")
sys.exit(1 if bad else 0)
