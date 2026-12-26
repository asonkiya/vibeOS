#!/bin/sh
# pipe.mark_copy without Python's start-up, for the clipboard history's paste (it runs before
# wl-copy, so the paste waits on it): the same "SECONDS MARK" line in the same file, MARK the
# first 16 hex digits of the sha256 of the text less its trailing newlines, marks 10 s old
# dropped. plumb/test_pipe.py checks that pipe.copied_by_bodge reads what this writes.
d="${XDG_RUNTIME_DIR:-/tmp}/vibeos"; f="$d/bodge-copies"; now=$(date +%s)
mkdir -p "$d" 2>/dev/null || exit 0
t=$(printf %s "$1")                    # $(...) drops trailing newlines, as rstrip("\n") does
if command -v sha256sum >/dev/null; then h=$(printf %s "$t" | sha256sum); else h=$(printf %s "$t" | shasum -a 256); fi
{
  [ -f "$f" ] && while read -r at m; do
    case "$at" in ''|*[!0-9.]*) continue ;; esac          # a bad line would end sh's arithmetic
    [ $((now - ${at%.*})) -lt 10 ] && echo "$at $m"
  done < "$f"
  printf '%s %.16s\n' "$now" "$h"
} > "$f.$$" && mv -f "$f.$$" "$f"
