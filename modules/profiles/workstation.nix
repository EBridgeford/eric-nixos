# The full desktop profile every host in this repo gets.
{ config, ... }:
let
  nixos = config.flake.modules.nixos;
in
{
  flake.modules.nixos.workstation = {
    imports = with nixos; [
      nix
      boot
      networking
      hardware
      disko
      snapshots
      hardening
      plymouth
      home-manager
      user
      hyprland
      greetd
      waybar
      launcher
      notifications
      lock
      wallpaper
      theme
      stylix
      session-utils
      audio
      bluetooth
      printing
      keyring
      fonts
      graphics
      firefox
      files
      media
      dev-tools
    ];
  };
}
