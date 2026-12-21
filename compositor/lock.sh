#!/bin/sh
# Lock the session with vibeOS's lock screen (lock/shell.qml), unless it is
# already up. Bound to Super+Ctrl+Q; the ✦ menu's Lock Screen runs it too.
repo=$(cd "$(dirname "$0")/.." && pwd)
pgrep -f "qs -p $repo/lock" >/dev/null && exit 0
# The activity log writes nothing while locked (shell/system/Activity.qml).
qs -p "$repo/shell" ipc call activity lock >/dev/null 2>&1
qs -p "$repo/lock"
qs -p "$repo/shell" ipc call activity unlock >/dev/null 2>&1
