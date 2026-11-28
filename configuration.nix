{ pkgs, ... }:

{
  imports = [ ./hardware-configuration.nix ];

  # --- boot ---
  boot.loader.systemd-boot = {
    enable = true;
    consoleMode = "max";
    memtest86.enable = true;
  };
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.initrd.kernelModules = [ "i915" ];
  boot.kernelParams = [ "hid_apple.fnmode=2" ];
  boot.supportedFilesystems = [ "ntfs" ];
  boot.initrd.luks.devices."luks-237937b7-6688-444b-a2ef-e87c4ecbb863".device =
    "/dev/disk/by-uuid/237937b7-6688-444b-a2ef-e87c4ecbb863";

  # --- system ---
  networking.hostName = "nixos";
  networking.networkmanager.enable = true;
  time.timeZone = "America/New_York";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.supportedLocales = [ "all" ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.permittedInsecurePackages = [ "googleearth-pro-7.3.7.1155" ];

  users.users.mvhove = {
    isNormalUser = true;
    description = "maeve buckley andersen";
    extraGroups = [ "networkmanager" "wheel" "libvirtd" "kvm" ];
  };

  # --- hardware / graphics (Intel Arc) ---
  hardware.enableAllFirmware = true;
  hardware.logitech.wireless.enable = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      intel-media-driver
      intel-vaapi-driver
      intel-compute-runtime
      libvdpau-va-gl
    ];
  };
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
    gnome-console
  ];

  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  services.printing.enable = true;
  services.languagetool.enable = true;
  services.ratbagd.enable = true;

  # --- programs ---
  programs.firefox.enable = true;

  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
    extraPackages = with pkgs; [ libkrb5 keyutils gamemode gamescope steamtinkerlaunch ];
    extraCompatPackages = with pkgs; [ steamtinkerlaunch proton-ge-bin ];
  };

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
  system.stateVersion = "24.11";
}
