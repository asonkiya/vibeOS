#!/bin/sh
# Wire this repo into a Linux session (the VM). Untested until the VM exists.
#   ./install.sh            check versions, link configs (backs up what it replaces)
#   EXTENSION_ID=abc... ./install.sh   allow another browser extension on the bus (default: browser/extension)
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
command -v inotifywait >/dev/null || say "WARNING: inotifywait missing (inotify-tools): saves Quickshell misses won't reload the shell"

# Compositor: symlink the repo config (Hyprland's auto-reload follows
# symlinks, so edits in the repo apply on save) and record where the repo is.
mkdir -p "$HOME/.config/hypr"
backup "$HOME/.config/hypr/hyprland.lua"
ln -sfn "$REPO/compositor/hyprland.lua" "$HOME/.config/hypr/hyprland.lua"
printf '%s\n' "$REPO" > "$HOME/.config/hypr/vibeos-repo"
say "linked Hyprland config -> $REPO/compositor/hyprland.lua"
Hyprland --verify-config >/dev/null 2>&1 && say "Hyprland config verifies" || say "WARNING: Hyprland --verify-config failed; run it to see why"

# GTK apps: window buttons on the left, styled as traffic lights.
mkdir -p "$HOME/.config/gtk-4.0"
backup "$HOME/.config/gtk-4.0/gtk.css"
ln -sfn "$REPO/compositor/gtk.css" "$HOME/.config/gtk-4.0/gtk.css"
command -v gsettings >/dev/null && gsettings set org.gnome.desktop.wm.preferences button-layout "close,minimize,maximize:"
# Omarchy's wallpaper engine (owed) runs as a user service and draws over
# vibeOS's wallpaper (shell/layouts/Wallpaper.qml).
systemctl --user disable --now owed.service 2>/dev/null || true
# Omarchy's input method (fcitx5: emoji, compose, Chinese/Japanese/Korean input)
# holds the one input-method slot; apps/vibeos-ime needs it to edit native
# apps' text fields with the vim engine. The owner's choice, 2026-12-22.
# Back: systemctl --user enable --now omarchy-fcitx5.service (and stop vibeos-ime).
systemctl --user disable --now omarchy-fcitx5.service 2>/dev/null || true
say "linked GTK 4 style -> $REPO/compositor/gtk.css"

# Terminals and VS Code in the palette (they follow day and night).
"$REPO/compositor/install-terminal-colors.sh"
[ -d "$HOME/.config/Code" ] && "$REPO/apps/install-vscode-colors.sh"

# Browser bridge (native messaging) for Chromium-family browsers. The vibeOS
# extension (browser/extension) has a fixed ID (the key in its manifest);
# EXTENSION_ID allows another one instead.
EXTENSION_ID=${EXTENSION_ID:-ifmglamlhbcdjjcciaonapoamcdbbkeh}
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
say "browser extension: run browser/install-extension.sh once (sudo: a Chrome policy, like Omarchy's own)"

# Electron apps: a debugging port each, so styles/app/<id>.css applies live.
"$REPO/apps/install-electron.sh"

say "done. Log out and back in, or: hyprctl reload"
