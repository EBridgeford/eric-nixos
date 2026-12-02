# Wallpaper daemon.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.wallpaper = _: {
    home-manager.sharedModules = [ hm.wallpaper ];
  };

  flake.modules.homeManager.wallpaper =
    { pkgs, ... }:
    let
      wallpaper = pkgs.nixos-artwork.wallpapers.nineish-dark-gray.gnomeFilePath;
    in
    {
      services.hyprpaper = {
        enable = true;
        settings = {
          splash = false;
          # hyprpaper >= 0.8 dropped the `preload` key and exits on unknown keys
          # with throwAllErrors. "*" is the wildcard preferred by WallpaperMatcher.
          wallpaper = [
            {
              monitor = "*";
              path = wallpaper;
              fit_mode = "cover";
            }
          ];
        };
      };
    };
}
