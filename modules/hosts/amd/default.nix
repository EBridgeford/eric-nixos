{ config, ... }:
{
  configurations.nixos.amd =
    { pkgs, ... }:
    {
      imports = [ config.flake.modules.nixos.workstation ];
      boot.kernelPackages = pkgs.linuxPackages_latest; # newest amdgpu fixes for recent APUs
      hardware.amdgpu.initrd.enable = true; # load amdgpu early: correct resolution at boot
      environment.systemPackages = [ pkgs.nvtopPackages.amd ];
      # Try the preview Rust client next to `opencode`, and the build of it under test (modules/opencode.nix).
      home-manager.sharedModules = [
        {
          opencode.native.enable = true;
          opencode.native.test.enable = true;
        }
      ];

      # Release this machine was FIRST installed with. Never bump it to "upgrade".
      system.stateVersion = "26.11";
    };
}
