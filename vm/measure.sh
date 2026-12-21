#!/bin/bash
# Runs inside the VM (via `vm/vm measure [n]`). Edit-to-visible latency on
# real Hyprland: atomically save shell/Theme.qml with a different menu-bar
# opacity, then screenshot the bar in a loop until its pixels change.
# The dev-box version is dev/measure.sh.
f=~/vibeOS/shell/Theme.qml; orig=$(cat "$f"); n=${1:-5}
shot() { grim -g "0,0 400x20" -t ppm - | md5sum; }
now() { date +%s%3N; }
t0=$(now); shot >/dev/null; echo "screenshot alone: $(( $(now) - t0 )) ms"
total=0
for i in $(seq "$n"); do
  sleep 1.5; base=$(shot)
  if [ $((i % 2)) = 1 ]; then a=0.95; else a=0.15; fi
  printf '%s\n' "$orig" | sed "s/Config.look === \"mac\" ? 0.55 : 0.72/Config.look === \"mac\" ? $a : 0.72/" > ~/vibeOS/shell/.Theme.measure
  t0=$(now); mv ~/vibeOS/shell/.Theme.measure "$f"
  while [ "$(shot)" = "$base" ]; do [ $(( $(now) - t0 )) -gt 5000 ] && { echo "run $i: no change in 5 s"; break; }; done
  dt=$(( $(now) - t0 )); total=$((total + dt)); echo "run $i: $dt ms"
done
printf '%s\n' "$orig" > ~/vibeOS/shell/.Theme.measure && mv ~/vibeOS/shell/.Theme.measure "$f"
echo "mean: $((total / n)) ms"
