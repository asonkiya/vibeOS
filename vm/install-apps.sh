#!/bin/bash
# Native apps for the VM, matching the owner's Mac (/Applications), for the
# ones that have an Arch ARM package. Needs sudo once (run it yourself:
# installing packages asks for your password). Web apps for the rest (Microsoft
# 365, Claude, Slack, GitHub, Kindle, VS Code Web, Photopea, plus Omarchy's
# Discord, WhatsApp, Spotify, ChatGPT, Zoom) are already installed without sudo.
#
#   ~/vibeOS/vm/install-apps.sh
set -e
# Mac app -> Linux: Finder -> Nautilus (pinned first in the dock), iTerm ->
# Ghostty (GTK: draws its own title bar, so it gets traffic lights), VS Code, Claude, VLC, OBS, calibre, Stellarium, Godot,
# qutebrowser, R; Photoshop/Illustrator/iMovie -> GIMP, Inkscape, Kdenlive;
# Tailscale.
# Omarchy's file manager (folio) owns the FileManager1 D-Bus service file;
# Nautilus is the Finder here, so it takes that over ("show in folder").
sudo pacman -S --needed --noconfirm --overwrite /usr/share/dbus-1/services/org.freedesktop.FileManager1.service nautilus ghostty vlc obs-studio calibre stellarium qutebrowser r gimp inkscape kdenlive
# Godot's ARM package depends on pulseaudio, which conflicts with the
# pipewire-pulse already installed (it serves the same libpulse API). Tell
# pacman pulseaudio is there rather than swapping the sound server.
sudo pacman -S --needed --noconfirm --assume-installed pulseaudio godot
omarchy-install-editor-vscode
# omarchy-install-ai-claude goes through pkexec, which needs the VM's own
# session; plain pacman works over SSH too.
sudo pacman -S --needed --noconfirm claude-desktop
# Tailscale without `tailscale up`: joining the tailnet is the owner's login.
sudo pacman -S --needed --noconfirm tailscale
sudo systemctl enable --now tailscaled.service
# Ghostty needs an OpenGL the VM's virtual GPU doesn't give it (EGL BadMatch);
# Mesa's software renderer does. Only for Ghostty, via a desktop-file override.
mkdir -p ~/.local/share/applications
sed 's|^Exec=ghostty|Exec=env LIBGL_ALWAYS_SOFTWARE=1 ghostty|' \
  /usr/share/applications/com.mitchellh.ghostty.desktop > ~/.local/share/applications/com.mitchellh.ghostty.desktop
echo "done: the new apps are in Spotlight (Super+Space)"
