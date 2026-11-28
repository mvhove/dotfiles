#!/usr/bin/env bash
# Bootstrap this config onto a fresh NixOS install.
#
# Prereq: the standard graphical NixOS installer, with btrfs, LUKS encryption
# and user `mvhove`. Then, logged in as mvhove:
#
#   curl -fsSL https://raw.githubusercontent.com/mvhove/dotfiles/main/install.sh | bash
#
set -euo pipefail

REPO=https://github.com/mvhove/dotfiles.git
DEST="$HOME/nixos"
export NIX_CONFIG="experimental-features = nix-command flakes"

say() { printf '\n\033[1;35m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31m!! %s\033[0m\n' "$*" >&2; exit 1; }

[ -e /etc/NIXOS ] || die "not running on NixOS"
[ "$(id -u)" -ne 0 ] || die "run as your user, not root (sudo is used where needed)"
[ "$(id -un)" = mvhove ] || die "this config expects the user to be 'mvhove'"
[ "$(findmnt -no FSTYPE /)" = btrfs ] || die "root filesystem must be btrfs (the config mounts / with compress=zstd); reinstall choosing btrfs"

say "sudo is needed for the hardware scan and the build; asking now so the rest can run unattended"
sudo -v

# --- 1. clone ---
if [ -d "$DEST/.git" ]; then
  say "repo already at $DEST, pulling"
  git -C "$DEST" pull --ff-only 2>/dev/null || nix shell nixpkgs#git -c git -C "$DEST" pull --ff-only
else
  say "cloning $REPO -> $DEST"
  nix shell nixpkgs#git -c git clone "$REPO" "$DEST"
fi
cd "$DEST"

# --- 2. hardware config for THIS machine ---
say "generating hardware-configuration.nix for this machine"
hw="$DEST/hardware-configuration.nix"
sudo nixos-generate-config --show-hardware-config > "$hw.new"

# The graphical installer puts extra LUKS devices (e.g. encrypted swap) in
# /etc/nixos/configuration.nix instead of the hardware config. Carry over any
# the generator didn't pick up.
extra=$(grep -E '^\s*boot\.initrd\.luks\.devices\.' /etc/nixos/configuration.nix 2>/dev/null || true)
missing=""
while IFS= read -r line; do
  [ -n "$line" ] || continue
  uuid=$(grep -oE 'luks-[0-9a-f-]+' <<<"$line" | head -1)
  grep -q "$uuid" "$hw.new" || missing+="  ${line#"${line%%[![:space:]]*}"}"$'\n'
done <<<"$extra"
if [ -n "$missing" ]; then
  say "adding LUKS devices from the installer's configuration.nix"
  printf '%s' "$missing"
  # insert before the final closing brace
  awk -v add="$missing" '{ lines[NR] = $0 } END {
    last = NR; while (last > 0 && lines[last] !~ /^}/) last--
    for (i = 1; i <= NR; i++) { if (i == last) printf "\n%s", add; print lines[i] }
  }' "$hw.new" > "$hw.tmp" && mv "$hw.tmp" "$hw.new"
fi
mv "$hw.new" "$hw"

say "hardware config changes vs. the repo:"
nix shell nixpkgs#git -c git --no-pager diff --stat -- hardware-configuration.nix || true

read -rp $'\nBuild and switch to this config now? [Y/n] ' ok </dev/tty
[[ ! "$ok" =~ ^[Nn] ]] || { echo "stopped. run: sudo nixos-rebuild switch --flake $DEST#nixos"; exit 0; }

# --- 3. build ---
say "building (first run downloads a lot; 'Git tree is dirty' just means the new hardware config isn't committed)"
sudo --preserve-env=NIX_CONFIG nixos-rebuild switch --flake "$DEST#nixos"

cat <<'EOF'

==> done. Things the config can't (and shouldn't) hold — do these by hand:
  - reboot (kernel, GNOME session, user dirs)
  - restore ~/.ssh/id_ed25519 from your password manager, then: chmod 600 ~/.ssh/id_ed25519
  - gh auth login
  - yubikey for sudo: mkdir -p ~/.config/Yubico && pamu2fcfg > ~/.config/Yubico/u2f_keys
    (backup key: pamu2fcfg -n >> ~/.config/Yubico/u2f_keys)
  - Wi-Fi networks (passwords aren't in the repo)
  - sign in: Firefox / Bitwarden, Thunderbird, protonmail-bridge, Steam,
    Signal, Slack, Legcord, Spotify, Zoom, Teams
  - restore data from backup: ~/Documents, Obsidian vault notes (settings are in the repo), Anki, game saves,
    VM disk images (/var/lib/libvirt/images), Thunderbird profile
  - win11 VM: restore /var/lib/libvirt/images/win11.qcow2 (+ /var/lib/libvirt/swtpm, qemu/nvram),
    then: virsh -c qemu:///system define ~/nixos/dotfiles/libvirt/win11.xml
  - commit the new hardware-configuration.nix if this is a new machine
EOF
