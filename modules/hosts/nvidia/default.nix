{ config, ... }:
let
  inherit (config.flake.modules) nixos;
in
{
  configurations.nixos.nvidia =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ nixos.workstation ];
      services.xserver.videoDrivers = [ "nvidia" ];
      environment.systemPackages = [ pkgs.nvtopPackages.nvidia ];
      # The monitor of hosts/amd (3440x1440, up to 175 Hz), here on DisplayPort. The connector's number depends on the
      # port used, and niri's other way to name a monitor needs its serial, so every DisplayPort gets the same block.
      # Without a rate, niri takes the highest. VRR only while a game is fullscreen: an OLED can flicker with it.
      home-manager.sharedModules = [
        {
          wayland.windowManager.niri.extraConfig =
            lib.concatMapStrings (n: ''
              output "DP-${toString n}" {
                  mode "3440x1440"
                  variable-refresh-rate on-demand=true
              }
            '') (lib.range 1 6)
            + ''
              window-rule {
                  match app-id=r#"^(steam_app_.*|gamescope)$"#

                  variable-refresh-rate "fullscreen-only"
              }
            '';
        }
      ];
      hardware.nvidia = {
        open = true; # driver >= 560 needs open modules; Turing or newer (Pascal needs false)
        powerManagement.enable = true; # preserve VRAM across suspend/resume
        # R595, not nixpkgs' R620: since 615.71.09 a login with two or more monitors can end in a black screen ("Flip
        # event timeout"), seen on this GPU's chip with 620.73.04 (NVIDIA/open-gpu-kernel-modules#1553, #1361).
        # Older drivers in nixpkgs lack the fix for CVE-2026-65152, which R595 has from this version. Go back to the
        # default once a release closes #1553. Nvidia tags no settings or persistenced for this version.
        package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
          version = "595.112.13";
          sha256_64bit = "sha256-eGve3LL+5T3KxifNve6aJfysUMesfGYLI5gzTCXMgz8=";
          openSha256 = "sha256-9n9MVztvpVGfCaJ5trPabAHq0ytU/lWpvaXULnauuW8=";
          settingsVersion = "595.45.04";
          settingsSha256 = "sha256-Y45pryyM+6ZTJyRaRF3LMKaiIWxB5gF5gGEEcQVr9nA=";
          persistencedVersion = "595.45.04";
          persistencedSha256 = "sha256-5FoeUaRRMBIPEWGy4Uo0Aho39KXmjzQsuAD9m/XkNpA=";
        };
      };
      # nixpkgs loads the driver only with services.xserver enabled; nvidia_drm gives niri a DRM device.
      # nvidia_uvm is left to the module, which loads it once udev has made the GPU's device nodes.
      boot.initrd.kernelModules = lib.optionals config.hardware.nvidia.enabled [
        "nvidia"
        "nvidia_modeset"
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

      # "NixOS (safe-graphics)" in the boot menu, for when the driver leaves the screen black: this same system with a
      # text login on the firmware's plain screen, to fix the config from and rebuild.
      specialisation.safe-graphics.configuration = {
        services.xserver.videoDrivers = lib.mkForce [ ]; # no Nvidia driver, in the initrd either
        services.greetd.enable = lib.mkForce false; # a getty takes tty1
        boot = {
          plymouth.enable = lib.mkForce false; # and with it `quiet`
          consoleLogLevel = 4;
          kernelParams = [ "nomodeset" ];
          blacklistedKernelModules = [
            "nouveau"
            "nova_core"
          ];
          loader.systemd-boot.sortKey = "nixos-safe"; # below every normal generation, which stay the default
        };
      };

      # First-install release: never bump it to "upgrade".
      system.stateVersion = "26.11";
    };
}
