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
        {
          # The monitor (3440x1440, up to 175 Hz) prefers 60 Hz over this host's HDMI. Without a rate, niri takes the
          # highest the connection offers, 100 Hz here. hosts/nvidia has the same monitor on DisplayPort.
          wayland.windowManager.niri.extraConfig = ''
            output "HDMI-A-1" {
                mode "3440x1440"
            }
          '';
        }
      ];
      # First-install release: never bump it to "upgrade".
      system.stateVersion = "26.11";
    };
}
