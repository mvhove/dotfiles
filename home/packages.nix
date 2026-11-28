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
    tor-browser
    legcord
    signal-desktop
    slack
    teams-for-linux
    zoom-us
    karere
    localsend
    qbittorrent
    remmina

    # desktop
    gnome-tweaks
    gnome-terminal
    gnomeExtensions.tray-icons-reloaded
    gnomeExtensions.pop-shell
    pcmanfm
    pavucontrol
    popsicle

    # productivity / media
    libreoffice
    obsidian
    anki-bin
    gimp
    inkscape
    pinta
    vlc
    # audacity
    # guvcview
    spotify
    qgis
    # gramps
    # pdfarranger
    googleearth-pro
    displaycal
    colord

    # games
    lutris
    prismlauncher
    jdk21
    dosbox
    protontricks
    protonup-qt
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
    # ocrmypdf
    # tesseract
    # rstudioWrapper
    ntfs3g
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
      certifi
      pdf2image
      # pytesseract
    ]))

    # hardware diagnostics
    lm_sensors
    lshw
    pciutils
    openrgb-with-all-plugins
    intel-gpu-tools
    mesa-demos
    vulkan-tools

    # fonts
    fira
    ibm-plex
    roboto
  ] ++ nerdFonts;
}
