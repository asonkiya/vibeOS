#!/bin/bash
# Make the vibeOS Parallels VM and install Omarchy into it with nobody at the
# keyboard: a second CD labeled cidata carries the installer's answers
# (omacom/omarchy-iso docs/autoinstall.md). Deferred provisioning, so no user
# or password is baked in: the first boot asks for them.
#
#   vm/make-vm.sh [omarchy-aarch64.iso]
#
# Env: VM (vibeos), CPUS (4), MEM_MB (8192), DISK_MB (65536).
set -euo pipefail
cd "$(dirname "$0")"

VM=${VM:-vibeos}
ISO=$(realpath "${1:-$HOME/Downloads/omarchy/omarchy-4.6.1-aarch64.iso}")
CPUS=${CPUS:-4} MEM_MB=${MEM_MB:-8192} DISK_MB=${DISK_MB:-65536}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

[[ -f $ISO ]] || { echo "no ISO at $ISO" >&2; exit 1; }
if prlctl list -a -o name | grep -qx "$VM"; then
  echo "VM $VM already exists; delete it first (prlctl delete $VM)" >&2; exit 1
fi

# Partition layout as in the installer's own test harness (base-test.sh
# build_cidata), for a SATA disk, which Parallels gives a Linux VM: /dev/sda.
mib=$((1024 * 1024)) gib=$((1024 * 1024 * 1024))
disk_bytes=$((DISK_MB * mib))
boot_start=$mib boot_size=$((2 * gib))
main_start=$((boot_start + boot_size))
main_size=$((disk_bytes - main_start - mib))
tz=$(readlink /etc/localtime | sed 's|.*zoneinfo/||')

mkdir "$work/cidata"
sed -e "s|@DEVICE@|/dev/sda|" -e "s|@BOOT_SIZE@|$boot_size|" -e "s|@BOOT_START@|$boot_start|" \
    -e "s|@MAIN_SIZE@|$main_size|" -e "s|@MAIN_START@|$main_start|" -e "s|@TIMEZONE@|$tz|" \
    user_configuration.json.in >"$work/cidata/user_configuration.json"
jq -e . "$work/cidata/user_configuration.json" >/dev/null
: >"$work/cidata/defer-provisioning"

mkdir -p "$HOME/Parallels"
cidata=$HOME/Parallels/$VM-cidata.iso
rm -f "$cidata"
# Rock Ridge keeps the lowercase names the installer looks for; macOS's
# hdiutil writes uppercase ISO 9660 names the installer misses.
docker run --rm -v "$work:/w" alpine sh -c \
  'apk add -q xorriso && xorriso -as mkisofs -quiet -o /w/cidata.iso -V cidata -J -R /w/cidata'
mv "$work/cidata.iso" "$cidata"

prlctl create "$VM" -o linux
prlctl set "$VM" --cpus "$CPUS" --memsize "$MEM_MB" --efi-secure-boot off
prlctl set "$VM" --device-set hdd0 --size "$DISK_MB" --no-fs-resize
prlctl set "$VM" --device-set cdrom0 --image "$ISO" --connect
prlctl set "$VM" --device-add cdrom --image "$cidata" --connect
# Empty disk first: the first boot falls through to the ISO, later ones boot the install.
prlctl set "$VM" --device-bootorder "hdd0 cdrom0"
prlctl start "$VM"
echo "Installing. Watch it in the Parallels window; it reboots into Omarchy by itself."
