# The single desktop user, their groups, and the home-manager aspects they get.
{ config, ... }:
let
  inherit (config) meta;
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.user = { pkgs, ... }: {
    users.users.${meta.username} = {
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
        "audio"
      ];
      shell = pkgs.bashInteractive;
    };

    home-manager.users.${meta.username} = {
      # The same list the Mac imports, so both machines stay in sync.
      imports = [ hm.cli ];

      home.username = meta.username;
      home.homeDirectory = "/home/${meta.username}";
      # HM is first installed with 26.11 on both machines.
      # >= 26.05 makes the Hyprland module emit hyprland.lua.
      home.stateVersion = "26.11";
    };
  };
}
