{ config, pkgs, lib, ... }:

let
  dotfiles = "${config.home.homeDirectory}/nixos/dotfiles";
  # symlink to the file in the repo (not the store), so the app can keep writing to it
  live = path: config.lib.file.mkOutOfStoreSymlink "${dotfiles}/${path}";

  remminaApplet = pkgs.makeDesktopItem {
    name = "remmina-applet";
    desktopName = "Remmina Applet";
    exec = "remmina -i";
    icon = "org.remmina.Remmina";
  };
in
{
  # --- git / gh ---
  programs.git = {
    enable = true;
    settings.user = {
      name = "Maeve Andersen";
      email = "mv@ndr.sn";
    };
  };

  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
    settings = {
      git_protocol = "https";
      aliases.co = "pr checkout";
    };
  };

  # --- vscode ---
  programs.vscode = {
    enable = true;
    profiles.default.extensions = with pkgs.vscode-extensions.ms-python; [
      python
      debugpy
      vscode-pylance
      vscode-python-envs
    ];
  };
  # settings.json lives in the repo; edits made in VS Code land there directly
  xdg.configFile."Code/User/settings.json".source = live "vscode/settings.json";

  # --- obsidian ---
  # vault settings live in the repo (same trick as vscode); the notes themselves come from backup.
  # workspace.json (open tabs, pane layout) is left out on purpose, it churns constantly
  home.file = lib.genAttrs
    (map (f: "Documents/Obsidian Vault/.obsidian/${f}.json") [ "appearance" "app" "core-plugins" "graph" ])
    (target: { source = live "obsidian/${baseNameOf target}"; });

  # --- xdg ---
  xdg.userDirs = {
    enable = true;
    createDirectories = true;
    setSessionVariables = false; # GNOME reads user-dirs.dirs directly
    extraConfig.PROJECTS = "${config.home.homeDirectory}/Projects";
  };

  # works now, it just needed `enable` ~~doesn't appear to work, use ~/.config/mimeapps.list~~
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "firefox.desktop";
      "application/xhtml+xml" = "firefox.desktop";
      "x-scheme-handler/http" = "firefox.desktop";
      "x-scheme-handler/https" = "firefox.desktop";
      "x-scheme-handler/mailto" = "thunderbird.desktop";
      "text/plain" = "code.desktop";
      "application/zip" = "org.gnome.FileRoller.desktop";
      "x-scheme-handler/sgnl" = "signal.desktop";
      "x-scheme-handler/signalcaptcha" = "signal.desktop";
      "x-scheme-handler/discord" = "legcord.desktop";
      "x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
    };
  };

  # which terminal GNOME launches (Nautilus "Open in Terminal", Terminal=true apps)
  xdg.configFile."xdg-terminals.list".text = "org.gnome.Terminal.desktop\n";
  xdg.configFile."gnome-xdg-terminals.list".text = "org.gnome.Terminal.desktop\n";

  xdg.autostart = {
    enable = true;
    entries = [
      "${pkgs.legcord}/share/applications/legcord.desktop"
      "${remminaApplet}/share/applications/remmina-applet.desktop"
    ];
  };

  # GNOME rewrites monitors.xml itself, so seed it once instead of managing it
  home.activation.seedMonitors = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -e "$HOME/.config/monitors.xml" ]; then
      run install -Dm644 ${../dotfiles/monitors.xml} "$HOME/.config/monitors.xml"
    fi
  '';
}
