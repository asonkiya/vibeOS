#!/bin/sh
# macOS-style screenshots: screenshot.sh screen | region
# Saves to ~/Pictures/Screenshots, copies the image, and says so with a
# thumbnail notification. A cancelled region selection does nothing.
set -e
dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$dir"
f="$dir/Screenshot $(date '+%Y-%m-%d at %H.%M.%S').png"
case "$1" in
  region) geo=$(slurp -d -b '#00000055' -c '#89b4fa' -w 1) || exit 0; grim -g "$geo" "$f" ;;
  *)      grim "$f" ;;
esac
wl-copy --type image/png < "$f" >/dev/null 2>&1   # it stays to serve the clipboard: let go of our output
notify-send -a Screenshot -i "$f" "Screenshot saved" "$(basename "$f") · copied to the clipboard"
