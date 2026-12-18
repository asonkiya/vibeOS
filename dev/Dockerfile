# Headless dev box for the shell loop: Sway (headless, pixman) + Quickshell + grim.
# Stands in for Hyprland; anything Hyprland-specific is checked in the VM.
FROM nixos/nix:latest

# Pinned nixpkgs (nixpkgs-unstable, 2026-12-18). Quickshell here is 0.3.2.
ARG NIXPKGS=github:NixOS/nixpkgs/1e69be93f90631933f1b6cb823bc985c152d2575
RUN nix --extra-experimental-features "nix-command flakes" profile add \
      $NIXPKGS#quickshell $NIXPKGS#sway-unwrapped $NIXPKGS#grim $NIXPKGS#foot \
      $NIXPKGS#fontconfig $NIXPKGS#dejavu_fonts $NIXPKGS#jetbrains-mono \
      $NIXPKGS#inotify-tools $NIXPKGS#imagemagick \
      $NIXPKGS#wtype $NIXPKGS#python3 $NIXPKGS#socat \
 && nix-collect-garbage -d

RUN mkdir -p /etc/fonts && printf '%s\n' \
  '<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "fonts.dtd">' \
  '<fontconfig><dir>/root/.nix-profile/share/fonts</dir><cachedir>/tmp/fc-cache</cachedir>' \
  '<alias><family>monospace</family><prefer><family>JetBrains Mono</family></prefer></alias>' \
  '<alias><family>sans-serif</family><prefer><family>DejaVu Sans</family></prefer></alias></fontconfig>' \
  > /etc/fonts/fonts.conf

ENV LANG=C.UTF-8 LC_ALL=C.UTF-8 \
    FONTCONFIG_FILE=/etc/fonts/fonts.conf \
    XDG_RUNTIME_DIR=/tmp/run \
    XDG_DATA_DIRS=/root/.nix-profile/share \
    WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
    QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software

WORKDIR /repo
