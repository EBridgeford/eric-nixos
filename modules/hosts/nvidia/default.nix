{ config, ... }:
{
  configurations.nixos.nvidia =
    { lib, pkgs, ... }:
    {
      imports = [ config.flake.modules.nixos.workstation ];
      services.xserver.videoDrivers = [ "nvidia" ];
      environment.systemPackages = [ pkgs.nvtopPackages.nvidia ];
      hardware.nvidia = {
        open = true; # required for driver >= 560; Turing or newer (Pascal would need false)
        powerManagement.enable = true; # preserve VRAM across suspend/resume
      };
      # The nixpkgs module loads the driver only when services.xserver.enable is set; without nvidia_drm Hyprland has no DRM device.
      boot.initrd.kernelModules = [
        "nvidia"
        "nvidia_modeset"
        "nvidia_uvm"
        "nvidia_drm"
      ];

      # The module keeps these inside its PRIME offload wrapper; set them globally for libva/Mesa/GL.
      environment.sessionVariables = {
        LIBVA_DRIVER_NAME = lib.mkDefault "nvidia";
        __GLX_VENDOR_LIBRARY_NAME = lib.mkDefault "nvidia";
      };

      # Hyprland HDR guard on this host only: driver 620 has black screens when it auto-switches to HDR.
      home-manager.sharedModules = [
        { wayland.windowManager.hyprland.settings.config.render.cm_auto_hdr = 0; }
      ];

      # Release this machine was FIRST installed with. Never bump it to "upgrade".
      system.stateVersion = "26.11";
    };
}
