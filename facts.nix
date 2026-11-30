# what this machine is, read from facter.json (regenerate: sudo nixos-facter -o facter.json,
# then scrub it as install.sh does). used by flake.nix (model module), hardware.nix and home.nix
# (as `hw`). rules go by kind of hardware, not by machine, so new ones get the same treatment
{ lib, report }:
let
  hw = report.hardware or { };
  smbios = report.smbios or { };
  # smbios entries are a list or a single record depending on the table
  first = l: if builtins.isAttrs l then l else if l == [ ] then { } else lib.head l;

  hex4 = n: lib.fixedWidthString 4 "0" (lib.toLower (lib.toHexString n));
  # "vendor:device", as lspci -nn / lsusb print it
  idOf = e: "${hex4 (e.vendor.value or 0)}:${hex4 (e.device.value or 0)}";
  idsOf = class: map idOf (hw.${class} or [ ]);

  # pci vendor ids (0x8086, 0x1002, 0x10de; nix has no hex literals)
  gpusBy = vendor: lib.filter (g: (g.vendor.value or 0) == vendor) (hw.graphics_card or [ ]);
  intel = gpusBy 32902;
  amd = gpusBy 4098;
  nvidia = gpusBy 4318;

  # "0000:01:00.0" -> "PCI:1:0:0", decimal, for hardware.nvidia.prime
  busId = g:
    let m = builtins.match "[0-9a-f]+:([0-9a-f]+):([0-9a-f]+)\\.([0-9a-f]+)" (g.sysfs_bus_id or "");
    in if m == null then null else "PCI:" + lib.concatMapStringsSep ":" (x: toString (lib.fromHexString x)) m;

  system = first (smbios.system or [ ]);
  # smbios chassis types: portable, laptop, notebook, sub notebook, convertible, detachable
  chassis = (first (smbios.chassis or [ ])).chassis_type.value or 0;
  laptop = (hw.system.form_factor or "") == "laptop" || lib.elem chassis [ 8 9 10 14 31 32 ];
in
{
  inherit laptop;
  desktop = !laptop;

  cpu = {
    intel = lib.any (c: (c.vendor_name or "") == "GenuineIntel") (hw.cpu or [ ]);
    amd = lib.any (c: (c.vendor_name or "") == "AuthenticAMD") (hw.cpu or [ ]);
  };

  gpu = {
    intel = intel != [ ];
    amd = amd != [ ];
    nvidia = nvidia != [ ];
    # Arc and newer run on xe and always want the iHD VA-API driver; older ones (i915) may
    # be too old for it (the T430's HD 4000 needs i965)
    intelXe = lib.any (g: lib.elem "xe" (g.driver_modules or [ ])) intel;
    # turing (device ids from 0x1e00) and newer can use nvidia's open kernel module
    nvidiaOpen = lib.all (g: (g.device.value or 0) >= 7680) nvidia;
    # integrated + nvidia, e.g. a gaming laptop: the integrated one drives the screen
    hybrid = nvidia != [ ] && (intel != [ ] || amd != [ ]);
    busIds = {
      intel = busId (first intel);
      amd = busId (first amd);
      nvidia = busId (first nvidia);
    };
  };

  # e.g. "ThinkPad T430" lives in version, the product is a type number like "2344BN6"
  model = {
    vendor = system.manufacturer or "";
    product = system.product or "";
    version = system.version or "";
  };

  # vendor:device ids of everything plugged in or built in
  ids = lib.unique (lib.concatMap idsOf [
    "pci" "usb" "network_controller" "graphics_card" "keyboard" "mouse" "monitor"
  ]);
  monitors = idsOf "monitor";
}
