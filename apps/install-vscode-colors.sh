#!/bin/sh
# Give VS Code the vibeOS palette (apps/vscode-colors.json, from design/apply):
# it follows the system's light/dark setting, with our colours laid over its
# default dark and light themes. Merges into the user's settings.json; other
# settings are kept. VS Code applies it live.
repo=$(cd "$(dirname "$0")/.." && pwd)
f="${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json"
mkdir -p "$(dirname "$f")"; [ -f "$f" ] || echo '{}' > "$f"
python3 - "$f" "$repo/apps/vscode-colors.json" <<'PY'
import json, re, sys
path, colors = sys.argv[1], json.load(open(sys.argv[2]))
text = open(path).read()
try: s = json.loads(text)
except ValueError: s = json.loads(re.sub(r"^\s*//.*$", "", text, flags=re.M))   # comments
dark, light = "Dark Modern", "Light Modern"      # VS Code 1.150 renamed them from "Default ..."
s.update({"window.autoDetectColorScheme": True, "workbench.preferredDarkColorTheme": dark, "workbench.preferredLightColorTheme": light})
c = s.setdefault("workbench.colorCustomizations", {})
for old in ("[Default Dark Modern]", "[Default Light Modern]"): c.pop(old, None)
c[f"[{dark}]"], c[f"[{light}]"] = colors["night"], colors["day"]
s.setdefault("editor.fontFamily", "'JetBrainsMono Nerd Font', monospace")
open(path, "w").write(json.dumps(s, indent=2) + "\n")
print("VS Code: palette written to", path)
PY
