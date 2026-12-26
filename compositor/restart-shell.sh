#!/bin/sh
# Start, or restart, the shell and the bus: at login (hyprland.lua) and as the
# way out when the shell is broken or stuck (a bad edit, a hung panel).
# Outside the QML on purpose, so nothing the agent edits can break it.
# Super+Ctrl+Shift+R. Undo a bad edit with the vibe HUD's Changes tab or git;
# this only restarts.
repo=$(cd "$(dirname "$0")/.." && pwd)
# The shell writes the activity log (shell/system/Activity.qml); end it cleanly.
log=${XDG_STATE_HOME:-$HOME/.local/state}/desk/activity.tsv
if pgrep -f "qs -p $repo/shell" >/dev/null && [ -f "$log" ]; then
  mode=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("wheelMode","normal"))' "$HOME/.config/vibeos/settings.json" 2>/dev/null || echo normal)
  printf '%s\tstop\t\t\t%s\t\t\n' "$(date +%Y-%m-%dT%H:%M:%S%z)" "$mode" >> "$log"
fi
pkill -f "qs -p $repo/shell" ; pkill -f "$repo/bus/vibeos-bus" ; pkill -f "$repo/bus/vibeos-mods" ; pkill -f "$repo/apps/vibeos-electron" ; pkill -f "$repo/apps/vibeos-native" ; pkill -f "$repo/apps/vibeos-tmux" ; pkill -f "$repo/apps/vim-engine.lua" ; pkill -f "$repo/apps/vibeos-keys" ; pkill -f "$repo/apps/vibeos-ime" ; pkill -f "$repo/bin/vibe triggers"
pkill -f "$repo/compositor/reload-watch.sh" ; pkill -f "inotifywait -mrq .* $repo/shell"
pkill -f "inotifywait -mq .* $repo/mods"
sleep 0.3
setsid "$repo/bus/vibeos-bus" serve >/dev/null 2>&1 &
# Mods for sites and apps (mods/: styles and scripts; waits for the bus), and the Electron
# side of them (apps/install-electron.sh opens the apps up).
setsid "$repo/bus/vibeos-mods" >/dev/null 2>&1 &
command -v node >/dev/null && setsid "$repo/apps/vibeos-electron" >/dev/null 2>&1 &
# Native apps (GTK, Qt) through the accessibility bus.
python3 -c "import gi; gi.require_version('Atspi', '2.0')" 2>/dev/null && setsid "$repo/apps/vibeos-native" >/dev/null 2>&1 &
# tmux sessions.
command -v tmux >/dev/null && setsid "$repo/apps/vibeos-tmux" >/dev/null 2>&1 &
# Vim for text fields: a headless Neovim that pages hand their keys to.
command -v nvim >/dev/null && setsid "$repo/apps/vibeos-vim" >/dev/null 2>&1 &
# The keyboard compositor/vim.lua presses keys with, for vim keys in native apps.
setsid "$repo/apps/vibeos-keys" >/dev/null 2>&1 &
# Bodges that run by themselves: at a time, when a file appears, an app opens... (plumb/triggers.py).
setsid "$repo/bin/vibe" triggers >/dev/null 2>&1 &
# The input method: text fields in native apps, for the vim engine (takes the place of fcitx5).
setsid "$repo/apps/vibeos-ime" >/dev/null 2>&1 &
# reload-watch.sh reloads the shell on every save (Quickshell's own watch
# misses some); with it running, turn Quickshell's off so a save reloads once.
if command -v inotifywait >/dev/null; then
  setsid "$repo/compositor/reload-watch.sh" >/dev/null 2>&1 &   # one instance (flock)
  VIBEOS_POLL_RELOAD=1 setsid env -u QT_LINUX_ACCESSIBILITY_ALWAYS_ON qs -p "$repo/shell" >/dev/null 2>&1 &
else
  setsid env -u QT_LINUX_ACCESSIBILITY_ALWAYS_ON qs -p "$repo/shell" >/dev/null 2>&1 &
fi
