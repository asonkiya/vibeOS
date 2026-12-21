#!/bin/bash
# Install the vibeOS extension into the owner's Chrome the way Omarchy installs
# its own: a packed .crx, a local update manifest, and a force-install policy
# (/etc/opt/chrome/policies/managed). No Developer mode. Needs sudo once (the
# policy file); rerun after changing browser/extension to ship the new version
# (bump "version" in its manifest). Restart Chrome, or reload chrome://policy.
#
# The signing key (~/.local/share/vibeos/extension.pem) stays out of the repo;
# its public half is the "key" in the manifest, which fixes the extension ID.
set -e
repo=$(cd "$(dirname "$0")/.." && pwd)
id=ifmglamlhbcdjjcciaonapoamcdbbkeh
key=${VIBEOS_EXTENSION_KEY:-$HOME/.local/share/vibeos/extension.pem}
out=$HOME/.local/share/vibeos/crx
[ -f "$key" ] || { echo "no signing key at $key (see the comment at the top)" >&2; exit 1; }
version=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['version'])" "$repo/browser/extension/manifest.json")

# Pack: Chrome writes <dir>.crx next to the directory, so pack a copy.
tmp=$(mktemp -d); cp -r "$repo/browser/extension" "$tmp/vibeos"
google-chrome-stable --pack-extension="$tmp/vibeos" --pack-extension-key="$key" >/dev/null 2>&1
mkdir -p "$out"; mv "$tmp/vibeos.crx" "$out/vibeos.crx"; rm -rf "$tmp"
cat > "$out/updates.xml" <<EOF
<?xml version='1.0' encoding='UTF-8'?>
<gupdate xmlns='http://www.google.com/update2/response' protocol='2.0'>
  <app appid='$id'>
    <updatecheck codebase='file://$out/vibeos.crx' version='$version' />
  </app>
</gupdate>
EOF

# The bridge to the bus (what install.sh does).
d=$HOME/.config/google-chrome/NativeMessagingHosts; mkdir -p "$d"
sed -e "s|/ABSOLUTE/PATH/TO/vibeOS|$repo|" -e "s|EXTENSION_ID|$id|" "$repo/bus/com.vibeos.bus.json" > "$d/com.vibeos.bus.json"

# ExtensionInstallForcelist, not ExtensionSettings: Omarchy sets that one in
# its own policy file, and Chrome doesn't merge a policy across files (ours
# replaced it and uninstalled Omarchy's extensions).
printf '{\n  "ExtensionInstallForcelist": ["%s;file://%s/updates.xml"]\n}\n' "$id" "$out" \
  | sudo tee /etc/opt/chrome/policies/managed/vibeos-extension.json >/dev/null
echo "vibeOS extension $version: packed, policy written; restart Chrome (or chrome://policy -> Reload policies)"
