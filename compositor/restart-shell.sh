#!/bin/sh
# The way out when the shell is broken or stuck (a bad edit, a hung panel):
# restart Quickshell and the bus. Outside the QML on purpose, so nothing the
# agent edits can break it. Super+Ctrl+Shift+R. Undo a bad edit with the vibe
# HUD's Changes tab or git; this only restarts.
repo=$(cd "$(dirname "$0")/.." && pwd)
pkill -f "qs -p $repo/shell" ; pkill -f "$repo/bus/vibeos-bus"
sleep 0.3
setsid "$repo/bus/vibeos-bus" serve >/dev/null 2>&1 &
setsid qs -p "$repo/shell" >/dev/null 2>&1 &
