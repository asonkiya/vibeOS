#!/bin/sh
# Runs inside the container (via `dev/vibe measure`). Edit-to-visible latency:
# atomically swap Theme.qml between two accent colours, then screenshot in a
# loop until the pixels change. Reports per-run ms and grim's own cost.
. /tmp/env; export WAYLAND_DISPLAY SWAYSOCK
f=/repo/shell/Theme.qml; orig=$(cat "$f"); n=${1:-5}
now() { date +%s%3N; }
t0=$(now); grim /tmp/m.png; echo "grim alone: $(( $(now) - t0 )) ms"
for i in $(seq "$n"); do
  sleep 1.5; grim /tmp/m.png; base=$(md5sum < /tmp/m.png)
  if [ $((i % 2)) = 1 ]; then c='"#fab387"'; else c='"#89b4fa"'; fi
  printf '%s\n' "$orig" | while IFS= read -r l; do
    case "$l" in *"property color accent"*) echo "  readonly property color accent: $c";; *) printf '%s\n' "$l";; esac
  done > /repo/dev/.theme.tmp
  t0=$(now); mv /repo/dev/.theme.tmp "$f"
  while :; do grim /tmp/m.png; [ "$(md5sum < /tmp/m.png)" != "$base" ] && break; done
  t1=$(now); echo "run $i: $((t1 - t0)) ms (watcher fired +$(( $(cat /tmp/qs-reload-at) - t0 )) ms)"
done
printf '%s\n' "$orig" > "$f"
