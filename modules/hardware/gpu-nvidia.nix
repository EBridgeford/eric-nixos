# Nvidia discrete GPU host (nixpkgs 26.11 driver module).
# Deliberately stays on the default kernel: out-of-tree nvidia modules lag linuxPackages_latest.
_: {
  flake.modules.nixos.gpu-nvidia =
    { lib, pkgs, ... }:
    {
      # Still the switch that enables hardware.nvidia, even on a Wayland-only system.
      services.xserver.videoDrivers = [ "nvidia" ];

      hardware.nvidia = {
        # Must be set explicitly for driver >= 560. true = open kernel modules,
        # recommended for Turing (RTX 20xx / GTX 16xx) and newer. This card is Turing+.
        # (Pascal / GTX 10xx or older would need open = false.)
        open = true;
        modesetting.enable = true; # default for >= 535; explicit for clarity
        powerManagement.enable = true; # preserve VRAM across suspend/resume
        # Do NOT enable powerManagement.finegrained: laptop PRIME offload only.
        nvidiaSettings = true;
      };
      # The nixpkgs module only adds these when services.xserver.enable is true
      # (nvidia.nix:896 on 26.11). Hyprland is Wayland-only, so load them ourselves;
      # without nvidia_drm there is no DRM device for Hyprland to start on.
      boot.kernelModules = [
        "nvidia"
        "nvidia_modeset"
        "nvidia_drm"
      ];
      # Early KMS: load the driver in the initrd so Plymouth and greetd get a DRM
      # framebuffer at the native resolution instead of efifb. boot.extraModulePackages
      # (the open modules) already ships these, so the initrd loads them by name.
      boot.initrd.kernelModules = [
        "nvidia"
        "nvidia_modeset"
        "nvidia_uvm"
        "nvidia_drm"
      ];

      # VA-API (nvidia-vaapi-driver) is added automatically by the module.
      # The module renders modeset/fbdev (nvidia-drm.modeset=1 fbdev=1) into
      # boot.extraModprobeConfig, so no kernelParams are needed here.
      # Environment the nixpkgs module does not set globally (it only exports
      # __GLX_VENDOR_LIBRARY_NAME inside the PRIME offload wrapper): tell
      # libva/Mesa/GL to use NVIDIA, and nvidia-vaapi-driver to use direct
      # backend instead of the (missing) X11/NVENC path.
      # Hyprland itself needs no other NVIDIA env vars; for cursor glitches see
      # modules/desktop/hyprland.lua.
      environment.sessionVariables = {
        LIBVA_DRIVER_NAME = lib.mkDefault "nvidia";
        __GLX_VENDOR_LIBRARY_NAME = lib.mkDefault "nvidia";
        NVD_BACKEND = lib.mkDefault "direct";
      };

      # Hyprland HDR guard on this host only: driver 620 has reports of black
      # screens when Hyprland auto-switches to HDR for fullscreen content.
      # settings.config renders as hl.config({...}); Hyprland's key is render:cm_auto_hdr.
      home-manager.sharedModules = [
        {
          wayland.windowManager.hyprland.settings.config.render.cm_auto_hdr = 0;
        }
      ];

      environment.systemPackages = [ pkgs.nvtopPackages.nvidia ];

      # Later, for gaming:
      # programs.steam.enable = true;
      # programs.gamemode.enable = true;
    };
}
