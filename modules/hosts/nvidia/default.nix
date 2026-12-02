# Host: AMD CPU + Nvidia discrete GPU.
# _hardware-configuration.nix / _disko.nix / _carried-over.nix are imported by
# modules/flake/configurations.nix; only this host's aspects are listed here.
{ config, ... }:
let
  nixos = config.flake.modules.nixos;
in
{
  configurations.nixos.nvidia.module = {
    imports = [
      nixos.workstation
      nixos.gpu-nvidia
    ];

    # Release this machine was FIRST installed with. Never bump it to "upgrade".
    # scripts/migrate.sh rewrites this line with the value from the old /etc/nixos.
    system.stateVersion = "26.11";
  };
}
