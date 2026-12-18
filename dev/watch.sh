#!/usr/bin/env bash
# Runs inside the container. Quickshell watches individual files, and on the
# Docker Desktop bind mount a host-side atomic save (write temp + rename, which
# is how most editors and agents save) leaves that watch on a dead inode.
# A recursive directory watch does see those saves, so watch here and ask
# Quickshell to reload over IPC. Events from one save are coalesced (20 ms).
inotifywait -m -r -q -e close_write,moved_to,create,modify --format '%w%f' /repo/shell |
while read -r _; do
  while read -r -t 0.02 _; do :; done
  date +%s%3N > /tmp/qs-reload-at
  qs -p /repo/shell ipc call dev reload >/dev/null 2>&1
done
