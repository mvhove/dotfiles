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

  # --- gtk4 / libadwaita ---
  # exact wm gold accent; GNOME's accent setting only offers presets
  xdg.configFile."gtk-4.0/gtk.css".source = ../dotfiles/gtk/gtk4.css;

  # --- firefox ---
  # nova accent fix (see dotfiles/firefox); profile dirs are random, so link into whichever exist.
  # a brand new profile picks it up on the next rebuild
  home.activation.firefoxChrome = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for p in "$HOME"/.mozilla/firefox/*/; do
      [ -e "$p/prefs.js" ] || continue
      run mkdir -p "$p/chrome"
      run ln -sfn ${../dotfiles/firefox/userChrome.css} "$p/chrome/userChrome.css"
      run ln -sfn ${../dotfiles/firefox/userContent.css} "$p/chrome/userContent.css"
    done
  '';

  # --- rstudio ---
  # theme from the vscode colours; rstudio only reads it, so it can live in the store
  xdg.configFile."rstudio/themes/vibe.rstheme".source = ../dotfiles/rstudio/vibe.rstheme;

  # --- seeded configs ---
  # these apps rewrite their own config (replacing any symlink), so copy them in once on a
  # fresh install instead of managing them. never overwrites. to update the repo copy: cp it back
  home.activation.seedConfigs = lib.hm.dag.entryAfter [ "writeBoundary" ] (lib.concatMapStrings (f: ''
    if [ ! -e "$HOME/.config/${f}" ]; then
      run install -Dm644 ${../dotfiles/seed + "/${f}"} "$HOME/.config/${f}"
    fi
  '') [
    "monitors.xml"        # GNOME display layout
    "GIMP/3.2/gimprc"     # GIMP prefs
    "GIMP/3.2/shortcutsrc"
    "inkscape/preferences.xml"
    "vlc/vlcrc"           # just: no privacy prompt, fetch metadata online
    "gtk-3.0/bookmarks"   # nautilus sidebar
    "rstudio/rstudio-prefs.json" # theme, font size
    "RStudio/config.json" # desktop app: editor font
    "Pinta/settings.xml"  # text tool font, jpg quality, recent colours
    "Pinta/palette.txt"   # custom palette
    "remmina/remmina.pref" # minus `secret=` (remmina makes a new one; it encrypts saved passwords)
    "legcord/storage/settings.json" # tray, vencord, spellcheck (customIcon/modCache dropped, they hold store paths)
  ]);

  # --- scrivener (wine) ---
  # needs ~/.wine-scrivener restored from backup
  xdg.desktopEntries.scrivener = let
    prefix = "${config.home.homeDirectory}/.wine-scrivener";
  in {
    name = "Scrivener 3";
    exec = ''env WINEPREFIX=${prefix} wine "${prefix}/drive_c/Program Files/Scrivener3/Scrivener.exe"'';
    icon = "${prefix}/drive_c/Program Files/Scrivener3/resources/icon.ico";
    categories = [ "Office" ];
  };
}
