#!/bin/bash
# Runs inside the VM, fetched from the Mac (vm/serve.sh prints the command):
#   curl -fsSL http://HOST:8765/bootstrap.sh | bash
# Clones the repo from a bundle the Mac serves, lets the Mac's key in over SSH
# so an agent can drive the VM, installs Quickshell, and runs install.sh.
set -euo pipefail
BASE=${BASE:-http://10.211.55.2:8765}
cd "$HOME"

curl -fsSL "$BASE/vibeOS.bundle" -o /tmp/vibeOS.bundle
if [[ -d vibeOS/.git ]]; then
  git -C vibeOS pull --ff-only /tmp/vibeOS.bundle master
else
  git clone -b master /tmp/vibeOS.bundle vibeOS
fi

mkdir -p ~/.ssh && chmod 700 ~/.ssh
curl -fsSL "$BASE/mac.pub" >>~/.ssh/authorized_keys
sort -u -o ~/.ssh/authorized_keys ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys

echo "sudo is needed for: Quickshell, the SSH server, and a firewall rule for it"
sudo pacman -S --needed --noconfirm quickshell openssh
sudo systemctl enable --now sshd
sudo ufw allow ssh || true

[[ -e ~/.config/hypr/local.lua ]] || curl -fsSL "$BASE/local.lua" -o ~/.config/hypr/local.lua
./vibeOS/install.sh
echo "bootstrap done. VM address: $(ip -4 -o addr show scope global | awk '{print $4}' | head -1)"
