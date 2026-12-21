#!/usr/bin/env python3
"""Open every installed Electron app to vibeOS's live restyling.

Finds the Electron apps among the desktop files and writes an override for
each in ~/.local/share/applications that starts it with
--remote-debugging-port=<port> (fixed per app, 9400-9799, from its desktop id)
and records that port as X-VibeOS-Port. apps/vibeos-electron connects there and
applies styles/app/<desktop id>.css live. Launches from the dock, Spotlight or
the wheel use the override; an app already running picks it up next start.

The port is reachable by any process on this machine (127.0.0.1), and whoever
connects controls the app: fine for a one-user VM, worth knowing.

  apps/install-electron.sh           write overrides (idempotent)
  apps/install-electron.sh --list    show what it found
  apps/install-electron.sh --remove  delete the overrides it wrote
"""
import configparser, glob, os, re, shutil, sys, zlib

USER = os.path.expanduser("~/.local/share/applications")
SYSTEM = ["/usr/share/applications", "/usr/local/share/applications"]
MARK = "X-VibeOS-Port"
# Apps that refuse to start with a debugging switch.
SKIP = {"com.anthropic.Claude": "refuses to start with a debugging switch"}

def port_for(app_id):
    return 9400 + zlib.crc32(app_id.encode()) % 400

def exec_binary(exec_line):
    for tok in exec_line.split():
        if tok == "env" or "=" in tok: continue
        return shutil.which(tok) or tok
    return None

def is_electron(binary):
    if not binary or not os.path.exists(binary): return False
    real = os.path.realpath(binary)
    paths = [real]
    try:
        head = open(real, "rb").read(2)
        if head == b"#!":
            paths += re.findall(r"(/[\w./+-]+)", open(real, errors="ignore").read())
    except OSError:
        pass
    for p in paths:
        d = os.path.dirname(p)
        for res in (os.path.join(d, "resources"), os.path.join(d, "..", "resources")):
            if glob.glob(os.path.join(res, "*.asar")) or os.path.isdir(os.path.join(res, "app")):
                return True
    return False

def entries():
    seen = {}
    for d in SYSTEM:   # system files; a user override of the same id wins below
        for f in glob.glob(os.path.join(d, "*.desktop")):
            seen[os.path.basename(f)[:-8]] = f
    for f in glob.glob(os.path.join(USER, "*.desktop")):
        seen[os.path.basename(f)[:-8]] = f
    return seen

def read_exec(path):
    for line in open(path, errors="ignore"):
        if line.startswith("Exec="): return line[5:].strip()
    return ""

def with_port(text, port):
    def fix(m):
        toks = m.group(1).split()
        if any(t.startswith("--remote-debugging-port") for t in toks): return m.group(0)
        i = next(i for i, t in enumerate(toks) if t != "env" and "=" not in t)
        return "Exec=" + " ".join(toks[:i + 1] + [f"--remote-debugging-port={port}"] + toks[i + 1:])
    text = re.sub(r"^Exec=(.*)$", fix, text, flags=re.M)
    if MARK not in text:
        text = text.replace("[Desktop Entry]\n", f"[Desktop Entry]\n{MARK}={port}\n", 1)
    return text

def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    os.makedirs(USER, exist_ok=True)
    for app_id, path in sorted(entries().items()):
        text = open(path, errors="ignore").read()
        ours = MARK in text
        if mode == "--remove":
            if ours and path.startswith(USER):
                os.remove(path); print(f"removed {app_id}")
            continue
        # Hidden entries (URL handlers such as VS Code's) start the same app.
        if not ours and re.search(r"^NoDisplay=true", text, re.M): continue
        if not ours and not is_electron(exec_binary(read_exec(path))): continue
        if app_id in SKIP:
            print(f"skip   {app_id}: {SKIP[app_id]}"); continue
        port = port_for(app_id)
        if mode == "--list":
            print(f"{app_id:<32} port {port}  {'override' if ours else 'not yet'}"); continue
        out = os.path.join(USER, app_id + ".desktop")
        new = with_port(text, port)
        if not os.path.exists(out) or open(out, errors="ignore").read() != new:
            open(out, "w").write(new)
            print(f"wrote  {app_id} (port {port})")
        else:
            print(f"ok     {app_id} (port {port})")

if __name__ == "__main__":
    main()
