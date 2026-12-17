{ config, pkgs, lib, hw, ... }: # hw: what machine this is (facts.nix)

let
  # --- packages ---
  # ocr languages
  tesseract = pkgs.tesseract.override {
    enableLanguages = [ "eng" "fra" "deu" "frk" "dan" "dan_frak" "pol" "lat" "osd" ];
  };

  # r packages, shared by rstudio and command-line R/Rscript
  rPkgs = with pkgs.rPackages; [
    # big files: voter files, BOE exports
    data_table arrow janitor readxl # no duckdb: never in the binary cache, recompiles every few days (cli + python have it)
    # census + geography
    tidyverse tidycensus tigris sf ipumsr zipcodeR
    # maps + charts
    tmap leaflet mapgl ggiraph patchwork gt
    # models, polls, weighting
    glmnet rstanarm brms lme4 marginaleffects survey srvyr
    # redistricting simulation, fuzzy matching, surname/geo race estimates
    redist fuzzyjoin wru
  ];

  # deletion letters to registered data brokers, sent through bridge; records in ~/.fuck_data_brokers.
  # pinned to a commit (the bundled broker list moves hourly upstream; `update-list` fetches california's live one).
  # it looks for secret-tool at /usr/bin, so point it at the store for `setup --mail bridge --remember`
  fuck-data-brokers = pkgs.python3Packages.buildPythonApplication {
    pname = "fuck-data-brokers";
    version = "1.0.0-unstable-2026-12-16";
    pyproject = true;
    src = pkgs.fetchFromGitHub {
      owner = "gary23w";
      repo = "f-ck_data_brokers";
      rev = "26930d3a5a6e4f106cdb40789b8dee218d26d287";
      hash = "sha256-7g5utULkwbuZ6GBz7hB+GJWlSAJ6BFq3CjfAflBJCzI=";
    };
    build-system = with pkgs.python3Packages; [ hatchling hatch-fancy-pypi-readme ];
    # `past` command: former names and past towns (no street addresses) go in every first letter.
    # the names themselves live in ~/.fuck_data_brokers/state.json, not here
    # final notice for a new york resident: names the AG's internet bureau and cites GBL 349 (no NY privacy law to cite yet)
    # form text carries the same former names, other emails and past towns, since a form only has fields for one of each
    patches = [
      ./patches/fuck-data-brokers-past-names.patch
      ./patches/fuck-data-brokers-ny-final-notice.patch
      ./patches/fuck-data-brokers-form-details.patch
    ];
    nativeCheckInputs = [ pkgs.python3Packages.unittestCheckHook ];
    postPatch = ''
      substituteInPlace src/fuck_data_brokers/vault.py \
        --replace-fail /usr/bin/secret-tool ${pkgs.libsecret}/bin/secret-tool
    '';
  };

  # --- gnome ---
  # gnome shell only takes the 9 accent presets, so build a copy of the installed shell's own
  # stylesheet with the accent swapped for the wm gold; rebuilt automatically on shell updates
  shellGold = pkgs.runCommand "gnome-shell-theme-gold" { } ''
    dir=$out/share/themes/Gold/gnome-shell
    mkdir -p $dir
    ${pkgs.glib.dev}/bin/gresource extract ${pkgs.gnome-shell}/share/gnome-shell/gnome-shell-theme.gresource \
      /org/gnome/shell/theme/gnome-shell-dark.css \
      | sed -e 's/-st-accent-fg-color/rgba(0, 0, 0, 0.8)/g' -e 's/-st-accent-color/#fbb86c/g' > $dir/gnome-shell.css
    grep -q '#fbb86c' $dir/gnome-shell.css
    # top bar in semibold like the window titles, not the stylesheet's bold
    cat >> $dir/gnome-shell.css <<'EOF'
    #panel, #panel .panel-button, #panel .panel-button.clock-display,
    #panel .panel-button.screen-recording-indicator, #panel .panel-button.screen-sharing-indicator { font-weight: 600; }
    EOF
  '';

  workspaces = lib.range 1 10; # just the <Super>N keys (0 = 10); workspaces themselves are dynamic, binds don't create any
  bind = prefix: mods: lib.listToAttrs (map (n: {
    name = "${prefix}-${toString n}";
    value = [ "${mods}${toString (lib.mod n 10)}" ];
  }) workspaces);

  customKeys = {
    custom0 = { binding = "<Super>t"; command = "gnome-terminal"; name = "Open Terminal"; };
    custom1 = { binding = "<Super>f"; command = "firefox";        name = "Open Firefox"; };
    # gnome characters (ibus emoji picker can't set the clipboard on wayland)
    custom2 = { binding = "<Super>period"; command = "gnome-characters"; name = "Characters"; };
  };
  customPath = name: "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/${name}/";

  # --- shell ---
  flake = "$HOME/nixos";

  # --- apps ---
  dotfiles = "${config.home.homeDirectory}/nixos/dotfiles";
  # symlink to the file in the repo (not the store), so the app can keep writing to it
  live = path: config.lib.file.mkOutOfStoreSymlink "${dotfiles}/${path}";

  # localsend straight to the tray so the phone can always send to it
  localsendHidden = pkgs.makeDesktopItem {
    name = "localsend-hidden";
    desktopName = "LocalSend";
    exec = "localsend_app --hidden";
    icon = "localsend";
  };
  # tray icon so closing signal's window doesn't quit it; starts there with no window
  signalTray = pkgs.makeDesktopItem {
    name = "signal-tray";
    desktopName = "Signal";
    exec = "signal-desktop --use-tray-icon --start-in-tray";
    icon = "signal-desktop";
  };
in
{
  home.username = "mvhove";
  home.homeDirectory = "/home/mvhove";

  home.sessionVariables = {
    EDITOR = "nano";
    TERMINAL = "gnome-terminal";
    BROWSER = "firefox";
    # qt's own wayland titlebar has close/min/max baked in; the adwaita one (qadwaitadecorations in
    # packages) looks like GNOME's and follows the wm button-layout
    QT_WAYLAND_DECORATION = "adwaita";
  };

  programs.home-manager.enable = true;

  # Leave at the release of first install. Do not bump.
  home.stateVersion = "23.11";

  # ===== packages =====

  home.packages = with pkgs; [
    # internet / comms
    # mail: geary, enabled in configuration.nix (talks to bridge on localhost)
    proton-vpn # was protonvpn-gui, renamed upstream
    protonmail-bridge
    fuck-data-brokers # see the packages section up top
    chromium
    chromedriver
    legcord
    signal-desktop
    slack
    teams-for-linux
    zoom-us

    # yubikey (ykman, authenticator app for TOTP codes)
    yubikey-manager
    yubioath-flutter
    pam_u2f # pamu2fcfg, to register the key for sudo

    # desktop
    gnome-tweaks
    gnomeExtensions.pop-shell
    gnomeExtensions.user-themes # gold shell theme, see the gnome section
    gnomeExtensions.panel-date-format # top bar clock as day month (gnome only offers its locale's order)
    gnomeExtensions.appindicator # tray icons in the top bar (proton vpn lives there, started minimized)

    # productivity / media
    libreoffice
    # spellcheck dictionaries for libreoffice and gnome apps (they search share/hunspell in every nix profile)
    hunspell
    hunspellDicts.en_US
    hunspellDicts.fr-moderne # dicollecte, covers canadian spellings too; no separate fr-CA dict exists
    # obsidian's app:// request filter reads frame.origin, but electron 45.4.1 sends some requests
    # (workers) with no frame: main-process "reading 'origin'" error on launch + vault indexing stalls.
    # treat frameless requests as obsidian's own. started with electron 45.3.4 -> 45.4.1 (2026-11-28);
    # drop once obsidian handles it (replace-fail breaks the build when the line changes)
    (obsidian.overrideAttrs (old: {
      postInstall = (old.postInstall or "") + ''
        asar extract $out/share/obsidian/obsidian.asar obsidian-src
        substituteInPlace obsidian-src/main.js \
          --replace-fail 'let{frame:d,url:g}=i,C=d.origin,' 'let{frame:d,url:g}=i,C=d?d.origin:he.slice(0,-1),'
        chmod u+w $out/share/obsidian/obsidian.asar
        asar pack obsidian-src $out/share/obsidian/obsidian.asar
        chmod 444 $out/share/obsidian/obsidian.asar
      '';
    }))
    anki-bin
    gimp
    inkscape
    spotify
    # qgis crashes a lot on native wayland (dialogs, docks, drag and drop), so run it under xwayland.
    # scoped to qgis so other qt apps stay on wayland
    (symlinkJoin {
      name = "qgis";
      paths = [ qgis ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/qgis --set QT_QPA_PLATFORM xcb
      '';
    })
    pdfarranger
    googleearth-pro
    qadwaitadecorations # gnome-style titlebars for qt5 apps (QT_WAYLAND_DECORATION above)
    qadwaitadecorations-qt6

    # games
    prismlauncher
    protontricks
    wineWow64Packages.stable
    winetricks

    # dev / cli (git, gh, vscode: see the apps section)
    claude-code
    codex
    ripgrep
    # lazygit: programs.lazygit below; rebuild offers it when the repo is dirty
    # btop: programs.btop below
    fastfetch
    duckdb
    yt-dlp
    imagemagick
    ghostscript
    poppler-utils
    (ocrmypdf.override { inherit tesseract; })
    tesseract
    popsicle
    (rstudioWrapper.override { packages = rPkgs; }) # fixed (2026-11-29) ~~quarto asserts pandoc < 3.8, nixpkgs has 3.11 (2026-11-24)~~
    (rWrapper.override { packages = rPkgs; })
    (python3.withPackages (ps: with ps; [
      pandas
      numpy
      matplotlib
      scikit-learn
      statsmodels
      requests
      selenium
      beautifulsoup4
      lxml
      xlrd
      geopy
      pdf2image
      (pytesseract.override { inherit tesseract; })
      # data analysis: big files, geo, record linkage, charts, bayes, notebooks
      # polars # segfaults python when numpy/pandas/pyarrow load after it (nixpkgs #326230, 2026-11-29)
      pyarrow
      duckdb
      geopandas
      pyogrio
      rapidfuzz
      recordlinkage
      altair
      plotly
      pymc
      arviz
      openpyxl
      pandera
      jupyterlab
      marimo
    ]))

    # hardware diagnostics
    lm_sensors
    lshw
    pciutils
    nixos-facter # hardware report (facter.json) the config reads

    # fonts
    fira
    ibm-plex
  ];

  # ===== shell =====

  # this might work now, big if true ~~aliases, not presently working~~
  programs.bash = {
    enable = true;

    shellAliases = {
      nixconf = "$EDITOR ${flake}/configuration.nix";
      homeconf = "$EDITOR ${flake}/home.nix";
      # rebuild is a function in initExtra below (it asks before opening lazygit)
    };

    initExtra = ''
      # git status after: shows anything apps wrote into the repo that isn't committed.
      # only after a successful switch, offer lazygit to review + commit + push (never commits on its own)
      rebuild() {
        local ok=0
        nix flake update --flake ${flake} && sudo nixos-rebuild switch --flake ${flake} || ok=1
        git -C ${flake} status --short
        if [ "$ok" -eq 0 ] && [ -n "$(git -C ${flake} status --porcelain)" ]; then
          local a
          read -rp "uncommitted changes in ~/nixos, open lazygit? [Y/n] " a
          [[ $a == [nN]* ]] || lazygit -p ${flake}
        fi
        return "$ok"
      }

      # rerun the last command with sudo (fc -2 because -1 is this line)
      fuck() {
        local cmd
        cmd=$(fc -ln -2 -2)
        cmd="''${cmd#"''${cmd%%[![:space:]]*}"}"
        echo "sudo $cmd"
        eval "sudo $cmd"
      }

      # Terminal context capture for coding agents
      ai-shell() {
        if [[ -n "$AI_TERMINAL_LOG" ]]; then
          return 0
        fi

        local log status
        log=$(mktemp "$XDG_RUNTIME_DIR/ai-terminal.XXXXXX") || return

        AI_TERMINAL_LOG="$log" ${pkgs.util-linux}/bin/script \
          -q -f -e --log-out "$log" -c 'exec bash -i'

        status=$?
        rm -f -- "$log"
        return "$status"
      }

      _ai_mark() {
        printf '\033]1337;AI_PROMPT\007'
      }

      if [[ -n "$AI_TERMINAL_LOG" ]]; then
        PROMPT_COMMAND=("''${PROMPT_COMMAND[@]}" _ai_mark)
      fi

      ai-last() {
        if [[ ! -r "$AI_TERMINAL_LOG" ]]; then
          echo "Terminal capture inactive. Run ai-shell." >&2
          return 1
        fi

        ${pkgs.python3}/bin/python3 - "$AI_TERMINAL_LOG" <<'PY'
      import re, sys

      with open(sys.argv[1], "rb") as f:
          f.seek(0, 2)
          f.seek(max(0, f.tell() - 1048576))
          data = f.read()

      parts = data.split(b"\x1b]1337;AI_PROMPT\x07")

      if len(parts) < 3:
          sys.exit("No preceding command captured.")

      text = parts[-2].decode("utf-8", errors="replace")
      text = re.sub(r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)", "", text)
      text = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", text)
      text = text.replace("\r\n", "\n").replace("\r", "\n")

      if len(text) > 20000:
          text = text[:2000] + "\n[Output truncated]\n" + text[-18000:]

      print(text)
      PY
      }

      _ai_ask() {
        local agent=$1 dir=$2 context
        context=$(ai-last) || return

        (cd "''${dir:-$PWD}" && "$agent" "I have finally, really done it. I have fucked up royally, damning all things to hell.
      Investigate what I fucked up with the preceding terminal command and its output. Make no mistakes.
      Do not invoke privileged commands without my approval.
      $context")
      }

      sam()   { _ai_ask codex  "$1"; }
      dario() { _ai_ask claude "$1"; }

      # Automatically enable capture in local GNOME terminals
      if [[ -t 0 && -t 1 &&
            -n "$VTE_VERSION" &&
            -z "$AI_TERMINAL_LOG" &&
            -z "$SSH_CONNECTION" &&
            -z "$TMUX" ]]; then
        ai-shell
        exit $?
      fi
    '';
  };

  # ===== gnome =====

  # stuff that can't be changed here
  # - ~~default apps (browser, photos defaults to brave lmao)~~ now in the apps section
  # - ~~firefox~~ (extensions now in configuration.nix), legcord settings
  dconf.settings = {
    "org/gnome/shell" = {
      always-show-log-out = true; # gnome hides it on single-user machines
      disable-user-extensions = false;
      enabled-extensions = [
        "pop-shell@system76.com"
        "user-theme@gnome-shell-extensions.gcampax.github.com" # loads the gold shell theme
        "panel-date-format@keiii.github.com"
        "appindicatorsupport@rgcjonas.gmail.com"
      ];
      # anything not listed above stays off anyway; this just clears names of removed ones
      disabled-extensions = lib.hm.gvariant.mkEmptyArray lib.hm.gvariant.type.string;
      favorite-apps = [
        "firefox.desktop"
        "org.gnome.Geary.desktop"
        "legcord.desktop"
        "signal.desktop"
        "org.gnome.Terminal.desktop"
        "org.gnome.Nautilus.desktop"
        "md.obsidian.Obsidian.desktop" # where stock gnome puts text editor, after files
      ];
    };

    "org/gnome/shell/extensions/user-theme".name = "Gold";

    # gnome's own 24h format with day and month swapped; ∶ is the ratio sign gnome uses for the colon
    "org/gnome/shell/extensions/panel-date-format".format = "%a %-d %b  %H∶%M";

    "org/gnome/shell/extensions/pop-shell" = {
      tile-by-default = true;
      active-hint = true;
      stacking-with-mouse = false; # dragging a window onto another made a tab stack by accident
      mouse-cursor-follows-active-window = false; # cursor jumped to the window focused by keyboard
      # these match pop-shell's defaults, pinned so an update can't change them
      hint-color-rgba = "rgba(251, 184, 108, 1)"; # same as the obsidian accent (#fbb86c)
      active-hint-border-radius = lib.hm.gvariant.mkUint32 5;
      gap-inner = lib.hm.gvariant.mkUint32 2;
      gap-outer = lib.hm.gvariant.mkUint32 2;
      # <Shift><Super>Left/Right stay on move-to-workspace below, so monitor moves only get h/l
      pop-monitor-left = [ "<Super><Shift>h" ];
      pop-monitor-right = [ "<Super><Shift>l" ];
    };
    "org/gnome/mutter" = {
      dynamic-workspaces = true; # set explicitly so dconf drops the old fixed-count value
      edge-tiling = false; # pop-shell does tiling
    };
    "org/gnome/desktop/peripherals/mouse".accel-profile = "flat";
    "org/gnome/desktop/peripherals/keyboard".numlock-state = true;
    "org/gnome/settings-daemon/plugins/color" = {
      night-light-enabled = false;
      night-light-schedule-automatic = false;
    };

    # never blank, dim, or sleep on AC (laptops keep GNOME's 5 min blank, for the battery)
    "org/gnome/desktop/session".idle-delay = lib.hm.gvariant.mkUint32 (if hw.desktop then 0 else 300);
    "org/gnome/settings-daemon/plugins/power" = {
      idle-dim = false;
      sleep-inactive-ac-type = "nothing";
      power-button-action = "interactive";
    };

    # desktop sharing over rdp, with remote control (the cert is made by home.activation.rdpCert)
    "org/gnome/desktop/remote-desktop/rdp" = {
      enable = true;
      view-only = false;
      tls-cert = "${config.home.homeDirectory}/.local/share/gnome-remote-desktop/rdp-tls.crt";
      tls-key = "${config.home.homeDirectory}/.local/share/gnome-remote-desktop/rdp-tls.key";
    };

    "org/gnome/GWeather4".temperature-unit = "fahrenheit";
    "org/gnome/TextEditor".style-scheme = "peninsula-dark";
    "org/gnome/Geary".run-in-background = true; # keeps fetching mail with no window open (autostarted below)
    "org/virt-manager/virt-manager".xmleditor-enabled = true;

    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
      accent-color = "yellow"; # closest preset to the wm gold #fbb86c; apps get the exact gold via dotfiles/gtk/gtk4.css
      clock-format = "24h";
      clock-show-weekday = true;
      font-name = "Fira Sans Semi-Light 12"; # pango's semi-light (350) is fira's Book face; "Book" would pick Regular
      document-font-name = "IBM Plex Serif 12"; # ~~trial,~~ was Roboto 11
      monospace-font-name = "IBM Plex Mono 12";
    };

    "org/gnome/desktop/wm/preferences" = {
      titlebar-font = "Fira Sans SemiBold 12";
      titlebar-uses-system-font = false;
      button-layout = "appmenu:"; # no close (or min/max) buttons; close with the keybind
    };

    # GTK3 file chooser
    "org/gtk/settings/file-chooser" = {
      clock-format = "24h";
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
      # compose key for accents, dashes, quotes (sequences: ~/.XCompose below)
      "compose:ralt"
    ];

    "org/gnome/desktop/wm/keybindings" = {
      maximize = [ "<Super>m" ];
      close = [ "<Super>q" ];
      panel-run-dialog = [ "<Super>r" ];
      move-to-monitor-left = [ ];
      move-to-monitor-right = [ ];
      # these collide with pop-shell's focus/workspace keys
      move-to-monitor-up = [ ];
      move-to-monitor-down = [ ];
      minimize = [ ]; # <Super>h = focus left
      unmaximize = [ ]; # <Super>Down = focus down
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
      toggle-quick-settings = [ ]; # <Super>s = pop-shell stacking
    } // lib.genAttrs (map (n: "switch-to-application-${toString n}") (lib.range 1 9)) (_: [ ]); # all of them, not just the workspace keys

    # pop-shell does tiling, <Super>Left/Right = focus
    "org/gnome/mutter/keybindings" = {
      toggle-tiled-left = [ ];
      toggle-tiled-right = [ ];
    };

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
      font = "IBM Plex Mono 12";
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

    # ibus grabs Super+. for its emoji typing by default; clear it so custom2 gets it
    "desktop/ibus/panel/emoji".hotkey = lib.hm.gvariant.mkEmptyArray lib.hm.gvariant.type.string;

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

  xdg.dataFile."themes/Gold".source = "${shellGold}/share/themes/Gold"; # ~/.local/share/themes/Gold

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
    ${withBus "${dconf} load / < ${./dotfiles/dconf/extra.ini}"}
  '');

  # ===== apps =====

  # --- git / gh ---
  programs.git = {
    enable = true;
    settings.user = {
      name = "Maeve Buckley Andersen";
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

  # --- legcord ---
  # quick css (gold accent) lives in the repo; edits from legcord's css editor land there directly
  xdg.configFile."legcord/quickCss.css".source = live "legcord/quickCss.css";

  # --- obsidian ---
  # vault settings live in the repo (same trick as vscode); the notes themselves come from Obsidian Sync.
  # workspace.json (open tabs, pane layout) is left out on purpose, it churns constantly

  # spellcheck languages are app-wide, in electron's Preferences (not the vault, not synced).
  # obsidian rewrites that file, so merge the one key in rather than owning it
  # self-signed cert for desktop sharing, made once per machine (the phone asks to trust it the first time)
  home.activation.rdpCert = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    dir="$HOME/.local/share/gnome-remote-desktop"
    if [ ! -s "$dir/rdp-tls.crt" ]; then
      run mkdir -p "$dir"
      run ${pkgs.openssl}/bin/openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
        -subj "/CN=$(${pkgs.hostname}/bin/hostname)" -keyout "$dir/rdp-tls.key" -out "$dir/rdp-tls.crt" 2>/dev/null
      run chmod 600 "$dir/rdp-tls.key"
    fi
  '';

  # localsend: closing the window (super+q) hides it to the tray instead of quitting. merged into its
  # own prefs file (alias, history etc. stay); takes effect next time it starts
  home.activation.localsendTray = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    f="$HOME/.local/share/org.localsend.localsend_app/shared_preferences.json"
    run mkdir -p "$(dirname "$f")"
    [ -s "$f" ] || echo '{}' > "$f"
    tmp=$(mktemp)
    ${pkgs.jq}/bin/jq -c '."flutter.ls_minimize_to_tray" = true' "$f" > "$tmp" && run mv "$tmp" "$f" || rm -f "$tmp"
  '';

  home.activation.obsidianSpellcheck = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    f="$HOME/.config/obsidian/Preferences"
    run mkdir -p "$(dirname "$f")"
    [ -s "$f" ] || echo '{}' > "$f"
    tmp=$(mktemp)
    ${pkgs.jq}/bin/jq -c '.spellcheck.dictionaries = ["fr", "en"]' "$f" > "$tmp" && run mv "$tmp" "$f" || rm -f "$tmp"
  '';

  home.file = lib.genAttrs
    (map (f: "Documents/musings/.obsidian/${f}.json") [ "appearance" "app" "core-plugins" "community-plugins" "daily-notes" "graph" "templates" ])
    (target: { source = live "obsidian/${baseNameOf target}"; })
  # interface weight to match GNOME's font (enabled in appearance.json)
  // {
    "Documents/musings/.obsidian/snippets/system-font.css".source = live "obsidian/snippets/system-font.css";
    # gold TK markers in the margin (needs the regex-mark plugin below)
    "Documents/musings/.obsidian/snippets/tk-markers.css".source = live "obsidian/snippets/tk-markers.css";
  }
  # community plugins: code pinned from github releases (read-only, so bump version + hashes here
  # instead of obsidian's updater); plugin settings (data.json) stay live in the repo
  // lib.concatMapAttrs (id: p:
    let dir = "Documents/musings/.obsidian/plugins/${id}"; in
    lib.mapAttrs' (f: hash: lib.nameValuePair "${dir}/${f}" {
      source = pkgs.fetchurl { url = "https://github.com/${p.repo}/releases/download/${p.version}/${f}"; inherit hash; };
    }) p.files
    // { "${dir}/data.json".source = live "obsidian/plugins/${id}/data.json"; })
  {
    obsidian-smart-typography = {
      repo = "mgmeyers/obsidian-smart-typography";
      version = "1.0.18";
      files = {
        "main.js" = "sha256-ocaQugyT2+PyA/9uFAELdzcWHjrGzre/liXRl/YgvOQ=";
        "manifest.json" = "sha256-6lOk0NpE6xdw002cmrjwpxBG2Lm1wJLsXy0CoOWjVZ8=";
      };
    };
    # tags TK / TKTK for the tk-markers snippet
    regex-mark = {
      repo = "Mara-Li/obsidian-regex-mark";
      version = "1.11.1";
      files = {
        "main.js" = "sha256-rvBpiQsNBjm0TlegBuXUuD4Qauea2Cusv1wI7K9RKUI=";
        "manifest.json" = "sha256-aIOY3JMrSIodGogMaTUOvFCDfwwv3ZOZdEkRT5Pxr+Q=";
        "styles.css" = "sha256-k8PKYKwBMYGQdc9lQDhzwHRNocMCdX40UAS6F6woTEM=";
      };
    };
    # daily/ newest first; the rules live in the vault note daily/sortspec.md
    custom-sort = {
      repo = "SebastianMC/obsidian-custom-sort";
      version = "3.2.0";
      files = {
        "main.js" = "sha256-CJMVEpVVzenpCFBjtqhVO0F546QqWo3RqnnPefsUewE=";
        "manifest.json" = "sha256-7+78N7vhMv8Dwgk/GwXbaBe5+0WZs2JBqfHzPAM469s=";
      };
    };
    # dataviewjs on (data.json): the old templates' external-links tables need it
    dataview = {
      repo = "blacksmithgu/obsidian-dataview";
      version = "0.5.68";
      files = {
        "main.js" = "sha256-eU6ert5zkgu41UsO2k9d4hgtaYzGOHdFAPJPFLzU2gs=";
        "manifest.json" = "sha256-kjXbRxEtqBuFWRx57LmuJXTl5yIHBW6XZHL5BhYoYYU=";
        "styles.css" = "sha256-MwbdkDLgD5ibpyM6N/0lW8TT9DQM7mYXYulS8/aqHek=";
      };
    };
  }
  # --- compose ---
  # compose (right alt): defaults cover — – … − « » “ ” ‘ ’ and french letters
  # e.g. --- —, --. –, .. …, -_ −, << «, <" “, 'e é, `e è, ^e ê, ,c ç, oe œ
  // {
    ".XCompose".text = ''
      include "%L"
      # narrow no-break space (inside guillemets); space space is the regular nbsp
      <Multi_key> <space> <n> : " " U202F
    '';
  };

  # --- proton ---
  # bridge runs headless as a user service (geary talks to it on localhost); the package above
  # stays for the cli, which is how you log in and read the imap/smtp password
  services.protonmail-bridge.enable = true;

  # --- data brokers ---
  # once a day: refresh the broker list, write the next 50 letters, read replies from INBOX and the
  # Brokers folder (a proton filter files anything sent to the optout address there), write reminders,
  # send through bridge. the bridge password comes from the gnome keyring (`setup --mail bridge --remember`),
  # so it only runs while logged in; Persistent catches up on a missed day at the next login.
  # summary lands in a notification and `journalctl --user -u fuck-data-brokers`
  home.sessionVariables.FDB_IMAP_FOLDERS = "INBOX,Folders/Brokers";
  systemd.user.services.fuck-data-brokers = {
    Unit = {
      Description = "data broker deletion letters: daily batch, replies, reminders";
      Wants = [ "protonmail-bridge.service" ];
      After = [ "protonmail-bridge.service" "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      Environment = [ "FDB_IMAP_FOLDERS=INBOX,Folders/Brokers" ];
      ExecStart = toString (pkgs.writeShellScript "fuck-data-brokers-daily" ''
        out=$(${fuck-data-brokers}/bin/fuck-data-brokers auto --limit 50 --send --inbox 2>&1)
        status=$?
        printf '%s\n' "$out"
        ${pkgs.libnotify}/bin/notify-send --app-name="Data brokers" --icon=mail-send \
          "$([ $status -eq 0 ] && echo 'Data brokers: daily run' || echo 'Data brokers: run failed')" "$out" || true
        exit $status
      '');
      MemoryMax = "1G";
    };
  };
  systemd.user.timers.fuck-data-brokers = {
    Unit.Description = "daily data broker run";
    Timer = {
      OnCalendar = "*-*-* 11:00";
      RandomizedDelaySec = "30m";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
  # weekly: has upstream moved past the pinned commit? only says so, never bumps: the tool holds the
  # bridge password and the profile, so new code gets read (and the patches re-checked) before it runs.
  # code changes get a notification; broker-list-only changes just a quieter one (the daily run already
  # fetches the live registries, so those can wait for the next bump)
  systemd.user.services.fuck-data-brokers-upstream = {
    Unit = {
      Description = "check fuck-data-brokers upstream for changes since the pinned commit";
      After = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = toString (pkgs.writers.writePython3 "fuck-data-brokers-upstream" { flakeIgnore = [ "E501" ]; } ''
        import json
        import subprocess
        import urllib.request

        PINNED = "${fuck-data-brokers.src.rev}"
        URL = "https://api.github.com/repos/gary23w/f-ck_data_brokers/compare/" + PINNED + "...HEAD"

        with urllib.request.urlopen(urllib.request.Request(URL, headers={"Accept": "application/vnd.github+json"}), timeout=30) as reply:
            compare = json.load(reply)
        ahead = compare.get("ahead_by", 0)
        files = [f["filename"] for f in compare.get("files", [])]
        data = [f for f in files if f.startswith("src/fuck_data_brokers/data/")]
        code = [f for f in files if (f.startswith("src/") and f not in data) or f == "pyproject.toml"]
        if not ahead:
            print("up to date with " + PINNED[:7])
        else:
            if code:
                title = "Data brokers: upstream changed its code"
                body = str(ahead) + " commits past " + PINNED[:7] + ". Code: " + ", ".join(f.rsplit("/", 1)[-1] for f in code) + ". Review before bumping."
                urgency = "normal"
            else:
                title = "Data brokers: upstream updated its broker lists"
                body = str(ahead) + " commits past " + PINNED[:7] + ", lists only (" + str(len(data)) + " files). Bump when convenient."
                urgency = "low"
            print(title + ": " + body + "\n" + "\n".join(files))
            subprocess.run(["${pkgs.libnotify}/bin/notify-send", "--app-name=Data brokers", "--urgency=" + urgency, title, body], check=False)
      '');
    };
  };
  systemd.user.timers.fuck-data-brokers-upstream = {
    Unit.Description = "weekly fuck-data-brokers upstream check";
    Timer = {
      OnCalendar = "Mon *-*-* 12:00";
      RandomizedDelaySec = "1h";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };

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
      "x-scheme-handler/mailto" = "org.gnome.Geary.desktop";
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
      "${signalTray}/share/applications/signal-tray.desktop"
      "${pkgs.proton-vpn}/share/applications/proton.vpn.app.gtk.desktop" # auto-connect is set in the app
      "${localsendHidden}/share/applications/localsend-hidden.desktop"
      # geary with no window, for run-in-background; same filename geary writes itself when that's ticked
      "${pkgs.geary}/share/applications/geary-autostart.desktop"
    ];
  };

  # --- gtk4 / libadwaita ---
  # exact wm gold accent; GNOME's accent setting only offers presets
  xdg.configFile."gtk-4.0/gtk.css".source = ./dotfiles/gtk/gtk4.css;
  # gtk3 (libreoffice, gimp, inkscape, virt-manager, gnome-terminal's window) ignores the
  # accent entirely, so this recolours Adwaita's own selectors
  xdg.configFile."gtk-3.0/gtk.css".source = ./dotfiles/gtk/gtk3.css;
  # round text metrics to whole pixels (gtk 4.16+ ignores hint-font-metrics unless font-rendering is manual)
  # fira at fractional px sizes (11pt = 14.67px) garbles in gtk's gpu renderers; keep the ui font at 10/12
  xdg.configFile."gtk-4.0/settings.ini".text = ''
    [Settings]
    gtk-font-rendering=manual
    gtk-hint-font-metrics=1
  '';

  # --- qt ---
  # qt apps (qgis, openrgb, prismlauncher) don't read GNOME's settings. qt5ct/qt6ct hand them
  # the same fonts, a libadwaita-dark palette with the wm gold, and GNOME's file chooser (portal).
  # qgis's own font option is "Qt default", so it follows this too
  qt = let
    # qt palette roles, in order. qt6 adds Accent at the end; qt5ct rejects a file with 22
    palette = disabled: [
      (if disabled then "#ff7d7d80" else "#ffffffff") # WindowText
      "#ff39393d" # Button
      "#ff4a4a4f" # Light
      "#ff424246" # Midlight
      "#ff18181b" # Dark
      "#ff2e2e32" # Mid
      (if disabled then "#ff7d7d80" else "#ffffffff") # Text
      "#ffffffff" # BrightText
      (if disabled then "#ff7d7d80" else "#ffffffff") # ButtonText
      "#ff1d1d20" # Base (views, like libadwaita's view bg)
      "#ff222226" # Window
      "#ff000000" # Shadow
      (if disabled then "#ff4a4a4f" else "#fffbb86c") # Highlight: wm gold
      (if disabled then "#ff7d7d80" else "#ff1f1f1f") # HighlightedText
      "#fffbb86c" # Link
      "#ffcf904b" # LinkVisited
      "#ff26262a" # AlternateBase
      "#ffffffff" # NoRole
      "#ff2e2e32" # ToolTipBase
      "#ffffffff" # ToolTipText
      "#80ffffff" # PlaceholderText
    ];
    scheme = name: extra: pkgs.writeText "gold-${name}.conf" (let
      row = disabled: lib.concatStringsSep ", " (palette disabled ++ extra disabled);
    in ''
      [ColorScheme]
      active_colors=${row false}
      disabled_colors=${row true}
      inactive_colors=${row false}
    '');
    appearance = colors: {
      style = "Fusion";
      custom_palette = true;
      color_scheme_path = "${colors}";
      icon_theme = "Adwaita";
      standard_dialogs = "xdgdesktopportal";
    };
  in {
    enable = true;
    platformTheme.name = "qtct";
    # font strings are QFont::toString(); qt6's has 16 fields with css-style weights (350 = fira Book)
    qt6ctSettings = {
      Appearance = appearance (scheme "qt6" (d: [ (if d then "#ff4a4a4f" else "#fffbb86c") ]));
      Fonts = {
        general = ''"Fira Sans,12,-1,5,350,0,0,0,0,0,0,0,0,0,0,1"'';
        fixed = ''"IBM Plex Mono,12,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"'';
      };
    };
    # qt5 only knows light/regular weights, no Book in between, so regular
    qt5ctSettings = {
      Appearance = appearance (scheme "qt5" (_: [ ]));
      Fonts = {
        general = ''"Fira Sans,12,-1,5,50,0,0,0,0,0"'';
        fixed = ''"IBM Plex Mono,12,-1,5,50,0,0,0,0,0"'';
      };
    };
  };

  # --- firefox ---
  # nova accent fix (see dotfiles/firefox); profile dirs are random, so link into whichever exist.
  # a brand new profile picks it up on the next rebuild
  home.activation.firefoxChrome = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for p in "$HOME"/.mozilla/firefox/*/; do
      [ -e "$p/prefs.js" ] || continue
      run mkdir -p "$p/chrome"
      run ln -sfn ${./dotfiles/firefox/userChrome.css} "$p/chrome/userChrome.css"
      run ln -sfn ${./dotfiles/firefox/userContent.css} "$p/chrome/userContent.css"
    done
  '';

  # --- terminal tools ---
  # selected lines are the gold at vscode's selection alpha (#fbb86c55 over #1f1f1f): full gold
  # under the terminal's light text is unreadable, and neither tool has a selected-text colour
  programs.lazygit = {
    enable = true;
    settings.gui.theme = {
      activeBorderColor = [ "#fbb86c" "bold" ];
      searchingActiveBorderColor = [ "#fbb86c" "bold" ];
      selectedLineBgColor = [ "#685239" ];
      inactiveViewSelectedLineBgColor = [ "#685239" ];
      optionsTextColor = [ "#fbb86c" ];
    };
  };
  # btop's default theme with gold instead of its red highlights; other keys fall back to default.
  # btop can't save settings changed in its menu back to a store file, so change them here
  programs.btop = {
    enable = true;
    themes.gold = ''
      theme[hi_fg]="#fbb86c"
      theme[selected_bg]="#685239"
      theme[selected_fg]="#fbb86c"
      theme[title]="#eeeeee"
      theme[proc_misc]="#fbb86c"
    '';
    settings.color_theme = "gold";
  };

  # --- rstudio ---
  # theme from the vscode colours; rstudio only reads it, so it can live in the store
  xdg.configFile."rstudio/themes/vibe.rstheme".source = ./dotfiles/rstudio/vibe.rstheme;

  # --- seeded configs ---
  # these apps rewrite their own config (replacing any symlink), so copy them in once on a
  # fresh install instead of managing them. never overwrites. to update the repo copy: cp it back
  home.activation.seedConfigs = lib.hm.dag.entryAfter [ "writeBoundary" ] (lib.concatMapStrings (f: ''
    if [ ! -e "$HOME/.config/${f}" ]; then
      run install -Dm644 ${./dotfiles/seed + "/${f}"} "$HOME/.config/${f}"
    fi
  '') (lib.optional (lib.elem "1e6d:7768" hw.monitors)
    "monitors.xml"        # GNOME display layout (the LG ultrawide's; other screens get GNOME's)
  ++ [
    "GIMP/3.2/gimprc"     # GIMP prefs
    "GIMP/3.2/shortcutsrc"
    "inkscape/preferences.xml"
    "gtk-3.0/bookmarks"   # nautilus sidebar
    "rstudio/rstudio-prefs.json" # theme, font size
    "RStudio/config.json" # desktop app: editor font
    "Pinta/settings.xml"  # text tool font, jpg quality, recent colours
    "Pinta/palette.txt"   # custom palette
    "legcord/storage/settings.json" # tray, vencord, spellcheck (customIcon/modCache dropped, they hold store paths)
    "Proton/VPN/settings.json"   # kill switch standard, netshield ads+trackers, moderate nat
    "Proton/VPN/app-config.json" # auto-connect to fastest US server, start minimized to the tray
    "geary/account_01/geary.ini" # proton account via bridge on localhost; password goes in the keyring on first connect
    "protonmail/bridge-v3/keychain.json" # bridge keeps its password in gnome keyring (secret-service); rest of its settings are in the encrypted vault
  ]));

  # --- scrivener (wine) ---
  # needs ~/.wine-scrivener restored from backup
  # app options (fonts, colours, composition mode, export) are in dotfiles/seed/scrivener/options.reg,
  # imported on launch if the prefix doesn't have them yet. kept as utf-8; regedit needs utf-16 for the curly quotes
  # wine's installer made a second "Scrivener" and an "Uninstall Scrivener"; both bypass the launcher below
  home.activation.scrivenerWineMenus = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run rm -rf "$HOME/.local/share/applications/wine/Programs/Scrivener 3"
  '';
  xdg.desktopEntries.scrivener = let
    prefix = "${config.home.homeDirectory}/.wine-scrivener";
    optionsReg = pkgs.runCommand "scrivener-options.reg" { nativeBuildInputs = [ pkgs.glibc.bin ]; } ''
      { printf '\xff\xfe'; iconv -f UTF-8 -t UTF-16LE ${./dotfiles/seed/scrivener/options.reg}; } > $out
    '';
    uiReg = ./dotfiles/scrivener/ui.reg;
    launch = pkgs.writeShellScript "scrivener" ''
      export WINEPREFIX=${prefix}
      # stop wine writing its own scrivener/uninstall menu entries next to this one
      export WINEDLLOVERRIDES="winemenubuilder.exe=d"
      if ! grep -q 'ScrivenerQt6\\\\Options\\\\Appearance\]' "$WINEPREFIX/user.reg" 2>/dev/null; then
        wine regedit /S ${optionsReg}
      fi
      # ui fonts (fira, like GNOME) + wine's dialog font; re-imported whenever ui.reg changes,
      # so a font changed inside scrivener sticks until the next edit of the repo file
      if [ "$(cat "$WINEPREFIX/.ui-reg" 2>/dev/null)" != ${uiReg} ]; then
        wine regedit /S ${uiReg} && echo ${uiReg} > "$WINEPREFIX/.ui-reg"
      fi
      # scrivener only ships en-us; give it french from the same dicollecte dictionary as everything else.
      # pick it per project under Options > Corrections (the default stays en-us in options.reg)
      d="$WINEPREFIX/drive_c/Program Files/Scrivener3/hunspell/dict/French-fr-ca"
      if [ -d "$(dirname "$d")" ]; then
        mkdir -p "$d"
        ln -sf ${pkgs.hunspellDicts.fr-moderne}/share/hunspell/fr-moderne.aff "$d/fr-CA.aff"
        ln -sf ${pkgs.hunspellDicts.fr-moderne}/share/hunspell/fr-moderne.dic "$d/fr-CA.dic"
      fi
      exec wine "$WINEPREFIX/drive_c/Program Files/Scrivener3/Scrivener.exe"
    '';
  in {
    name = "Scrivener 3";
    exec = "${launch}";
    icon = "${prefix}/drive_c/Program Files/Scrivener3/resources/icon.ico";
    categories = [ "Office" ];
  };
}
