{ pkgs, lib, ... }:

{
  imports = [ ./hardware-configuration.nix ];

  # --- boot ---
  boot.loader.systemd-boot = {
    enable = true;
    consoleMode = "max";
    memtest86.enable = true;
    configurationLimit = 10; # keep /boot (512M) from filling with kernels
  };
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.initrd.kernelModules = [ "xe" ]; # Arc B580 (Battlemage); early KMS for the LUKS prompt
  boot.kernelParams = [ "hid_apple.fnmode=2" ];
  boot.supportedFilesystems = [ "ntfs" ];

  # --- disks ---
  # (here, not hardware-configuration.nix, since install.sh regenerates that)
  fileSystems."/".options = [ "compress=zstd" ]; # new writes only; old files stay as they are
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/" ];
  };
  services.fwupd.enable = true; # firmware updates (bios, nvme, logitech receiver) via gnome software / fwupdmgr

  # --- system ---
  networking.hostName = "nixos";
  networking.networkmanager.enable = true;
  time.timeZone = "America/New_York";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.supportedLocales = [ "en_US.UTF-8/UTF-8" "fr_CA.UTF-8/UTF-8" ];

  # enable flakes
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.permittedInsecurePackages = [ "googleearth-pro-7.3.7.1155" ];

  users.users.mvhove = {
    isNormalUser = true;
    description = "maeve buckley andersen";
    extraGroups = [ "networkmanager" "wheel" "libvirtd" "kvm" ];
    # packages: prefer home-manager
  };

  # --- hardware / graphics (Intel Arc B580) ---
  # firmware for intel arc
  hardware.enableAllFirmware = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      intel-media-driver # VA-API (iHD)
      intel-compute-runtime # OpenCL / Level Zero
      libvdpau-va-gl
    ];
  };
  # ~~enable vulkan~~ actually: hw video decode (iHD / VDPAU) + GTK4 GL renderer
  environment.variables = {
    LIBVA_DRIVER_NAME = "iHD";
    VDPAU_DRIVER = "va_gl";
    GSK_RENDERER = "gl";
  };

  # --- desktop ---
  services.xserver = {
    enable = true;
    videoDrivers = [ "modesetting" ];
    xkb.layout = "us";
  };
  services.displayManager.gdm.enable = true;
  services.desktopManager.gnome.enable = true;
  environment.gnome.excludePackages = with pkgs; [
    epiphany
    simple-scan
    geary
    gnome-contacts
    # new (bad) gnome console
    gnome-console
  ];
  # what "sans-serif"/"serif"/"monospace" mean to apps and sites (fonts are in home.nix)
  fonts.fontconfig.defaultFonts = {
    sansSerif = [ "Fira Sans" ];
    serif = [ "IBM Plex Serif" ];
    monospace = [ "Fira Mono" ];
  };

  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  services.printing.enable = true;
  # languagetool
  services.languagetool.enable = true;
  # services.libretranslate.enable = true;
  services.ratbagd.enable = true;

  # performance power profile on every boot (desktop, no battery). switching in the GNOME
  # menu still works until the next boot
  systemd.services.power-profile-performance = {
    description = "Set power profile to performance";
    after = [ "power-profiles-daemon.service" ];
    requires = [ "power-profiles-daemon.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.power-profiles-daemon}/bin/powerprofilesctl set performance";
    };
  };

  # --- yubikey ---
  services.pcscd.enable = true; # smartcard side (gpg, piv, ykman oath)
  services.udev.packages = [ pkgs.yubikey-personalization ];
  # touch the key instead of typing the password for sudo (password still works).
  # register once per key: mkdir -p ~/.config/Yubico && pamu2fcfg > ~/.config/Yubico/u2f_keys
  security.pam.services.sudo.u2fAuth = true;
  security.pam.u2f.settings.cue = true; # print "please touch the device"

  # --- programs ---
  # system-wide so Nautilus loads its "Open in Terminal" extension
  # (nautilus only reads extensions from the system profile; it otherwise hardcodes Console)
  programs.gnome-terminal.enable = true;

  programs.firefox = {
    enable = true;
    languagePacks = [ "fr" ];
    # force-installed on every profile; sign-in (Bitwarden, sync) is still manual
    policies.ExtensionSettings = let
      amo = id: {
        installation_mode = "force_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/${id}/latest.xpi";
      };
    in {
      "{446900e4-71c2-419f-a6a7-df9c091e268b}" = amo "{446900e4-71c2-419f-a6a7-df9c091e268b}"; # Bitwarden
      "uBlock0@raymondhill.net" = amo "uBlock0@raymondhill.net";
      "fr-dicollecte@dictionaries.addons.mozilla.org" = amo "fr-dicollecte@dictionaries.addons.mozilla.org";
    };
    # prefs as defaults, not locked: still changeable in settings
    policies.Preferences = lib.mapAttrs (_: v: { Value = v; Status = "default"; }) {
      # security / passwords (bitwarden handles those)
      "dom.security.https_only_mode" = true;
      "signon.rememberSignons" = false;
      "signon.autofillForms" = false;
      # no clutter
      "browser.newtabpage.activity-stream.showSponsored" = false;
      "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
      "browser.newtabpage.activity-stream.feeds.topsites" = false;
      "browser.newtabpage.activity-stream.section.highlights.includePocket" = false;
      "browser.urlbar.suggest.searches" = false;
      "browser.urlbar.suggest.engines" = false;
      "media.autoplay.default" = 2; # what it was set to here; 1 = block audible, 5 = block all
      # toolbar / ui
      "browser.toolbars.bookmarks.visibility" = "always";
      "browser.download.autohideButton" = false;
      "general.autoScroll" = true;
      # sites in english, then canadian french (there's no fr-CA language pack, so the ui stays fr/en)
      "intl.accept_languages" = "en-US, en, fr-CA, fr";
      # selection + form controls in the wm gold (GNOME can only hand firefox its nearest preset)
      "ui.highlight" = "#fbb86c";
      "ui.highlighttext" = "#1f1f1f";
      "ui.accentcolor" = "#fbb86c";
      "ui.accentcolortext" = "#1f1f1f";
      # selected urlbar suggestion, otherwise the yellow preset (#c88800)
      "ui.selecteditem" = "#fbb86c";
      "ui.selecteditemtext" = "#1f1f1f";
      # default link colour on dark pages (sites that style their own links keep theirs);
      # light pages stay blue, gold on white is unreadable
      "browser.anchor_color.dark" = "#fbb86c";
      "browser.active_color.dark" = "#fbb86c";
      # loads dotfiles/firefox/user{Chrome,Content}.css
      "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
    };
  };

  programs.gamemode.enable = true;

  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
    extraPackages = with pkgs; [ libkrb5 keyutils gamescope ];
    extraCompatPackages = with pkgs; [ steamtinkerlaunch proton-ge-bin ];
  };
  # launch options (steam keeps these in localconfig.vdf and rewrites it, so re-enter by hand):
  #   GTA IV (12210):                  WINEDLLOVERRIDES="dinput8=n,b" %command% -norestrictions -nomemrestrict
  #   Silent Hunter WotP U-Boat (15240): PROTON_FORCE_LARGE_ADDRESS_AWARE=1 PROTON_LOG=1  %command%
  #   Silent Hunter 5 (48110):         PROTON_FORCE_LARGE_ADDRESS_AWARE=1 %command%
  #   Cities: Skylines II (949230):    -developerMode
  #   Hard Time III (3009850):         WINEDLLOVERRIDES="winhttp.dll=n,b" %command%

  # virtualization
  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      package = pkgs.qemu_kvm;
      runAsRoot = true;
      swtpm.enable = true;
    };
  };
  virtualisation.spiceUSBRedirection.enable = true;
  programs.virt-manager.enable = true;

  # Leave at the release of first install. Do not bump.
  system.stateVersion = "24.11"; # Did you read the comment?
}
