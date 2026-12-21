#!/bin/sh
# fit-window.sh ADDRESS: a window that opens bigger than 62% x 74% of its
# screen (web apps ask for nearly all of it, sometimes more) is shrunk to that
# and centred, once, so sky stays visible around it. It is not a limit: resize
# or Super+Ctrl+F afterwards as you like. The shell calls this for each new
# window (shell/compositor/HyprlandBackend.qml).
addr="0x${1#0x}"
sleep 0.3     # apps settle on their own size just after they appear
python3 - "$addr" <<'PY'
import json, subprocess, sys
j = lambda *a: json.loads(subprocess.run(["hyprctl", "-j", *a], capture_output=True, text=True).stdout or "[]")
c = next((c for c in j("clients") if c["address"] == sys.argv[1]), None)
if not c or not c["floating"] or c.get("fullscreen"): sys.exit()
m = next((m for m in j("monitors") if m["id"] == c["monitor"]), None)
if not m: sys.exit()
mw, mh = m["width"] / m["scale"], m["height"] / m["scale"]
w, h = c["size"]
nw, nh = min(w, round(mw * .62)), min(h, round(mh * .74))
if (nw, nh) != (w, h):
    for d in (f'hl.dsp.window.resize({{ x = {nw}, y = {nh}, window = "address:{c["address"]}" }})',
              f'hl.dsp.window.center({{ window = "address:{c["address"]}" }})'):
        subprocess.run(["hyprctl", "dispatch", d], capture_output=True)
PY
