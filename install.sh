#!/bin/sh
# Wire this repo into a Linux session (the VM). Untested until the VM exists.
#   ./install.sh            check versions, link configs (backs up what it replaces)
#   EXTENSION_ID=abc... ./install.sh   also allow that browser extension on the bus
# Undo: restore the *.pre-vibeos files it reports, or roll back the VM snapshot.
set -e
REPO=$(cd "$(dirname "$0")" && pwd)
say() { printf '%s\n' "$*"; }
backup() { if [ -e "$1" ] && [ ! -L "$1" ]; then mv "$1" "$1.pre-vibeos"; say "backed up $1 -> $1.pre-vibeos"; fi; }

# Versions this repo is written against.
hv=$(Hyprland --version 2>/dev/null | head -1 | awk '{print $2}')
qv=$(qs --version 2>/dev/null | awk '{print $2}')
case "$hv" in 0.57.*) say "Hyprland $hv ok" ;; *) say "WARNING: Hyprland '$hv', config written for 0.57.x" ;; esac
case "$qv" in 0.3.*) say "Quickshell $qv ok" ;; *) say "WARNING: Quickshell '$qv', shell written for 0.3.x" ;; esac
command -v python3 >/dev/null || { say "python3 is needed for the bus"; exit 1; }

# Compositor: a stub that points at the repo, so edits land in git.
mkdir -p "$HOME/.config/hypr"
backup "$HOME/.config/hypr/hyprland.lua"
cat > "$HOME/.config/hypr/hyprland.lua" <<LUA
-- Written by vibeOS install.sh. The config lives in the repo.
VIBEOS_REPO = "$REPO"
dofile(VIBEOS_REPO .. "/compositor/hyprland.lua")
LUA
say "linked Hyprland config -> $REPO/compositor/hyprland.lua"
Hyprland --verify-config >/dev/null 2>&1 && say "Hyprland config verifies" || say "WARNING: Hyprland --verify-config failed; run it to see why"

# Browser bridge (native messaging) for Chromium-family browsers.
if [ -n "$EXTENSION_ID" ]; then
  for d in google-chrome chromium BraveSoftware/Brave-Browser; do
    [ -d "$HOME/.config/$d" ] || continue
    mkdir -p "$HOME/.config/$d/NativeMessagingHosts"
    sed -e "s|/ABSOLUTE/PATH/TO/vibeOS|$REPO|" -e "s|EXTENSION_ID|$EXTENSION_ID|" \
      "$REPO/bus/com.vibeos.bus.json" > "$HOME/.config/$d/NativeMessagingHosts/com.vibeos.bus.json"
    say "native messaging host installed for $d"
  done
else
  say "skipped browser bridge (set EXTENSION_ID to install it)"
fi

say "done. Log out and back in, or: hyprctl dispatch 'hl.dsp.reload_config()'"
