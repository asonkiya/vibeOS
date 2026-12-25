#!/usr/bin/env python3
"""python3 plumb/test_plumb.py: the rules table says what things are."""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ["XDG_CONFIG_HOME"] = tempfile.mkdtemp()      # none of the owner's own rules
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
print("all passed")
