#!/bin/sh
# Runs inside the container: headless Sway, then Quickshell on /repo/shell.
# Logs: /tmp/sway.log, /tmp/qs.log
set -e
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
sway -c /repo/dev/sway.conf --unsupported-gpu >/tmp/sway.log 2>&1 &
for _ in $(seq 50); do
  WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -m1 '^wayland-[0-9]*$' || true)
  [ -n "$WAYLAND_DISPLAY" ] && break; sleep 0.1
done
export WAYLAND_DISPLAY SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock)
printf 'WAYLAND_DISPLAY=%s\nSWAYSOCK=%s\n' "$WAYLAND_DISPLAY" "$SWAYSOCK" > /tmp/env
# A few workspaces so the bar has something to show.
swaymsg -q 'workspace 1; exec foot; workspace 3; exec foot; workspace 2; exec foot'
python3 /repo/bus/vibeos-bus serve >/tmp/bus.log 2>&1 &
bash /repo/dev/watch.sh &
# qs exits if the first load fails (a later failed reload keeps the old shell).
# Restart it so a broken first load is fixed by the next save, not a container restart.
while :; do
  VIBEOS_POLL_RELOAD=1 qs -p /repo/shell >>/tmp/qs.log 2>&1
  echo "--- qs exited $?, restarting" >>/tmp/qs.log; sleep 0.2
done
