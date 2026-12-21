#!/bin/sh
# Build the hyprbars plugin (window title bars) for the running Hyprland and
# put it where compositor/hyprland.lua looks: ~/.local/share/vibeos/hyprbars.so.
# hyprpm isn't shipped on Omarchy ARM, so this does its job by hand: check out
# the hyprland-plugins commit pinned for this Hyprland version, build, copy.
set -e
v=$(Hyprland --version | head -1 | awk '{print $2}')
src=${SRC:-$HOME/src/hyprland-plugins}
[ -d "$src" ] || git clone https://github.com/hyprwm/hyprland-plugins "$src"
git -C "$src" fetch -q origin
# hyprpm.toml lines look like: ["<hyprland commit>", "<plugins commit>"], # 0.57.2
pin=$(git -C "$src" show origin/HEAD:hyprpm.toml | grep "# $v\$" | grep -oE '[0-9a-f]{40}' | tail -1)
[ -n "$pin" ] || { echo "no hyprland-plugins pin for Hyprland $v" >&2; exit 1; }
git -C "$src" checkout -q "$pin"
make -C "$src/hyprbars" -j"$(nproc)"
mkdir -p "$HOME/.local/share/vibeos"
cp "$src/hyprbars/hyprbars.so" "$HOME/.local/share/vibeos/hyprbars.so"
# Load over IPC, then reload so hyprland.lua configures it (see the hyprbars
# block there: loading from the config itself hung Hyprland).
hyprctl plugin list | grep -q "Plugin hyprbars" || hyprctl plugin load "$HOME/.local/share/vibeos/hyprbars.so"
hyprctl dispatch 'hl.dsp.reload_config()' >/dev/null 2>&1 || true
echo "hyprbars built for Hyprland $v (plugins $pin) and loaded"
