{ pkgs, lib, ... }:

let
  # every nerd font except m+ (excluded previously)
  nerdFonts = lib.filter lib.isDerivation
    (lib.attrValues (removeAttrs pkgs.nerd-fonts [ "m+" ]));
in
{
  home.packages = with pkgs; [
    # internet / comms
    thunderbird
    # brave
    # protonvpn-gui
    protonmail-bridge
    chromium
    chromedriver
    legcord
    signal-desktop
    slack
    teams-for-linux
    zoom-us
    remmina

    # yubikey (ykman, authenticator app for TOTP codes)
    yubikey-manager
    yubioath-flutter
    pam_u2f # pamu2fcfg, to register the key for sudo

    # desktop
    gnome-tweaks
    gnomeExtensions.tray-icons-reloaded
    gnomeExtensions.pop-shell
    gnomeExtensions.user-themes # gold shell theme, see home/gnome.nix

    # productivity / media
    libreoffice
    obsidian
    anki-bin
    gimp
    inkscape
    vlc
    # audacity
    # guvcview
    spotify
    qgis
    # gramps
    pdfarranger
    googleearth-pro

    # games
    lutris
    prismlauncher
    protontricks
    wineWow64Packages.stable
    winetricks

    # dev / cli (git, gh, vscode: see apps.nix)
    claude-code
    codex
    ripgrep
    btop
    # neofetch
    fastfetch
    duckdb
    yt-dlp
    imagemagick
    ghostscript
    poppler-utils
    ocrmypdf
    tesseract
    rstudioWrapper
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
      pytesseract
    ]))

    # hardware diagnostics
    lm_sensors
    lshw
    pciutils
    openrgb-with-all-plugins

    # fonts
    fira
    ibm-plex
    roboto
  ] ++ nerdFonts;
}
