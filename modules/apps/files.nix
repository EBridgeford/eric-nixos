# Removable media and file management: udisks2/gvfs on the system,
# udiskie auto-mounting the user's devices, Nautilus as the file manager.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.files = {
    home-manager.sharedModules = [ hm.files ];

    services.udisks2.enable = true;
    services.gvfs.enable = true;
  };

  flake.modules.homeManager.files = { pkgs, ... }: {
    # Removable media: udiskie mounts new devices and shows a tray icon only
    # while a device is present. Its user unit is bound to graphical-session.target.
    services.udiskie = {
      enable = true;
      automount = true;
      tray = "auto";
    };

    home.packages = [ pkgs.nautilus ];
  };
}
