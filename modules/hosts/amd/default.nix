{ config, ... }:
{
  configurations.nixos.amd =
    { pkgs, ... }:
    {
      imports = [ config.flake.modules.nixos.workstation ];
      boot.kernelPackages = pkgs.linuxPackages_latest; # newest amdgpu fixes for recent APUs
      hardware.amdgpu.initrd.enable = true; # load early: correct resolution at boot
      environment.systemPackages = [ pkgs.nvtopPackages.amd ];
      # The preview Rust client, and the build of it under test (modules/opencode.nix).
      home-manager.sharedModules = [
        {
          opencode.native = {
            enable = true;
            test.enable = true;
          };
        }
      ];
      # First-install release: never bump it to "upgrade".
      system.stateVersion = "26.11";
    };
}
