#!/usr/bin/env python3
"""Runs inside the VM (via `vm/vm check`). Is the vibeOS session healthy?

Prints one line per check (ok / WARN / FAIL) and exits 1 on any FAIL.
  --fresh    restart the shell and bus first, the way login starts them
  --reload   also time a save (atomic replace) through to a loaded reload
"""
import json, os, subprocess, sys, time

REPO = os.path.expanduser("~/vibeOS")
SHELL = REPO + "/shell"
RUNTIME = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
# Warnings seen on every healthy start; anything else is reported.
BENIGN = ["Failed to register with host portal", "was not previously tracked"]
IPC_TARGETS = ["dev", "health", "launcher", "wheel", "bus", "vibe", "switcher", "notifications", "control",
               "audio", "media", "system", "overview", "windows", "clipboard", "compositor", "activity", "appearance"]

fails = 0
def out(level, name, detail=""):
    global fails
    fails += level == "FAIL"
    print(f"{level:<4} {name}" + (f": {detail}" if detail else ""))

def run(*a, timeout=10):
    try:
        r = subprocess.run(a, capture_output=True, text=True, timeout=timeout)
        return r.stdout.strip()
    except Exception as e:
        return ""

def hypr(what):
    try: return json.loads(run("hyprctl", "-j", what))
    except Exception: return None

def qs(*a):
    return run("qs", "-p", SHELL, "ipc", "call", *a)

def procs():
    return run("ps", "-eo", "args")

def wait(pred, secs):
    end = time.time() + secs
    while time.time() < end:
        if pred(): return True
        time.sleep(0.1)
    return pred()

if "--fresh" in sys.argv:
    subprocess.Popen([REPO + "/compositor/restart-shell.sh"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(0.5)
    started = time.time()
    ok = wait(lambda: '"apps"' in qs("health", "state"), 15)
    out("ok" if ok else "FAIL", "fresh start", f"shell answering after {time.time() - started:.1f} s" if ok else "no answer in 15 s")
    time.sleep(1.5)   # let the app scan finish, as at login

# Compositor
ps = procs()
hl = [l for l in ps.splitlines() if l.startswith("Hyprland")]
if not hl: out("FAIL", "hyprland", "not running")
elif "--safe-mode" in hl[0]: out("FAIL", "hyprland", "in safe mode (it crashed): click Load config, then compositor/restart-shell.sh")
else: out("ok", "hyprland")
errs = run("hyprctl", "configerrors")
out("ok" if not errs else "FAIL", "hyprland config", errs.replace("\n", " | ")[:200])
so = os.path.expanduser("~/.local/share/vibeos/hyprbars.so")
if os.path.exists(so):
    out("ok" if "Plugin hyprbars" in run("hyprctl", "plugin", "list") else "FAIL", "title bars (hyprbars)")

# Processes
for name, pat in [("bus", REPO + "/bus/vibeos-bus"), ("shell", "qs -p " + SHELL), ("reload watcher", "reload-watch.sh"),
                  ("mods", REPO + "/bus/vibeos-mods"), ("electron mods", REPO + "/apps/vibeos-electron"), ("native apps", REPO + "/apps/vibeos-native"), ("tmux", REPO + "/apps/vibeos-tmux"), ("vim engine", REPO + "/apps/vim-engine.lua"), ("vim keyboard", REPO + "/apps/vibeos-keys"), ("input method", REPO + "/apps/vibeos-ime")]:
    out("ok" if pat in ps else "FAIL", name, "" if pat in ps else "not running")
if "owed " in ps or "/owed" in ps:
    out("FAIL", "omarchy wallpaper (owed)", "running, draws over ours: systemctl --user disable --now owed")

ext = "native-host chrome-extension://ifmglamlhbcdjjcciaonapoamcdbbkeh/" in ps
chrome = "/opt/google/chrome/chrome" in ps
if chrome: out("ok" if ext else "WARN", "browser extension", "connected" if ext else "Chrome is running but the vibeOS extension isn't on the bus")

# Layers
layers = []
for mon in (hypr("layers") or {}).values():
    for ls in mon["levels"].values(): layers += [l["namespace"] for l in ls]
for ns in ["vibeos-wallpaper", "vibeos-bar", "vibeos-dock"]:
    out("ok" if ns in layers else "FAIL", f"layer {ns}")
foreign = [n for n in layers if not n.startswith("vibeos-") and n not in ("", "hyprpicker")]
if foreign: out("WARN", "other layers", " ".join(sorted(set(foreign))))

# Shell's own view
try: h = json.loads(qs("health", "state"))
except Exception: h = None
if h is None:
    out("FAIL", "shell health", "no answer on IPC")
else:
    out("ok" if h.get("apps", 0) > 0 else "FAIL", "app list", f"{h.get('apps')} apps")
    if h.get("dockEnabled"):
        pinned = 0
        for f in [os.path.expanduser("~/.config/vibeos/dock.json"), SHELL + "/layouts/dock.json"]:
            try: pinned = len(json.load(open(f)).get("pinned", [])); break
            except Exception: pass
        n = h.get("dockItems", 0)
        out("ok" if n > 0 or pinned == 0 else "FAIL", "dock", f"{n} items ({pinned} pinned)")
targets = run("qs", "-p", SHELL, "ipc", "show")
missing = [t for t in IPC_TARGETS if f"target {t}\n" not in targets + "\n"]
out("ok" if not missing else "FAIL", "IPC targets", "missing " + " ".join(missing) if missing else f"{len(IPC_TARGETS)} answer")

# Warnings since the last (re)load
log = run("qs", "-p", SHELL, "log").splitlines()
start = max([i for i, l in enumerate(log) if "Configuration Loaded" in l or "Launching config" in l] or [0])
warns = [l for l in log[start:] if ("WARN" in l or "ERROR" in l) and not any(b in l for b in BENIGN)]
out("ok" if not warns else "WARN", "shell log", f"{len(warns)} warnings: " + " | ".join(sorted(set(w.strip()[:120] for w in warns))[:3]) if warns else "clean")

# A save, through to a loaded reload
if "--reload" in sys.argv:
    f = SHELL + "/Theme.qml"
    orig = open(f).read()
    n0 = len([l for l in run("qs", "-p", SHELL, "log").splitlines() if "Configuration Loaded" in l])
    tmp = SHELL + "/.Theme.check.tmp"
    open(tmp, "w").write(orig + "// check\n")
    t0 = time.time(); os.replace(tmp, f)
    ok = wait(lambda: len([l for l in run("qs", "-p", SHELL, "log").splitlines() if "Configuration Loaded" in l]) > n0, 5)
    dt = time.time() - t0
    open(tmp, "w").write(orig); os.replace(tmp, f)
    wait(lambda: len([l for l in run("qs", "-p", SHELL, "log").splitlines() if "Configuration Loaded" in l]) > n0 + 1, 5)
    out("ok" if ok else "FAIL", "save -> reload", f"loaded {dt * 1000:.0f} ms after an atomic save" if ok else "no reload within 5 s")

print("PASS" if not fails else f"FAIL ({fails})")
sys.exit(1 if fails else 0)
