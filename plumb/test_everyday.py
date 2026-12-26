#!/usr/bin/env python3
"""Snippets, quicklinks, saved for later and the agent's journal, without a desktop.
python3 plumb/test_everyday.py"""
import importlib.machinery, importlib.util, json, os, re, subprocess, sys, tempfile, types
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ["XDG_CONFIG_HOME"], os.environ["XDG_RUNTIME_DIR"], os.environ["HOME"] = tempfile.mkdtemp(), tempfile.mkdtemp(), tempfile.mkdtemp()      # never the real ones
os.environ.pop("VIBEOS_AGENT", None)
# Anything that would act on this machine is a stub that writes down it was asked.
STUBS, ACTED = tempfile.mkdtemp(), os.path.join(tempfile.mkdtemp(), "acted")
for c in ("wl-copy", "wl-paste", "wtype", "xdg-open", "notify-send", "hyprctl", "qs", "xdg-terminal-exec"):
    open(os.path.join(STUBS, c), "w").write(f'#!/bin/sh\necho "{c} $*" >> {ACTED}\n'); os.chmod(os.path.join(STUBS, c), 0o755)
os.environ["PATH"] = STUBS + os.pathsep + os.environ["PATH"]
import pipe, plumb, snippets, later

REPO = plumb.REPO
VIBE = os.path.join(REPO, "bin", "vibe")
bad = 0
def ok(what, got, want=True):
    global bad
    if got != want: bad += 1
    print(("ok  " if got == want else "FAIL"), what, "" if got == want else f"-> {got!r}, wanted {want!r}")
def refused(what, fn):
    try: fn(); ok(what, "ran", "refused")
    except pipe.Stop: ok(what, True)
def vibe(*a, env=None):
    return subprocess.run([sys.executable, VIBE, *a], capture_output=True, text=True, env=dict(os.environ, **(env or {})))
def acted():
    try: return open(ACTED).read()
    except OSError: return ""

# --- snippets ---------------------------------------------------------------
own = snippets.own_path()
os.makedirs(os.path.dirname(own), exist_ok=True)
json.dump({"_comment": "mine", "sig": {"title": "Signature", "keyword": ";s", "text": ["Best,", "Aryaman"], "note": "hand"},
           "today": {"text": "{date}"}, "../x": {"text": "a"}, "empty": {"text": ""}, "spaced": {"text": "a", "keyword": "a b"}, "five": 5},
          open(own, "w"))
ss, probs = snippets.load()
ok("load: a list of lines and a string", (ss["sig"]["text"], ss["today"]["text"], ss["today"]["title"]), ("Best,\nAryaman", "{date}", "today"))
ok("load: _comment skipped, bad entries reported, not raised", (sorted(ss), len(probs)), (["sig", "today"], 4))
snippets.add("multi", "one\ntwo", title="Two lines", keyword="ml")
raw = json.load(open(own))
ok("add: multi-line stored as a list", raw["multi"], {"title": "Two lines", "keyword": "ml", "text": ["one", "two"]})
ok("add: keeps _comment, hand-written keys and entries it doesn't read", (raw["_comment"], raw["sig"]["note"], raw["five"]), ("mine", "hand", 5))
refused("add: a keyword a quicklink has", lambda: snippets.add("x1", "a", keyword="gh"))
refused("add: a name that is another's keyword", lambda: snippets.add(";s", "a"))
refused("add: a bad name", lambda: snippets.add("../up", "a"))
refused("add: a word of the CLI's", lambda: snippets.add("paste", "a"))
ok("rm", (snippets.remove("multi"), snippets.remove("multi"), "multi" in json.load(open(own)), json.load(open(own))["_comment"]), (True, False, False, "mine"))

asked = []
get = {"clipboard": lambda: asked.append("c") or "{date} from the clip", "selection": lambda: asked.append("s") or "picked"}
pipe.clip_types = lambda: "text/plain\n"
ok("expand: {date}", bool(re.fullmatch(r"\d{4}-\d\d-\d\d", snippets.expand("{date}", get=get))))
ok("expand: {time}", bool(re.fullmatch(r"\d\d:\d\d", snippets.expand("{time}", get=get))))
ok("expand: {query}, {foo} left alone", snippets.expand("Hi {query}, {foo} {cursor}", "Bob", get), "Hi Bob, {foo} {cursor}")
ok("expand: nothing asked for without a placeholder", (snippets.expand("plain", get=get), asked), ("plain", []))
ok("expand: a clipboard holding {date} isn't filled again", snippets.expand("<{clipboard}> “{selection}”", get=get), "<{date} from the clip> “picked”")
ok("expand: never ends in a line break", snippets.expand("a\nb\n\r\n", get=get), "a\nb")
ok("expand: never ends in whitespace", [snippets.expand(t, get=get) for t in ("ls\n ", "ls\n\t", "ls\r\n", "a\rb")], ["ls", "ls", "ls", "a\nb"])
ok("expand: control characters dropped, line break and tab kept", snippets.expand("a\tb\x1b[201~c\x03\x7f\x00\x9b\nd\x1b", get=get), "a\tb[201~c\nd")
ok("expand: ... from the clipboard and the selection too", snippets.expand("{clipboard}|{selection}", get={"clipboard": lambda: "x\x1b[201~y\r\n", "selection": lambda: "hi\x03\x04"}), "x[201~y\n|hi")
ok("expand: {query} is one line", snippets.expand("Hi {query}!", "Bob\nrm -rf ~\n", get), "Hi Bob rm -rf ~!")
refused("expand: empty", lambda: snippets.expand("{query}\n", "", get))
refused("expand: longer than the cap", lambda: snippets.expand("x" * 20001, get=get))
pipe.clip_types = lambda: "text/plain\nx-kde-passwordManagerHint\n"
refused("expand: a password manager's copy on the clipboard", lambda: snippets.expand("{clipboard}", get=get))
pipe.clip_types = lambda: "text/plain\n"

staged, real_stage = [], pipe.stage
pipe.stage = lambda s, data, bus, named=None: staged.append((s, data))
snippets.add("reply", "Hi {query},\n", keyword="re")
snippets.paste("reply", "Bob")
ok("paste: through the pipe's paste stage, filled, no line break at the end", staged, [("paste", "Hi Bob,")])
os.environ["VIBEOS_AGENT"] = "1"
refused("paste: not for the agent", lambda: snippets.paste("reply", "Bob"))
del os.environ["VIBEOS_AGENT"]
pipe.stage = real_stage
# The real paste stage (its commands faked): our own copy is marked, so no copy bodge starts from it.
calls, real_run = [], pipe.subprocess.run
pipe.subprocess.run = lambda cmd, **k: calls.append(cmd) or types.SimpleNamespace(stdout='{"class": "gedit", "workspace": {"name": "1"}}', returncode=0)
snippets.paste("reply", "Cy")
pipe.subprocess.run = real_run
ok("a snippet's paste: copied, pasted with Ctrl+V, nothing typed, and marked", ([c[0] for c in calls], calls[-1][-4:], pipe.copied_by_bodge("Hi Cy,")), (["hyprctl", "wl-copy", "wtype"], ["-k", "v", "-m", "ctrl"], True))
r = vibe("snippet", "paste", "nope")
ok("vibe snippet paste nope: 3", r.returncode, 3)
r = vibe("snippet", "paste", "reply", "--", "Al", env={"VIBEOS_AGENT": "1"})
ok("vibe snippet paste under the agent: 1, nothing pasted", (r.returncode, "wtype" in acted()), (1, False))
r = vibe("snippet", "--json")
d = json.loads(r.stdout)
ok("vibe snippet --json", ([s["name"] for s in d["snippets"]], d["snippets"][0]["query"], d["snippets"][0]["preview"], "gh" in [l["name"] for l in d["links"]], len(d["problems"]) >= 4),
   (["reply", "sig", "today"], True, "Hi {query},", True, True))
r = subprocess.run([sys.executable, VIBE, "snippet", "add", "st", "title=From stdin", "--stdin"], input="line one\nline two\n", capture_output=True, text=True)
ok("vibe snippet add --stdin", (r.returncode, snippets.load()[0]["st"]["text"], snippets.load()[0]["st"]["title"]), (0, "line one\nline two", "From stdin"))
r = vibe("snippet", "add", "kw", "keyword=k1", "a", "b=c")
ok("vibe snippet add: leading options only", (r.returncode, snippets.load()[0]["kw"]["text"], vibe("snippet", "kw").stdout), (0, "a b=c", "a b=c\n"))

# --- quicklinks -------------------------------------------------------------
ls, _ = snippets.links()
ok("quicklinks: ours", (ls["gh"]["from"], ls["man"]["run"][0]), ("vibeOS", "xdg-terminal-exec"))
json.dump({"gh": {"title": "Mine", "url": "https://example.org/?q={query:q}"}, "yt": None, "ftp": {"url": "{query}"}, "neither": {"title": "x"},
           "bare": {"url": "https://x.test/{query}"}}, open(snippets.links_path(), "w"))
ls, probs = snippets.links()
ok("quicklinks: yours replaces, null hides, bad ones said", (ls["gh"]["title"], ls["gh"]["from"], "yt" in ls, "ftp" in ls, "neither" in ls, len(probs)), ("Mine", "yours", False, False, False, 2))
ok("{query:q} is quoted", snippets.link_target("gh", "a b&c"), {"url": "https://example.org/?q=a%20b%26c"})
opened, real_do = [], plumb.do
plumb.do = lambda t, v: opened.append((t["kind"], v, t["fields"]["url"])) or ""
snippets.open_link("gh", "vibe os")
ok("open_link: plumbing's url open", opened, [("url", "open", "https://example.org/?q=vibe%20os")])
refused("an empty query and no home", lambda: snippets.open_link("bare", ""))
json.dump({"ftp": {"url": "ftp://x.test/{query}"}}, open(snippets.links_path(), "w"))
ok("a url template that isn't http(s) isn't loaded", ("ftp" in snippets.links()[0], any("ftp: its url doesn't start" in p_ for p_ in snippets.links()[1])), (False, True))
real_links = snippets.links
snippets.links = (lambda real: lambda: ({**real()[0], "sneak": {"title": "s", "keyword": "sneak", "url": "https://x.test/{query}", "run": None, "home": None, "from": "yours"}, "fill": {"title": "f", "keyword": "fill", "url": "{query}", "run": None, "home": None, "from": "yours"}}, []))(snippets.links)
refused("a template that fills in to something not http(s) is refused", lambda: snippets.link_target("fill", "ftp://x.test/a"))
ok("... and one that does is fine", snippets.link_target("sneak", "a"), {"url": "https://x.test/a"})
snippets.links = real_links
json.dump({"tpl": {"url": "https://x.test/{query}"}, "raw": {"url": "https://{query}"}}, open(snippets.links_path(), "w"))
refused("a template that gives something that isn't a link", lambda: snippets.open_link("raw", "ftp://x y"))
refused("run: a query starting with -", lambda: snippets.link_target("man", "-x"))
ok("a NUL or control character in a query is dropped", snippets.link_target("man", "tm\x00ux\x1b"), {"run": ["xdg-terminal-exec", "man", "--", "tmux"]})
spawned, real_popen = [], subprocess.Popen
snippets.subprocess.Popen = lambda argv, **k: spawned.append(argv)
snippets.open_link("man", "tmux")
ok("run: an argv, {query} one argument", spawned, [["xdg-terminal-exec", "man", "--", "tmux"]])
os.environ["VIBEOS_AGENT"] = "1"
refused("run: not for the agent", lambda: snippets.open_link("man", "tmux"))
del os.environ["VIBEOS_AGENT"]
snippets.subprocess.Popen = real_popen
ok("empty query: home", snippets.link_target("gh", " "), {"url": "https://github.com"})
refused("empty query, no home", lambda: snippets.link_target("wiki", ""))
plumb.do = real_do
r = vibe("quicklink", "gh", "--print", "--", "a b")
ok("vibe quicklink --print: the URL, nothing run", (r.stdout, "xdg-open" in acted()), ("https://github.com/search?q=a%20b\n", False))
ok("vibe quicklink nope: 3", vibe("quicklink", "nope", "x").returncode, 3)
r = vibe("quicklink", "add", "dd", "https://duckduckgo.com/?q={query:q}", "title=Duck", "keyword=dd")
ok("vibe quicklink add", (r.returncode, snippets.links()[0]["dd"]["title"]), (0, "Duck"))
ok("vibe quicklink add has no way to a run", vibe("quicklink", "add", "x2", "https://a.test", "run=sh").returncode, 2)
refused("add_link: a keyword a snippet has", lambda: snippets.add_link("x3", "https://a.test", keyword="re"))
refused("... in other letters too (Spotlight ignores case)", lambda: snippets.add_link("x4", "https://a.test", keyword="RE"))
ok("rm: yours goes, ours is hidden", (snippets.remove_link("dd"), snippets.remove_link("aur"), "dd" in snippets.links()[0], "aur" in snippets.links()[0], snippets.remove_link("aur")), (True, True, False, False, False))
r = vibe("quicklink")
ok("vibe quicklink lists", (r.returncode, "gh " in r.stdout), (0, True))

# --- saved for later --------------------------------------------------------
p = later.path()
os.makedirs(os.path.dirname(p), exist_ok=True)
open(p, "w").write('{"title": "A", "url": "https://a.test", "at": 1}\nnot json\n{"title": "no url"}\n{"title": "B", "url": "https://b.test", "at": 2}\n{"title": "A again", "url": "https://a.test", "at": 3}\n')
ok("later: newest first, one each, bad lines skipped", [(x["title"], x["url"]) for x in later.items()], [("A again", "https://a.test"), ("B", "https://b.test")])
ok("rm by number", (later.remove("2"), [x["url"] for x in later.items()]), (1, ["https://a.test"]))
ok("a tombstone hides, has() agrees", later.has("https://b.test"), False)
later.add("https://b.test", "B back")
ok("saving again brings it back", [x["title"] for x in later.items()], ["B back", "A again"])
ok("rm of one that isn't there", later.remove("https://nope.test"), 0)
ok("vibe later rm of one that isn't there: 1", vibe("later", "rm", "--", "https://nope.test").returncode, 1)
r = vibe("plumb", "https://x.test/a")
ok("vibe plumb offers Save for later last", json.loads(r.stdout)["verbs"][-1]["id"], "later:add")
ok("vibe later add", vibe("later", "add", "https://x.test/a", "X").returncode, 0)
ok("... then Remove from saved for later", json.loads(vibe("plumb", "https://x.test/a").stdout)["verbs"][-1]["id"], "later:remove")
ok("--do later:remove appends a tombstone", (vibe("plumb", "--do", "later:remove", "https://x.test/a").returncode, json.loads(open(p).read().splitlines()[-1]).get("removed")), (0, True))
r = vibe("later", "--json")
ok("vibe later --json", [x["url"] for x in json.loads(r.stdout)], ["https://b.test", "https://a.test"])

# --- the agent's journal ----------------------------------------------------
spec = importlib.util.spec_from_loader("vibe_agent", importlib.machinery.SourceFileLoader("vibe_agent", os.path.join(REPO, "agent", "vibe-agent")))
agent = importlib.util.module_from_spec(spec); spec.loader.exec_module(agent)
os.makedirs(agent.RUN, exist_ok=True)
A = agent.act_of
L = "Hey Sam, the diagnosis came back"
def act(c, w): return {"cmd": c, "what": w}
for cmd, want in [
    ("bin/vibe run 'text a | paste'", act("run", "text | paste")),
    (f"bin/vibe run 'text {L} | paste'", act("run", "text | paste")),
    (f"bin/vibe run 'do discord.com draft text={L} | copy'", act("run", "do discord.com draft | copy")),
    ("bin/vibe run 'text a | frobnicate x | sh: tr a b'", act("run", "text | ? | sh:")),
    ("sleep 1; bin/vibe do a b", act("vibe", "do …")),
    ("bin/vibe run --dry x", None),
    ("bin/vibe run --from cli word-count hello there", act("run", "word-count, input of 11 characters")),
    ("bin/vibe do discord.com draft text=hello", act("do", "discord.com draft text=…")),
    ("bin/vibe do x act '{\"text\":\"secret\",\"n\":2}'", act("do", "x act {text, n}")),
    ("bin/vibe do x act secret", act("do", "x act …")),
    ("bin/vibe eval web:example.com document.title", act("eval", "web:example.com, 14 characters of code")),
    ("bin/vibe eval --main tab-3 'x'", act("eval", "tab-3, 1 character of code (the page's own world)")),
    ("bin/vibe bodge zz 'text a'", act("bodge", "save zz")),
    ("bin/vibe bodge -d zz", act("bodge", "delete zz")),
    ("bin/vibe bodge --revert zz", act("bodge", "revert zz")),
    ("bin/vibe bodge --keep zz", act("bodge", "keep zz")),
    ("bin/vibe bodge --log zz", None), ("bin/vibe bodge --check zz", None), ("bin/vibe bodge --json", None), ("bin/vibe bodge", None),
    ("bin/vibe open foot", act("open", "foot")),
    (f"bin/vibe open foot -e sh -c 'echo {L}'", act("open", "foot, 4 arguments")),
    ("bin/vibe focus youtube.com", act("focus", "youtube.com")),
    ("bin/vibe agent close 0xabc", act("agent", "close 0xabc")), ("bin/vibe agent", None),
    ("bin/vibe private add example.com", act("private", "add example.com")), ("bin/vibe private", None),
    ("bin/vibe event build done now", act("event", "build, 8 characters")),
    (f"bin/vibe shell vibe quote '{L}'", act("shell", "vibe quote, 1 argument")),
    ("bin/vibe plumb --do open https://a.test", act("plumb", "open a url of 14 characters")),
    (f"bin/vibe plumb --do copy '{L}'", act("plumb", "copy a text of 32 characters")),
    ("bin/vibe plumb https://a.test", None), ("bin/vibe plumb --why --do x y", None),
    ("bin/vibe snippet paste sig", act("snippet", "paste sig")), ("bin/vibe snippet paste sig -- Bob", act("snippet", "paste sig, query of 3 characters")),
    ("bin/vibe snippet add title=x n body", act("snippet", "add …")), ("bin/vibe snippet --json", None), ("bin/vibe snippet sig", None),
    ("bin/vibe quicklink gh vibe os", act("quicklink", "gh, 7 characters")), ("bin/vibe quicklink gh --print x", None), ("bin/vibe quicklink rm gh", act("quicklink", "rm gh")),
    (f"bin/vibe later add https://a.test/x?q=1 '{L}'", act("later", "add a page on a.test, with a title")), ("bin/vibe later rm 3", act("later", "rm 3")), ("bin/vibe later", None),
    ("bin/vibe macro start", act("macro", "start")), ("bin/vibe triggers", act("triggers", "the daemon")), ("bin/vibe triggers --status", None),
    ("bin/vibe ls", None), ("bin/vibe shot /tmp/x.png", None), ("bin/vibe key super+f9", None), ("bin/vibe activity", None),
    ("hyprctl clients -j", None), ("hyprctl -j activewindow", None),
    ("hyprctl dispatch 'hl.dsp.focus({ workspace = 2 })'", act("hyprctl", "dispatch hl.dsp.focus({ workspace = 2 })")),
    ("hyprctl --batch 'dispatch a; dispatch b'", act("hyprctl", "batch dispatch a; dispatch b")),
    ("qs -p shell ipc call launcher open x", act("qs", "launcher open, 1 argument")), ("qs -p shell ipc show", None),
    # Wrappers are peeled; a quoted ; or | is not an operator.
    (f"bin/vibe do discord.com draft text='{L}' 2>&1", act("do", "discord.com draft text=…")),
    (f"VIBEOS_X=1 bin/vibe do discord.com draft text='{L}'", act("do", "discord.com draft text=…")),
    (f"env FOO=1 bin/vibe do discord.com draft text='{L}'", act("do", "discord.com draft text=…")),
    (f"timeout 5 bin/vibe do discord.com draft text='{L}'", act("do", "discord.com draft text=…")),
    (f"python3 /home/a/vibeOS/bin/vibe do discord.com draft text='{L}' > /dev/null", act("do", "discord.com draft text=…")),
    ("bin/vibe do discord.com draft ';'", act("do", "discord.com draft …")),
    ("bin/vibe event note '|'", act("event", "note, 1 character")),
    (f"bin/vibe do discord.com draft text='{L}' && echo done", act("vibe", "do …")),
    (f"echo hi; hyprctl dispatch 'x {L}'", act("hyprctl", "dispatch …")),
    ("git status", None), ("echo 'unterminated", None), ("bin/vibe do x 'unterminated", act("vibe", "do …"))]:
    ok("act_of: " + cmd, A(cmd), want)
for cmd in [f"bin/vibe run --dry 'text {L} | paste'", f"bin/vibe plumb '{L}'", f"bin/vibe get '{L}'"]:
    ok("a read keeps no text: " + cmd[:40], "Sam" in agent.bash_row(cmd)[1], False)
ok("act_of: no secret anywhere", "secret" in json.dumps(A("bin/vibe do x act '{\"text\":\"secret\"}'")), False)

open(agent.FEED, "w").close()
st = types.SimpleNamespace(files=[], text="", ok=False, said="", shell_edits=set(), acts=set())
agent.on_message({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": "t1", "name": "Bash", "input": {"command": "bin/vibe focus youtube.com"}}]}}, st)
agent.on_message({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": "t1", "is_error": True, "content": "Exit code 4\nits window wasn't found"}]}}, st)
agent.on_message({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": "t2", "name": "Bash", "input": {"command": "bin/vibe ls"}}]}}, st)
agent.on_message({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": "t2", "content": [{"type": "text", "text": "* tab-1 ..."}]}]}}, st)
ev = [json.loads(l) for l in open(agent.FEED)]
ok("on_message: act, act-end (failed, code 4), then a read is a tool row",
   [(e["t"], e.get("cmd"), e.get("ok"), e.get("code"), e.get("verb")) for e in ev],
   [("act", "focus", None, None, None), ("act-end", None, False, 4, None), ("tool", None, None, None, "run")])
ok("on_message: the result's text is nowhere in the feed", "wasn't found" in open(agent.FEED).read(), False)
ok("exit code: none in the text", agent.exit_code([{"type": "text", "text": "permission denied"}]), None)

print("all passed" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
