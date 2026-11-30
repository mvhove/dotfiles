# hardware rules: what to turn on for whatever machine this is, from facter.json (via facts.nix,
# as `hw`). facter itself covers firmware, microcode, boot/storage drivers, each GPU's kernel
# module in the initrd (early KMS for the LUKS prompt: xe on the Arc B580), bluetooth,
# fingerprint readers, webcams (ipu6) and VM guest tools. the rest is here
{ config, pkgs, lib, hw, ... }:
let
  # wifi chips the kernel can't drive by itself -> the out-of-tree driver that can, and the
  # in-kernel modules to keep off them. key: vendor:device (lsusb / lspci -nn)
  wifiDrivers = {
    # rtl88x2bu usb sticks: the kernel's rtw88_8822bu drives these now; uncomment if it's flaky
    # (the out-of-tree driver often lags behind linuxPackages_latest)
    # "0bda:b812" = { driver = kp: kp.rtl88x2bu; blacklist = [ "rtw88_8822bu" ]; };
  };
  wifi = lib.attrValues (lib.filterAttrs (id: _: lib.elem id hw.ids) wifiDrivers);
in
{
  hardware.facter.reportPath = ./facter.json;
  # NetworkManager handles interfaces; facter would add per-interface DHCP on top
  hardware.facter.detected.dhcp.enable = false;

  # anything still without a driver gets listed by install.sh after the scan

  # --- graphics ---
  # firmware for intel arc
  hardware.enableAllFirmware = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; lib.optionals hw.gpu.intel ([
      intel-media-driver # VA-API (iHD)
      intel-compute-runtime # OpenCL / Level Zero
      libvdpau-va-gl
    ] ++ lib.optional (!hw.gpu.intelXe) intel-vaapi-driver); # i965, for pre-Broadwell (T430)
  };
  # ~~enable vulkan~~ actually: hw video decode (iHD / VDPAU) + GTK4 GL renderer
  environment.variables = {
    GSK_RENDERER = "gl";
  } // lib.optionalAttrs hw.gpu.intel {
    VDPAU_DRIVER = "va_gl";
  } // lib.optionalAttrs hw.gpu.intelXe {
    LIBVA_DRIVER_NAME = "iHD"; # older intel: libva picks iHD or i965 itself
  };

  # nvidia: proprietary driver (facter leaves it out on purpose)
  services.xserver.videoDrivers = [ "modesetting" ] ++ lib.optional hw.gpu.nvidia "nvidia";
  hardware.nvidia = lib.mkIf hw.gpu.nvidia {
    open = hw.gpu.nvidiaOpen;
    modesetting.enable = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
    powerManagement.enable = true; # keeps vram across suspend
    # laptop with integrated graphics too: that one drives the screen, nvidia only runs
    # what's started with `nvidia-offload <app>` (steam: nvidia-offload %command%)
    powerManagement.finegrained = hw.gpu.hybrid && hw.laptop;
    prime = lib.mkIf (hw.gpu.hybrid && hw.laptop) ({
      offload.enable = true;
      offload.enableOffloadCmd = true;
      nvidiaBusId = hw.gpu.busIds.nvidia;
    } // (if hw.gpu.intel
      then { intelBusId = hw.gpu.busIds.intel; }
      else { amdgpuBusId = hw.gpu.busIds.amd; }));
  };
  # nvidia's driver (and out-of-tree wifi drivers) often don't build against the newest kernel yet
  boot.kernelPackages = lib.mkIf (hw.gpu.nvidia || wifi != [ ]) (lib.mkForce pkgs.linuxPackages);

  # --- wifi ---
  boot.extraModulePackages = map (w: w.driver config.boot.kernelPackages) wifi;
  boot.blacklistedKernelModules = lib.concatMap (w: w.blacklist) wifi;

  # --- power ---
  # performance power profile on every boot (desktop, no battery). switching in the GNOME
  # menu still works until the next boot
  systemd.services.power-profile-performance = lib.mkIf hw.desktop {
    description = "Set power profile to performance";
    after = [ "power-profiles-daemon.service" ];
    requires = [ "power-profiles-daemon.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.power-profiles-daemon}/bin/powerprofilesctl set performance";
    };
  };
  # laptops: GNOME's power-profiles-daemon (balanced, power saver on low battery), plus
  # intel's thermal daemon, which keeps intel laptops from throttling hard
  services.thermald.enable = hw.laptop && hw.cpu.intel;
}
