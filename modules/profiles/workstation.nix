# The full desktop profile every host in this repo gets.
{ config, ... }:
let
  nixos = config.flake.modules.nixos;
in
{
  flake.modules.nixos.workstation = {
    imports = with nixos; [
      nix
      base
      snapshots
      hardening
      agent-rebuild
      plymouth
      user
      hyprland
      greetd
      waybar
      launcher
      notifications
      lock
      wallpaper
      stylix
      session-utils
      audio
      bluetooth
      printing
      keyring
      ssh
      opencode-server
      fonts
      graphics
      firefox
      files
      media
      onepassword
      dev-tools
    ];
  };
}
