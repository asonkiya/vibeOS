#!/bin/bash
# Reload the shell or Hyprland after any save, whatever the editor does.
# Quickshell's own watcher misses some saves that replace the file (Claude
# Code, rsync, git, editors that write a temp file and rename it): measured in
# the VM, 2026-12-21. Hyprland can catch hyprland.lua mid-replace and keep a
# "cannot open" error. Started from hyprland.lua at login; one instance.
#
# Shell data files (*.json) aren't watched here: each has its own FileView and
# some are written by the shell itself (settings.json, dock.json), where a full
# reload would close the window being used.
repo=${VIBEOS_REPO:-$HOME/vibeOS}
log=${XDG_RUNTIME_DIR:-/tmp}/vibeos/reload.log
mkdir -p "$(dirname "$log")"
exec 9>"$(dirname "$log")/reload-watch.lock"
flock -n 9 || exit 0

# 9>&-: inotifywait mustn't hold the lock, or a leftover one blocks the next watcher.
inotifywait -mrq -e close_write,moved_to,create --format '%w%f' "$repo/shell" "$repo/compositor" 9>&- |
while read -r f; do
  shell=0 hypr=0
  # Coalesce a burst (git checkout, rsync) into one reload of each.
  while :; do
    case "$f" in
      */.*) ;;                                            # temp files
      "$repo"/shell/*.qml|"$repo"/shell/*.js) shell=1 ;;
      "$repo"/compositor/*.lua) hypr=1 ;;                 # hyprland.lua and what it loads (vim.lua, palette.lua)
    esac
    read -r -t 0.02 f || break
  done
  if [ $shell = 1 ]; then
    echo "$(date +%s%3N) shell" >> "$log"
    qs -p "$repo/shell" ipc call dev reload >/dev/null 2>&1
  fi
  if [ $hypr = 1 ]; then
    echo "$(date +%s%3N) hyprland" >> "$log"
    hyprctl dispatch 'hl.dsp.reload_config()' >/dev/null 2>&1
  fi
done
