#!/usr/bin/env python3
"""End-to-end test of vibeos-bus and native-host. Needs only python3.

  python3 bus/test_bus.py

Starts a private bus in a temp XDG_RUNTIME_DIR, drives it through the
native host with browser-style framing, and checks replay, routing and gone.
"""
import json, os, struct, subprocess, sys, tempfile, time, socket

HERE = os.path.dirname(os.path.abspath(__file__))
run = tempfile.mkdtemp()
env = dict(os.environ, XDG_RUNTIME_DIR=run)
sock = os.path.join(run, "vibeos", "bus.sock")

def frame(m):
    b = json.dumps(m).encode(); return struct.pack("=I", len(b)) + b

def read_frame(f):
    (n,) = struct.unpack("=I", f.read(4)); return json.loads(f.read(n))

def connect():
    s = socket.socket(socket.AF_UNIX); s.connect(sock); s.settimeout(2)
    return s, s.makefile("rb")

def check(cond, what):
    print(("ok   " if cond else "FAIL ") + what)
    if not cond: sys.exit(1)

bus = subprocess.Popen([sys.executable, os.path.join(HERE, "vibeos-bus"), "serve"], env=env, stderr=subprocess.DEVNULL)
try:
    for _ in range(50):
        if os.path.exists(sock): break
        time.sleep(0.05)
    view, view_in = connect()

    host = subprocess.Popen([sys.executable, os.path.join(HERE, "native-host")], env=env,
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    time.sleep(0.3)
    ann = {"v": 0, "type": "announce", "surface": "web:x.com", "kind": "chapter", "id": "t1",
           "actions": ["next"], "focused": True}
    rec = {"v": 0, "type": "record", "id": "t1", "kind": "chapter", "record": {"title": "Ch 1"}}
    host.stdin.write(frame(ann) + frame(rec)); host.stdin.flush()
    check(json.loads(view_in.readline()) == ann, "announce from browser reaches a view")
    check(json.loads(view_in.readline()) == rec, "record from browser reaches a view")

    late, late_in = connect()
    got = [json.loads(late_in.readline()), json.loads(late_in.readline())]
    check(got == [ann, rec], "late client gets replay of announce + record")

    view.sendall(b'{"v":0,"type":"invoke","id":"t1","action":"next","args":{}}\n')
    check(read_frame(host.stdout)["type"] == "invoke", "invoke from a view reaches the browser, framed")
    check(json.loads(late_in.readline())["type"] == "invoke", "... and every other client")

    view.sendall(b"not json\n" + b'{"no":"type"}\n' + b'{"v":0,"type":"future-thing","id":"t1"}\n')
    check(json.loads(late_in.readline())["type"] == "future-thing", "junk dropped, unknown type passed through")

    host.stdin.close(); host.wait(timeout=2)
    check(json.loads(view_in.readline()) == {"v": 0, "type": "gone", "id": "t1"}, "host exit -> gone")
finally:
    bus.terminate()
print("all passed")
