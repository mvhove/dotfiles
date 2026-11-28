# dotfiles

My NixOS config: a flake with home-manager, on nixos-unstable, GNOME desktop. One command rebuilds the whole machine.

## Layout

| Path | What's in it |
|---|---|
| `flake.nix` | Inputs (nixpkgs unstable, home-manager) and the `nixos` system |
| `configuration.nix` | System: boot, Intel Arc graphics, GNOME, pipewire, Firefox + extensions, Steam, libvirt |
| `hardware-configuration.nix` | This machine's disks/LUKS; `install.sh` regenerates it on a new machine |
| `home/packages.nix` | User packages, fonts, Python env |
| `home/apps.nix` | git, gh, VS Code, default apps, XDG dirs, autostart |
| `home/shell.nix` | Bash aliases and the `ai-shell` terminal capture helpers |
| `home/gnome.nix` | GNOME settings: keybindings, pop-shell, fonts, power, file chooser, terminal palette |
| `dotfiles/` | Config files apps write to themselves (VS Code settings, monitor layout) |
| `install.sh` | Bootstrap onto a fresh install |

## New machine

1. Install NixOS with the graphical installer: GNOME, **LUKS encryption on**, user `mvhove`.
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
