{ config, ... }:
{
  configurations.nixos.amd =
    { pkgs, ... }:
    {
      imports = [ config.flake.modules.nixos.workstation ];
      boot.kernelPackages = pkgs.linuxPackages_latest; # newest amdgpu fixes for recent APUs
      hardware.amdgpu.initrd.enable = true; # load amdgpu early: correct resolution at boot
      environment.systemPackages = [ pkgs.nvtopPackages.amd ];

      # Release this machine was FIRST installed with. Never bump it to "upgrade".
      system.stateVersion = "26.11";
    };
}
