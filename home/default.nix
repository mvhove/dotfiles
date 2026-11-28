{ ... }:

{
  imports = [
    ./packages.nix
    ./shell.nix
    ./gnome.nix
    ./apps.nix
  ];

  home.username = "mvhove";
  home.homeDirectory = "/home/mvhove";

  home.sessionVariables = {
    EDITOR = "nano";
    TERMINAL = "gnome-terminal";
    BROWSER = "firefox";
  };

  programs.home-manager.enable = true;

  # Leave at the release of first install. Do not bump.
  home.stateVersion = "23.11";
}
