#!/usr/bin/env bash
# Runs inside the container. Quickshell watches individual files, and on the
# Docker Desktop bind mount a host-side atomic save (write temp + rename, which
# is how most editors and agents save) leaves that watch on a dead inode.
# A recursive directory watch does see those saves, so watch here and ask
# Quickshell to reload over IPC. Events from one save are coalesced (20 ms).
#
# Two more bind-mount quirks handled here:
# - Directories made on the host are not picked up by `inotifywait -r`, so the
#   tree is re-listed every 2 s and the watch restarted when it changes.
# - A file the host replaces by unlink + create (git checkout, some editors)
#   reads as missing in the container for ~0.5 s after the event. Wait for
#   changed files to be readable, and retry once if the reload still fails.
# - After a failed reload, Quickshell sometimes ignores the next IPC reload
#   (its targets are gone). Then kill it; dev/session.sh restarts it cold.
log_since() { tail -n +"$1" /tmp/qs.log; }
# One reload attempt. Prints loaded | failed | ignored.
reload_once() {
  local before i; before=$(($(wc -l < /tmp/qs.log) + 1))
  qs -p /repo/shell ipc call dev reload >/dev/null 2>&1
  for i in $(seq 50); do   # up to 1 s for the outcome
    if log_since "$before" | grep -q "Configuration Loaded"; then echo loaded; return; fi
    if log_since "$before" | grep -q "Failed to load"; then echo failed; return; fi
    sleep 0.02
  done
  echo ignored
}
reload() {
  date +%s%3N > /tmp/qs-reload-at
  case $(reload_once) in
    loaded) ;;
    failed)  # maybe a stale read of a just-replaced file: once more
      sleep 0.5; [ "$(reload_once)" = ignored ] && qs kill -p /repo/shell >/dev/null 2>&1 ;;
    ignored) # after a failed reload the IPC target can be gone: cold restart
      qs kill -p /repo/shell >/dev/null 2>&1 ;;  # dev/session.sh starts it again
  esac
}
settle() {   # wait (up to 1 s) for each changed source file to be readable
  local f i
  for f in "$@"; do
    case "$f" in *.qml|*.js|*.json) ;; *) continue ;; esac
    for i in $(seq 50); do [ -s "$f" ] && break; sleep 0.02; done
  done
}
tree() { find /repo/shell -type d | sort | md5sum; }

fifo=/tmp/watch.fifo; rm -f "$fifo"; mkfifo "$fifo"
while :; do
  snap=$(tree)
  inotifywait -m -r -q -e close_write,moved_to,create,modify --format '%w%f' /repo/shell > "$fifo" &
  iw=$!
  (while read -r path; do
     changed=("$path")
     while read -r -t 0.02 path; do changed+=("$path"); done
     settle "${changed[@]}"
     reload
   done < "$fifo") &
  rd=$!
  while sleep 2; do [ "$(tree)" != "$snap" ] && break; done
  kill "$iw" "$rd" 2>/dev/null; wait "$iw" "$rd" 2>/dev/null
  reload
done
