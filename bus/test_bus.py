#!/usr/bin/env python3
"""End-to-end test of vibeos-bus and native-host. Needs only python3.

  python3 bus/test_bus.py

Starts a private bus in a temp XDG_RUNTIME_DIR, drives it through the
native host with browser-style framing, and checks replay, routing, gone and
the private list.
"""
import json, os, struct, subprocess, sys, tempfile, time, socket

HERE = os.path.dirname(os.path.abspath(__file__))
run = tempfile.mkdtemp()
env = dict(os.environ, XDG_RUNTIME_DIR=run, XDG_CONFIG_HOME=os.path.join(run, "config"))
os.makedirs(os.path.join(run, "config", "vibeos-private"))
open(os.path.join(run, "config", "vibeos-private", "hosts"), "w").write("secret.test\n")
sock = os.path.join(run, "vibeos", "bus.sock")

def frame(m):
    b = json.dumps(m).encode(); return struct.pack("=I", len(b)) + b

def read_frame(f):
    (n,) = struct.unpack("=I", f.read(4)); return json.loads(f.read(n))

def connect():
    s = socket.socket(socket.AF_UNIX); s.connect(sock); s.settimeout(2)
    return s, s.makefile("rb")

def line(f):
    """The next message that isn't the bus telling what is private."""
    while True:
        m = json.loads(f.readline())
        if m.get("type") != "private": return m

def framed(f):
    while True:
        m = read_frame(f)
        if m.get("type") != "private": return m

def check(cond, what):
    print(("ok   " if cond else "FAIL ") + what)
    if not cond: sys.exit(1)

bus = subprocess.Popen([sys.executable, os.path.join(HERE, "vibeos-bus"), "serve"], env=env, stderr=subprocess.DEVNULL)
try:
    for _ in range(50):
        if os.path.exists(sock): break
        time.sleep(0.05)
    view, view_in = connect()
    first = json.loads(view_in.readline())
    check(first["type"] == "private" and "secret.test" in first["hosts"], "a client is told the private list first")

    host = subprocess.Popen([sys.executable, os.path.join(HERE, "native-host")], env=env,
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    time.sleep(0.3)
    ann = {"v": 0, "type": "announce", "surface": "web:x.com", "kind": "chapter", "id": "t1",
           "actions": ["next"], "focused": True}
    rec = {"v": 0, "type": "record", "id": "t1", "kind": "chapter", "record": {"title": "Ch 1"}}
    host.stdin.write(frame(ann) + frame(rec)); host.stdin.flush()
    check(line(view_in) == ann, "announce from browser reaches a view")
    check(line(view_in) == rec, "record from browser reaches a view")

    late, late_in = connect()
    got = [line(late_in), line(late_in)]
    check(got == [ann, rec], "late client gets replay of announce + record")

    view.sendall(b'{"v":0,"type":"invoke","id":"t1","action":"next","args":{}}\n')
    check(framed(host.stdout)["type"] == "invoke", "invoke from a view reaches the browser, framed")
    check(line(late_in)["type"] == "invoke", "... and every other client")

    view.sendall(b"not json\n" + b'{"no":"type"}\n' + b'{"v":0,"type":"future-thing","id":"t1"}\n')
    check(line(late_in)["type"] == "future-thing", "junk dropped, unknown type passed through")

    # The private list: such a surface never shows, and can't be read or driven.
    hid = {"v": 0, "type": "announce", "surface": "web:pay.secret.test", "kind": "page", "id": "t2", "actions": []}
    host.stdin.write(frame(hid) + frame({"v": 0, "type": "record", "id": "t2", "kind": "page", "record": {"title": "Balance"}})
                     + frame({"v": 0, "type": "future-thing", "id": "t1", "n": 2})); host.stdin.flush()
    check(line(view_in).get("n") == 2, "a private surface's announce and record stop at the bus")
    line(late_in)
    for ref in ("t2", "web:secret.test", "secret.test"):
        view.sendall(json.dumps({"v": 0, "type": "eval", "id": ref, "code": "document.body.innerText", "req": ref}).encode() + b"\n")
        r = line(view_in)
        check(r["type"] == "eval-result" and r["ok"] is False and r["req"] == ref, f"eval on {ref} is refused, and answered")
    view.sendall(b'{"v":0,"type":"invoke","id":"t2","action":"text","req":"q"}\n' + b'{"v":0,"type":"future-thing","id":"t1","n":3}\n')
    check(line(view_in)["type"] == "result", "invoke on it is refused too")
    seen = []
    while not seen or seen[-1].get("n") != 3: seen.append(framed(host.stdout))
    check(not any(m["type"] in ("invoke", "eval") and m.get("req") for m in seen), "... and neither reached the browser")
    check(line(late_in).get("n") == 3, "... nor any other client")
    open(os.path.join(run, "config", "vibeos-private", "hosts"), "a").write("x.com\n")
    check(line(view_in) == {"v": 0, "type": "gone", "id": "t1"}, "a surface added to the list is gone within a second")
    line(late_in)
    fresh, fresh_in = connect()
    fresh.sendall(b'{"v":0,"type":"future-thing","id":"z","n":4}\n')
    check(line(view_in).get("n") == 4, "nothing private is replayed to a new client")

    host.stdin.close(); host.wait(timeout=2)
    check(line(view_in) == {"v": 0, "type": "gone", "id": "t2"}, "host exit -> gone")
finally:
    bus.terminate()
print("all passed")
