#!/usr/bin/env python3
"""python3 plumb/test_plumb.py: the rules table says what things are."""
import json, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
# None of the owner's own rules, files or runtime.
os.environ["XDG_CONFIG_HOME"], os.environ["XDG_RUNTIME_DIR"], os.environ["HOME"] = tempfile.mkdtemp(), tempfile.mkdtemp(), tempfile.mkdtemp()
import plumb

d = tempfile.mkdtemp()
os.makedirs(os.path.join(d, "src"))
open(os.path.join(d, "src", "main.py"), "w").write("x\n")
subprocess.run("git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm one", shell=True, cwd=d)
sha = subprocess.run(["git", "-C", d, "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()

def check(text, kind, cwd=None, **fields):
    t = plumb.classify(text, cwd)
    ok = bool(t) and t["kind"] == kind and all(t["fields"].get(k) == v for k, v in fields.items()) and bool(plumb.verbs(t))
    print(("ok   " if ok else "FAIL ") + f"{text[:60]!r} is a {kind}" + ("" if ok else f" (got {str(t)[:200]})"))
    if not ok: sys.exit(1)
    return t

check("https://example.com/a?b=1", "url", url="https://example.com/a?b=1")
check("github.com/asonkiya/vibeOS", "url", url="https://github.com/asonkiya/vibeOS")
check("  someone@example.org ", "email", email="someone@example.org")
check("asonkiya/vibeOS#12", "issue", url="https://github.com/asonkiya/vibeOS/issues/12")
t = check("src/main.py:1:4:", "file", cwd=d, line="1", name="main.py")
assert [v["id"] for v in plumb.verbs(t)][0] == "edit", "a file with a line is edited there first"
t = check("src/main.py", "file", cwd=d)
assert [v["id"] for v in plumb.verbs(t)][0] == "open", "... and without one it is opened"
check(os.path.join(d, "src"), "folder")
check(sha, "commit", cwd=d)
check(sha, "word" if sha.isalpha() else "text")            # no repository: not a commit
check("#fa0", "color", rgb="rgb(255, 170, 0)")
check("serendipity", "word")
check("two words\nand a line", "text")
check("main.py", "word" if False else "text")              # not a file anywhere we can see
check("x" * 30000, "text")
assert plumb.classify("   ") is None
assert plumb.do(plumb.classify("hello"), "nope")           # an unknown verb says so

# --why: plumb.explain says which rule took it and why the others didn't.
def need(what, cond):
    print(("ok   " if cond else "FAIL ") + what)
    if not cond: sys.exit(1)
e = plumb.explain("https://example.com/a")
need("explain: a url is rule 1, the rest not tried", e["kind"] == "url" and e["rule"] == 1 and all(r["verdict"] == "not tried" for r in e["rules"][1:]))
e = plumb.explain("src/main.py:1", d)
need("explain: rules 1-4 don't match, 5 takes a file", [r["verdict"] for r in e["rules"][:5]] == ["failed"] * 4 + ["matched"]
     and all("doesn't match" in r["why"] for r in e["rules"][:4]) and os.path.isabs(e["fields"]["path"]))
e = plumb.explain("main.py")
need("explain: a bare file with no folder says why", any(w in e["rules"][4]["why"] for w in ("no folder to look in", "no such file")))
v = {x["id"]: x for x in plumb.explain("src/main.py", d)["verbs"]}
need("explain: edit needs a line number", v["edit"]["offered"] is False and "needs a line number" in v["edit"]["why"])
own = os.path.join(os.environ["XDG_CONFIG_HOME"], "vibeos", "plumb.json")
os.makedirs(os.path.dirname(own), exist_ok=True)
def mine(x): open(own, "w").write(x if isinstance(x, str) else json.dumps(x))
mine({"kinds": [{"kind": "ticket", "match": "T-(?P<n>\\d+)"}, {"kind": "nomatch"}, {"kind": "paren", "match": "("}, 5],
      "verbs": {"ticket": [{"id": "open", "label": "Open T-{n}", "run": ["true"]}], "url": [{"id": "open", "label": "Mine", "run": ["true"]}]}})
e = plumb.explain("T-12")
need("explain: an own kind is rule 1, from yours", e["kind"] == "ticket" and e["rule"] == 1 and e["rules"][0]["from"] == "yours")
need("a rule without match, one that doesn't compile, one not an object: classify still works",
     plumb.classify("https://example.com")["kind"] == "url" and plumb.classify("hello")["kind"] == "word")
whys = [r["why"] for r in plumb.explain("hello")["rules"][1:4]]
need("explain: says they are broken", "broken rule" in whys[0] and "doesn't compile" in whys[1] and "broken rule" in whys[2])
v = plumb.explain("https://example.com")["verbs"]
need("explain: our open is replaced by yours", v[0]["from"] == "yours" and any(x["id"] == "open" and x.get("why") == "replaced by yours" for x in v))
for bad, want in (("{nope", "broken"), ("[1, 2]", "not an object")):
    mine(bad)
    e = plumb.explain("https://example.com")
    need(f"a plumb.json that is {want}: said, and classify works", e["files"][0]["state"].startswith(want) and plumb.classify("https://example.com")["kind"] == "url")
os.remove(own)
need("explain: 30000 characters is long", plumb.explain("x" * 30000)["long"] is True)
r = subprocess.run([sys.executable, os.path.join(plumb.REPO, "bin", "vibe"), "plumb", "--why", "--json", "https://example.com/a"], capture_output=True, text=True)
need("vibe plumb --why --json: exit 0 and JSON", r.returncode == 0 and json.loads(r.stdout)["kind"] == "url")
print("all passed")
