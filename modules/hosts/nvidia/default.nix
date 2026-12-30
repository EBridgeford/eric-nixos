{ config, ... }:
{
  configurations.nixos.nvidia =
    { lib, pkgs, ... }:
    {
      imports = [ config.flake.modules.nixos.workstation ];
      services.xserver.videoDrivers = [ "nvidia" ];
      environment.systemPackages = [ pkgs.nvtopPackages.nvidia ];
      hardware.nvidia = {
        open = true; # driver >= 560 needs open modules; Turing or newer (Pascal needs false)
        powerManagement.enable = true; # preserve VRAM across suspend/resume
      };
      # nixpkgs loads the driver only with services.xserver enabled; nvidia_drm gives niri a DRM device.
      boot.initrd.kernelModules = [
        "nvidia"
        "nvidia_modeset"
        "nvidia_uvm"
        "nvidia_drm"
      ];
      # The module keeps these inside its PRIME wrapper; set them globally for libva/Mesa/GL.
      environment.sessionVariables = {
        LIBVA_DRIVER_NAME = lib.mkDefault "nvidia";
        __GLX_VENDOR_LIBRARY_NAME = lib.mkDefault "nvidia";
      };
      # Without this, niri's VRAM use grows toward 1 GiB: the driver keeps freed buffers in its pool.
      environment.etc."nvidia/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json".text =
        builtins.toJSON {
          rules = [
            {
              pattern = {
                feature = "procname";
                matches = "niri";
              };
              profile = "Limit Free Buffer Pool On Wayland Compositors";
            }
          ];
          profiles = [
            {
              name = "Limit Free Buffer Pool On Wayland Compositors";
              settings = [
                {
                  key = "GLVidHeapReuseRatio";
                  value = 0;
                }
              ];
            }
          ];
        };

      # First-install release: never bump it to "upgrade".
      system.stateVersion = "26.11";
    };
}
