#!/bin/bash
# Serve the repo to the VM over Parallels' shared network, for vm/bootstrap.sh.
#   vm/serve.sh          then, in the VM's terminal, run the command it prints
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
git bundle create -q "$out/vibeOS.bundle" master
cp vm/bootstrap.sh vm/local.lua "$out/"
cp "$HOME/.ssh/id_ed25519.pub" "$out/mac.pub"
echo "In the VM's terminal:  curl -fsSL http://10.211.55.2:8765/bootstrap.sh | bash"
cd "$out" && exec python3 -m http.server 8765 --bind 10.211.55.2
