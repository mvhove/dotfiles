{ lib, pkgs, ... }:

let
  # gnome shell only takes the 9 accent presets, so build a copy of the installed shell's own
  # stylesheet with the accent swapped for the wm gold; rebuilt automatically on shell updates
  shellGold = pkgs.runCommand "gnome-shell-theme-gold" { } ''
    dir=$out/share/themes/Gold/gnome-shell
    mkdir -p $dir
    ${pkgs.glib.dev}/bin/gresource extract ${pkgs.gnome-shell}/share/gnome-shell/gnome-shell-theme.gresource \
      /org/gnome/shell/theme/gnome-shell-dark.css \
      | sed -e 's/-st-accent-fg-color/rgba(0, 0, 0, 0.8)/g' -e 's/-st-accent-color/#fbb86c/g' > $dir/gnome-shell.css
    grep -q '#fbb86c' $dir/gnome-shell.css
  '';

  workspaces = lib.range 0 9;
  bind = prefix: mods: lib.listToAttrs (map (n: {
    name = "${prefix}-${toString n}";
    value = [ "${mods}${toString n}" ];
  }) workspaces);

  customKeys = {
    custom0 = { binding = "<Super>t"; command = "gnome-terminal"; name = "Open Terminal"; };
    custom1 = { binding = "<Super>f"; command = "firefox";        name = "Open Firefox"; };
  };
  customPath = name: "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/${name}/";
in
{
  # stuff that can't be changed here
  # - ~~default apps (browser, photos defaults to brave lmao)~~ now in apps.nix
  # - ~~firefox~~ (extensions now in configuration.nix), legcord settings
  dconf.settings = {
    "org/gnome/shell" = {
      disable-user-extensions = false;
      enabled-extensions = [
        "pop-shell@system76.com"
        "trayIconsReloaded@selfmade.pl"
        "user-theme@gnome-shell-extensions.gcampax.github.com" # loads the gold shell theme
      ];
      favorite-apps = [
        "firefox.desktop"
        "legcord.desktop"
        "org.gnome.Terminal.desktop"
        "org.gnome.Nautilus.desktop"
        "md.obsidian.Obsidian.desktop" # where stock gnome puts text editor, after files
      ];
    };

    "org/gnome/shell/extensions/user-theme".name = "Gold";

    "org/gnome/shell/extensions/pop-shell" = {
      tile-by-default = true;
      active-hint = true;
      stacking-with-mouse = false; # dragging a window onto another made a tab stack by accident
      # these match pop-shell's defaults, pinned so an update can't change them
      hint-color-rgba = "rgba(251, 184, 108, 1)"; # same as the obsidian accent (#fbb86c)
      active-hint-border-radius = lib.hm.gvariant.mkUint32 5;
      gap-inner = lib.hm.gvariant.mkUint32 2;
      gap-outer = lib.hm.gvariant.mkUint32 2;
    };
    "org/gnome/mutter" = {
      dynamic-workspaces = true;
      edge-tiling = false; # pop-shell does tiling
    };
    "org/gnome/desktop/peripherals/mouse".accel-profile = "flat";
    "org/gnome/settings-daemon/plugins/color" = {
      night-light-enabled = false;
      night-light-schedule-automatic = false;
    };

    # never blank, dim, or sleep on AC
    "org/gnome/desktop/session".idle-delay = lib.hm.gvariant.mkUint32 0;
    "org/gnome/settings-daemon/plugins/power" = {
      idle-dim = false;
      sleep-inactive-ac-type = "nothing";
      power-button-action = "interactive";
    };

    "org/gnome/GWeather4".temperature-unit = "fahrenheit";
    "org/gnome/TextEditor".style-scheme = "peninsula-dark";
    "org/virt-manager/virt-manager".xmleditor-enabled = true;

    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
      accent-color = "yellow"; # closest preset to the wm gold #fbb86c; apps get the exact gold via dotfiles/gtk/gtk4.css
      clock-format = "12h";
      clock-show-weekday = true;
      font-name = "Fira Sans Semi-Light 10";
      document-font-name = "Roboto 11";
      monospace-font-name = "Fira Mono 11";
      titlebar-font = "Fira Sans Semi-Bold 10";
    };

    # GTK3 file chooser
    "org/gtk/settings/file-chooser" = {
      clock-format = "12h";
      show-hidden = true;
      show-size-column = true;
      show-type-column = true;
      sort-column = "modified";
      sort-order = "descending";
      sort-directories-first = false;
      location-mode = "path-bar";
    };
    # GTK4 file chooser
    "org/gtk/gtk4/settings/file-chooser" = {
      show-hidden = true;
      view-type = "list";
      sort-directories-first = true;
      location-mode = "path-bar";
    };

    # swapping lalt and lwin functionality
    "org/gnome/desktop/input-sources".xkb-options = [
      "terminate:ctrl_alt_bksp"
      "altwin:swap_lalt_lwin"
    ];

    "org/gnome/desktop/wm/keybindings" = {
      maximize = [ "<Super>m" ];
      close = [ "<Super>q" ];
      panel-run-dialog = [ "<Super>r" ];
      move-to-monitor-left = [ ];
      move-to-monitor-right = [ ];
      move-to-workspace-left = [ "<Shift><Super>Left" ];
      move-to-workspace-right = [ "<Shift><Super>Right" ];
      switch-to-workspace-left = [ "<Control><Super>Left" ];
      switch-to-workspace-right = [ "<Control><Super>Right" ];
    }
    // bind "switch-to-workspace" "<Super>"
    // bind "move-to-workspace" "<Shift><Super>";

    # free up <Super>N for workspace switching
    "org/gnome/shell/keybindings" = {
      toggle-message-tray = [ ];
    } // lib.mapAttrs (_: _: [ ]) (bind "switch-to-application" "");

    "org/gnome/settings-daemon/plugins/media-keys".custom-keybindings =
      map customPath (lib.attrNames customKeys);

    # unneeded so long as we're defaulting to dark mode
    #  "org/gnome/terminal/legacy" = {
    #    theme-variant = "dark";
    #  };

    # nope this works lmao awesome ~~probably doesn't work, theme name seems unique~~
    # (b1dcc9dd-... is gnome-terminal's built-in default profile id, so this applies on any fresh install)
    # palette pulled from the vscode token colors (dotfiles/vscode/settings.json)
    "org/gnome/terminal/legacy/profiles:/:b1dcc9dd-5262-4d8d-a863-c897e6d979b9" = {
      use-system-font = false;
      font = "Fira Mono 12";
      use-theme-colors = false;
      foreground-color = "#d4d4d4"; # vscode text
      background-color = "#1f1f1f"; # vscode editor background
      bold-color-same-as-fg = true;
      bold-is-bright = false;
      cursor-colors-set = true;
      cursor-background-color = "#fbb86c"; # wm gold
      cursor-foreground-color = "#1f1f1f";
      highlight-colors-set = true;
      highlight-background-color = "#fbb86c"; # wm gold, same as selections everywhere else
      highlight-foreground-color = "#1f1f1f";
      palette = [
        # normal
        "#1f1f1f" # black
        "#e49aab" # red:     deleted.diff
        "#ffadd4" # green:   pink, as before (keywords)
        "#e5c07b" # yellow:  gold (self, lifetimes, math)
        "#9eadc7" # blue:    markdown quote
        "#c38bfd" # magenta: purple (types, quantifiers)
        "#56b6c2" # cyan:    operators
        "#cfbfad" # white:   beige (punctuation, magic vars)
        # bright
        "#5e5c64" # black
        "#f44747" # red:     illegal
        "#ffb6c1" # green:   light pink, as before
        "#ddd678" # yellow:  strings
        "#aec3e7" # blue:    functions, imports
        "#c1a8d7" # magenta: yaml/toml keys
        "#33c7de" # cyan
        "#ffffff" # white
      ];
      # previous palette, GNOME default with pinks/lavenders in green/yellow:
      # "rgb(23,20,33)"   "rgb(192,28,40)"  "rgb(255,173,212)" "rgb(209,187,232)"
      # "rgb(18,72,139)"  "rgb(163,71,186)" "rgb(42,161,179)"  "rgb(208,207,204)"
      # "rgb(94,92,100)"  "rgb(246,97,81)"  "rgb(255,182,193)" "rgb(220,208,255)"
      # "rgb(42,123,222)" "rgb(192,97,203)" "rgb(51,199,222)"  "rgb(255,255,255)"
    };

    # virt-manager default qemu
    "org/virt-manager/virt-manager/connections" = {
      autoconnect = [ "qemu:///system" ];
      uris = [ "qemu:///system" ];
    };
    "org/virt-manager/virt-manager/confirm" = {
      delete-storage = true;
      forcepoweroff = true;
      removedev = true;
      unapplied-dev = true;
    };
    "org/virt-manager/virt-manager/details".show-toolbar = true;
    "org/virt-manager/virt-manager/new-vm".graphics-type = "system";
    "org/virt-manager/virt-manager/vmlist-fields" = {
      disk-usage = false;
      network-traffic = false;
    };
    "org/virt-manager/virt-manager/paths" = {
      image-default = "/home/mvhove/Téléchargements";
      media-default = "/home/mvhove/Téléchargements";
    };
    # win11 (uuid kept by dotfiles/libvirt/win11.xml)
    "org/virt-manager/virt-manager/vms/9f6ba2b4b92e4a6e9192704d0c4ceed1" = {
      autoconnect = 1;
      resize-guest = 1;
      scaling = 0;
    };

    # emoji picker (Super+.) favourites
    "desktop/ibus/panel/emoji".favorites = [ "—" "é" "ô" ];

    # file roller
    "org/gnome/file-roller/dialogs/extract".skip-newer = false;
    "org/gnome/file-roller/file-selector".show-hidden = true;
    "org/gnome/file-roller/listing".list-mode = "as-folder";
    # weather location + gtk colour picker swatches: see dotfiles/dconf/extra.ini
  }
  // lib.mapAttrs' (name: value: {
    name = lib.removeSuffix "/" (lib.removePrefix "/" (customPath name));
    inherit value;
  }) customKeys;

  home.file.".local/share/themes/Gold".source = "${shellGold}/share/themes/Gold";

  # dconf values too fiddly for dconf.settings (nested variants), loaded raw and enforced every activation
  home.activation.dconfExtra = lib.hm.dag.entryAfter [ "dconfSettings" ] (let
    dconf = "${pkgs.dconf}/bin/dconf";
    withBus = cmd: ''
      if [ -z "''${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
        run ${pkgs.dbus}/bin/dbus-run-session --dbus-daemon=${pkgs.dbus}/bin/dbus-daemon -- ${cmd}
      else
        run ${cmd}
      fi
    '';
  in ''
    ${withBus "${dconf} load / < ${../dotfiles/dconf/extra.ini}"}
  '');
}
