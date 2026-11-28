# dotfiles

My NixOS config: a flake with home-manager, on nixos-unstable, GNOME desktop. One command rebuilds the whole machine.

## Layout

| Path | What's in it |
|---|---|
| `flake.nix` | Inputs (nixpkgs unstable, home-manager) and the `nixos` system |
| `configuration.nix` | System: boot, btrfs compression + scrub, firmware updates, Intel Arc graphics, GNOME, pipewire, Firefox + extensions and prefs, Steam, libvirt |
| `hardware-configuration.nix` | This machine's disks/LUKS; `install.sh` regenerates it on a new machine |
| `home/packages.nix` | User packages, fonts, Python env |
| `home/apps.nix` | git, gh, VS Code, Obsidian vault settings, RStudio theme, default apps, XDG dirs, autostart, seeded configs, Scrivener launcher |
| `home/shell.nix` | Bash aliases and the `ai-shell` terminal capture helpers |
| `home/gnome.nix` | GNOME settings: keybindings, pop-shell, fonts, power, file chooser, terminal palette |
| `dotfiles/vscode`, `dotfiles/obsidian` | Settings symlinked live from the repo, so edits made in the app land here |
| `dotfiles/rstudio` | The Vibe editor theme (VS Code colours) |
| `dotfiles/seed/` | Configs for apps that rewrite their own files (GIMP, Inkscape, VLC, RStudio, Nautilus bookmarks, monitor layout): copied in once on a fresh install, never overwritten |
| `dotfiles/dconf/extra.ini` | Raw dconf values too fiddly for Nix (weather location, colour picker swatches), loaded on every switch |
| `dotfiles/libvirt/win11.xml` | The Windows 11 VM definition (disk image comes from backup) |
| `install.sh` | Bootstrap onto a fresh install |

## New machine

1. Install NixOS with the graphical installer: GNOME, **btrfs**, **LUKS encryption on**, user `mvhove`.
2. Log in, open a terminal, and run:
   ```sh
   curl -fsSL https://raw.githubusercontent.com/mvhove/dotfiles/main/install.sh | bash
   ```
   This clones the repo to `~/nixos`, generates `hardware-configuration.nix` for the new disks, and switches to the config.
3. Do the manual steps it prints at the end (SSH key, logins, Wi-Fi, restoring data).

## Day to day

- `rebuild`: update `flake.lock` and switch. If an update breaks something, `git checkout flake.lock` and run `sudo nixos-rebuild switch --flake ~/nixos` to go back.
- `nixconf` / `homeconf`: edit the config.

## Not in here, on purpose

Secrets and personal data: SSH keys, Wi-Fi passwords, app logins, and documents. Restore those from a password manager and backups.

## Hardware and firmware (outside the OS)

- **YubiKey**: sudo takes a touch via pam_u2f. Re-register after a reinstall with
  `mkdir -p ~/.config/Yubico && pamu2fcfg > ~/.config/Yubico/u2f_keys`; add a spare with
  `pamu2fcfg -n >> ~/.config/Yubico/u2f_keys`. Only one key is registered right now; lose it and
  sudo falls back to the password.
- **Varmilo keyboard**: identifies as an Apple keyboard, so it goes through `hid_apple`;
  `hid_apple.fnmode=2` (configuration.nix) makes F1–F12 plain function keys.
- **G502 X**: DPI/buttons via Piper (`services.ratbagd`).
- **ASRock RGB**: OpenRGB (in packages). Profile: _TODO: where it's saved / whether it's in firmware_.
- **BIOS/UEFI**: needs SVM (AMD virtualisation) on for libvirt. _TODO: boot order, Secure Boot state, XMP/EXPO, anything else changed from defaults_.
