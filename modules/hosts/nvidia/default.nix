# Host: AMD CPU + Nvidia discrete GPU.
{ config, lib, ... }:
let
  nixos = config.flake.modules.nixos;
in
{
  configurations.nixos.nvidia.module = {
    imports = [
      nixos.workstation
      nixos.gpu-nvidia
      ./_hardware-configuration.nix
    ]
    # _disko.nix exists only on machines installed with scripts/install.sh
    ++ lib.optional (builtins.pathExists ./_disko.nix) ./_disko.nix
    # _carried-over.nix is written by scripts/migrate.sh (e.g. LUKS lines from the old config)
    ++ lib.optional (builtins.pathExists ./_carried-over.nix) ./_carried-over.nix;

    # Release this machine was FIRST installed with. Never bump it to "upgrade".
    # scripts/migrate.sh rewrites this line with the value from the old /etc/nixos.
    system.stateVersion = "26.11";
  };
}
