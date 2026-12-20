#!/bin/sh
# Lock the session with vibeOS's lock screen (lock/shell.qml), unless it is
# already up. Bound to Super+Ctrl+Q; the ✦ menu's Lock Screen runs it too.
repo=$(cd "$(dirname "$0")/.." && pwd)
pgrep -f "qs -p $repo/lock" >/dev/null && exit 0
exec qs -p "$repo/lock"
