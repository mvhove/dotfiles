{
  description = "NixOS + home-manager config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # per-model fixes (thinkpads etc.), picked by facts.nix's model below
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, nixos-hardware, ... }:
  let
    inherit (nixpkgs) lib;
    hw = import ./facts.nix {
      inherit lib;
      report = builtins.fromJSON (builtins.readFile ./facter.json);
    };
    # "LENOVO" + "ThinkPad T430" -> nixos-hardware's "lenovo-thinkpad-t430", if it has one
    slug = s: lib.concatStringsSep "-" (lib.filter (w: w != "")
      (lib.splitString "-" (lib.toLower (lib.replaceStrings [ " " "_" "(" ")" ] [ "-" "-" "" "" ] s))));
    modelModules = lib.unique (lib.concatMap (n: lib.optional (nixos-hardware.nixosModules ? ${n}) nixos-hardware.nixosModules.${n})
      [ (slug "${hw.model.vendor} ${hw.model.version}") (slug "${hw.model.vendor} ${hw.model.product}") ]);
  in {
    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = { inherit hw; };
      modules = [
        ./configuration.nix
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          # move pre-existing files aside instead of failing activation
          home-manager.backupFileExtension = "hm-backup";
          home-manager.extraSpecialArgs = { inherit hw; };
          home-manager.users.mvhove = import ./home.nix;
        }
      ] ++ modelModules;
    };
  };
}
