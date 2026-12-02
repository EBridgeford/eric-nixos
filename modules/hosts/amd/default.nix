# Host: AMD CPU + AMD integrated GPU.
# _hardware-configuration.nix / _disko.nix / _carried-over.nix are imported by
# modules/flake/configurations.nix; only this host's aspects are listed here.
{ config, ... }:
let
  nixos = config.flake.modules.nixos;
in
{
  configurations.nixos.amd.module = {
    imports = [
      nixos.workstation
      nixos.gpu-amd
    ];

    # Release this machine was FIRST installed with. Never bump it to "upgrade".
    # scripts/migrate.sh rewrites this line with the value from the old /etc/nixos.
    system.stateVersion = "26.11";
  };
}
