#!/bin/sh
# Start, or restart, the shell and the bus: at login (hyprland.lua) and as the
# way out when the shell is broken or stuck (a bad edit, a hung panel).
# Outside the QML on purpose, so nothing the agent edits can break it.
# Super+Ctrl+Shift+R. Undo a bad edit with the vibe HUD's Changes tab or git;
# this only restarts.
repo=$(cd "$(dirname "$0")/.." && pwd)
pkill -f "qs -p $repo/shell" ; pkill -f "$repo/bus/vibeos-bus" ; pkill -f "$repo/browser/vibeos-styles"
pkill -f "$repo/compositor/reload-watch.sh" ; pkill -f "inotifywait -mrq .* $repo/shell"
pkill -f "inotifywait -mq .* $repo/browser/styles"
sleep 0.3
setsid "$repo/bus/vibeos-bus" serve >/dev/null 2>&1 &
# Site styles for the browser extension (browser/styles/*.css; waits for the bus).
setsid "$repo/browser/vibeos-styles" >/dev/null 2>&1 &
# reload-watch.sh reloads the shell on every save (Quickshell's own watch
# misses some); with it running, turn Quickshell's off so a save reloads once.
if command -v inotifywait >/dev/null; then
  setsid "$repo/compositor/reload-watch.sh" >/dev/null 2>&1 &   # one instance (flock)
  VIBEOS_POLL_RELOAD=1 setsid qs -p "$repo/shell" >/dev/null 2>&1 &
else
  setsid qs -p "$repo/shell" >/dev/null 2>&1 &
fi
