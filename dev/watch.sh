#!/usr/bin/env bash
# Runs inside the container. Quickshell watches individual files, and on the
# Docker Desktop bind mount a host-side atomic save (write temp + rename, which
# is how most editors and agents save) leaves that watch on a dead inode.
# A recursive directory watch does see those saves, so watch here and ask
# Quickshell to reload over IPC. Events from one save are coalesced (20 ms).
# Directories made on the host are not picked up by `inotifywait -r`, so the
# tree is re-listed every 2 s and the watch restarted when it changes.
reload() {
  date +%s%3N > /tmp/qs-reload-at
  qs -p /repo/shell ipc call dev reload >/dev/null 2>&1
}
tree() { find /repo/shell -type d | sort | md5sum; }

fifo=/tmp/watch.fifo; rm -f "$fifo"; mkfifo "$fifo"
while :; do
  snap=$(tree)
  inotifywait -m -r -q -e close_write,moved_to,create,modify --format '%w%f' /repo/shell > "$fifo" &
  iw=$!
  (while read -r _; do
     while read -r -t 0.02 _; do :; done
     reload
   done < "$fifo") &
  rd=$!
  while sleep 2; do [ "$(tree)" != "$snap" ] && break; done
  kill "$iw" "$rd" 2>/dev/null; wait "$iw" "$rd" 2>/dev/null
  reload
done
