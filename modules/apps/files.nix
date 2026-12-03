# Removable media and file management: udisks2/gvfs on the system,
# udiskie auto-mounting the user's devices, Nautilus as the file manager.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
  inherit (config) meta;
in
{
  flake.modules.nixos.files = {
    home-manager.sharedModules = [ hm.files ];

    services.udisks2.enable = true;
    services.gvfs.enable = true;

    # Home-manager activation applies dconf settings under a temporary D-Bus
    # session; GIO there would autostart gvfsd/gvfsd-fuse on that throwaway bus,
    # and gvfsd-fuse then crashes or lingers holding ~/.gvfs. Pin VFS to local
    # for activation only; the real desktop session still uses gvfs.
    systemd.services."home-manager-${meta.username}".environment.GIO_USE_VFS = "local";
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
