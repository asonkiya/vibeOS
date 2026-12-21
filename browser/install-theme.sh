#!/bin/sh
# Chrome's own toolbar and tabs in the palette. Chrome takes one theme colour
# by policy and uses it as given, so day and night each have one
# (shell/tokens.json "chrome") and the shell runs this when the mode changes
# (shell/Theme.qml). install-theme.sh [day|night]; without, the current mode.
# Writing the policy needs sudo: where sudo would ask for a password this
# does nothing (-n), and Chrome keeps the colour it had.
repo=$(cd "$(dirname "$0")/.." && pwd)
dir=/etc/opt/chrome/policies/managed
[ -d "$dir" ] || exit 0
mode=${1:-$(cat "${XDG_CACHE_HOME:-$HOME/.cache}/vibeos/appearance" 2>/dev/null || echo night)}
seed=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]]["chrome"])' "$repo/shell/tokens.json" "$mode") || exit 1
printf '{\n  "BrowserThemeColor": "%s"\n}\n' "$seed" | sudo -n tee "$dir/vibeos-theme.json" >/dev/null 2>&1 \
  && echo "Chrome theme colour $seed ($mode): policy written" || echo "Chrome theme: sudo needs a password here; run this script by hand"
