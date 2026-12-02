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
      description = meta.fullName;
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
        "audio"
      ];
      shell = pkgs.zsh;
    };
    programs.zsh.enable = true;

    home-manager.users.${meta.username} = {
      imports = with hm; [
        shell
        git
        terminal
        neovim
        ai
      ];

      home.username = meta.username;
      home.homeDirectory = "/home/${meta.username}";
      # HM is first installed with 26.11 on both machines.
      # >= 26.05 makes the Hyprland module emit hyprland.lua.
      home.stateVersion = "26.11";
    };
  };
}
