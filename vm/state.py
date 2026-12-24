#!/usr/bin/env python3
"""Run in the VM's session (vm/vm state): what's on screen, as text."""
import json, os, subprocess

SHELL = os.path.expanduser("~/vibeOS/shell")

def j(*a):
    try:
        return json.loads(subprocess.run(["hyprctl", *a, "-j"], capture_output=True, text=True).stdout)
    except Exception:
        return None

def qs(*a):
    r = subprocess.run(["qs", "-p", SHELL, "ipc", "call", *a], capture_output=True, text=True)
    return (r.stdout or r.stderr).strip()

# Titles of private windows stay out of what a model reads (bin/vibe knows which).
import importlib.util
from importlib.machinery import SourceFileLoader
spec = importlib.util.spec_from_loader("vibe", SourceFileLoader("vibe", os.path.expanduser("~/vibeOS/bin/vibe")))
vibe = importlib.util.module_from_spec(spec); spec.loader.exec_module(vibe)
clients = j("clients") or []
hide = {c["address"] for c in vibe.private_windows(clients)}
title = lambda c: "(private)" if c.get("address") in hide else (c.get("title") or "")[:60]

aw = j("activewindow") or {}
print("focused:", aw.get("class"), "|", title(aw), "| ws", (aw.get("workspace") or {}).get("name"))
wss = sorted(j("workspaces") or [], key=lambda w: w.get("id", 1 << 30))  # special workspaces have no id (0.57.2)
print("workspaces:", " ".join(f"{w['name']}({w['windows']})" for w in wss))
for c in clients:
    kind = "float" if c["floating"] else "tile "
    print(f"  win {c['address']} {c['class']:<18} ws={c['workspace']['name']:<5} {kind} at={c['at']} size={c['size']} {title(c)[:40]!r}")
layers = []
for mon in (j("layers") or {}).values():
    for lvl, ls in mon["levels"].items():
        layers += [f"{l['namespace']}@{lvl}" for l in ls]
print("layers:", " ".join(layers))
errs = subprocess.run(["hyprctl", "configerrors"], capture_output=True, text=True).stdout.strip()
print("hyprland config errors:", errs or "none")
print("vibe:", qs("vibe", "state"))
print("wheel:", qs("wheel", "state"), "| launcher open:", qs("launcher", "isOpen"))
log = subprocess.run(["qs", "log", "-p", SHELL], capture_output=True, text=True).stdout.splitlines()
marks = [i for i, l in enumerate(log) if "Configuration Loaded" in l or "Reloading" in l]
issues = [l for l in log[(marks[-1] if marks else 0):] if "WARN" in l or "ERROR" in l]
uniq = list(dict.fromkeys(issues))
print(f"shell warnings since last reload: {len(issues)} ({len(uniq)} distinct)")
for l in uniq[-12:]:
    print("  ", l.replace("\x1b", "")[:200])
