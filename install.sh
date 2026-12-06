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

# --- 3. hardware scan: facts.nix / hardware.nix pick drivers and settings from it ---
say "scanning hardware (nixos-facter)"
sudo --preserve-env=NIX_CONFIG nix run nixpkgs#nixos-facter -- -o "$DEST/facter.raw.json"
# drop serial numbers (disks, monitor, mouse...), incl. in /dev/disk/by-id paths: the repo is
# public, and nothing in the config reads them
nix run nixpkgs#jq -- 'walk(if type == "object" then del(.serial)
    | (if has("unix_device_names") then .unix_device_names |= map(select(test("/by-(id|path)/") | not)) else . end)
  else . end)' "$DEST/facter.raw.json" > "$DEST/facter.json"
sudo rm -f "$DEST/facter.raw.json"

say "what the config sees:"
nix eval --json --impure --expr "let lib = (builtins.getFlake \"$DEST\").inputs.nixpkgs.lib; in
  import $DEST/facts.nix { inherit lib; report = builtins.fromJSON (builtins.readFile $DEST/facter.json); }" \
  | nix run nixpkgs#jq -- -c '{laptop, cpu, gpu: (.gpu | del(.busIds)), model}' || true
nodrv=$(nix run nixpkgs#jq -- -r '.hardware | [.graphics_card, .network_controller, .sound, .camera, .bluetooth, .storage_controller]
  | map(. // []) | add | .[] | select((.driver_modules // []) == [])
  | "  \(.vendor.name // "?") \(.device.name // .model // "?")"' "$DEST/facter.json")
if [ -n "$nodrv" ]; then
  say "no driver found for these (add a rule in hardware.nix if they matter):"
  printf '%s\n' "$nodrv"
fi

# the repo's facter.json + hardware-configuration.nix are the main desktop's. on any other
# machine, keep this machine's copies local: git stops showing them, nix still builds from them
model() { nix run nixpkgs#jq -- -r '.smbios.system | "\(.manufacturer) \(.product)"'; }
here=$(model < facter.json)
main=$(nix shell nixpkgs#git -c git show HEAD:facter.json 2>/dev/null | model || true)
if [ "$here" = "$main" ]; then
  say "this is the main machine ($here): its hardware files are changes to commit"
  nix shell nixpkgs#git -c git --no-pager diff --stat -- hardware-configuration.nix facter.json || true
else
  say "not the main machine ($here vs $main): keeping its hardware files out of git"
  nix shell nixpkgs#git -c git update-index --skip-worktree hardware-configuration.nix facter.json
fi

read -rp $'\nBuild and switch to this config now? [Y/n] ' ok </dev/tty
[[ ! "$ok" =~ ^[Nn] ]] || { echo "stopped. run: sudo nixos-rebuild switch --flake $DEST#nixos"; exit 0; }

# --- 4. build ---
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
  - remote desktop login (phone -> PC over RDP): grdctl rdp set-credentials
  - sign in: Firefox / Bitwarden, Proton VPN, Steam, Signal, Slack, Legcord, Spotify, Zoom, Teams
    (Legcord asks for GNOME's global shortcuts permission on start until you approve it)
  - proton bridge: systemctl --user stop protonmail-bridge, then protonmail-bridge --cli:
    login, turn off autoupdates (see `help`), `info` for the imap/smtp password, exit;
    then systemctl --user start protonmail-bridge (first sync takes hours)
  - geary: add account > Other, servers 127.0.0.1:1143 (IMAP) / 127.0.0.1:1025 (SMTP), port
    after the colon, STARTTLS, username and password from bridge `info`; trust the
    self-signed cert when asked. geary pre-fills SMTP as smtp.<your domain> and keeps
    Create greyed out until that's replaced. if it still won't enable, write
    ~/.config/geary/account_01/geary.ini by hand ([Incoming] host/port/login,
    transport_security=start-tls, credentials=custom; [Outgoing] credentials=use-incoming)
  - obsidian: sign in to Obsidian Sync, open ~/Documents/musings as the vault
    (settings and plugins are in the repo, the notes come from Sync)
  - restore data from backup: ~/Documents, Anki, game saves, ~/.wine-scrivener,
    VM disk images (/var/lib/libvirt/images)
  - win11 VM: restore /var/lib/libvirt/images/win11.qcow2 (+ /var/lib/libvirt/swtpm, qemu/nvram),
    then: virsh -c qemu:///system define ~/nixos/dotfiles/libvirt/win11.xml
  - main machine only: commit hardware-configuration.nix + facter.json
    (other machines keep theirs local; to undo: git update-index --no-skip-worktree <file>)
EOF
