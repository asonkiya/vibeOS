#!/bin/sh
# Point the terminals at the vibeOS palette (design/apply writes the colour
# files; install.sh runs this). Adds include lines to the owner's own configs
# once; nothing else in them is touched.
repo=$(cd "$(dirname "$0")/.." && pwd)
cfg=${XDG_CONFIG_HOME:-$HOME/.config}; cache=${XDG_CACHE_HOME:-$HOME/.cache}/vibeos
mkdir -p "$cache"
# foot: both themes from the repo; which one a new window starts in comes from
# a file the shell rewrites at dawn and dusk (shell/Theme.qml).
[ -f "$cache/foot-theme.ini" ] || printf '[main]\ninitial-color-theme=dark\n' > "$cache/foot-theme.ini"
f="$cfg/foot/foot.ini"
if [ -f "$f" ] && ! grep -q "vibeos" "$f"; then
  # After the existing includes, so these win; before the first section ends.
  python3 - "$f" "$repo/compositor/foot-colors.ini" "$cache/foot-theme.ini" <<'PY'
import sys
path, colors, theme = sys.argv[1:]
lines = open(path).read().split("\n")
at = max((i for i, l in enumerate(lines) if l.startswith("include=")), default=0)
lines[at + 1:at + 1] = [f"include={colors}", f"include={theme}"]
open(path, "w").write("\n".join(lines))
PY
  echo "foot: palette included in $f"
fi
# Ghostty: two themes; it picks by the system's light/dark setting itself.
g="$cfg/ghostty"
if [ -d "$g" ]; then
  mkdir -p "$g/themes"
  ln -sfn "$repo/compositor/ghostty/vibeos-day" "$g/themes/vibeos-day"
  ln -sfn "$repo/compositor/ghostty/vibeos-night" "$g/themes/vibeos-night"
  grep -q "vibeos-night" "$g/config" 2>/dev/null || { printf '\n# vibeOS palette (follows day and night)\ntheme = light:vibeos-day,dark:vibeos-night\n' >> "$g/config"; echo "ghostty: palette set in $g/config"; }
fi
