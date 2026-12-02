# Desktop session helpers: polkit agent, clipboard history, screenshots, media keys.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.session-utils = _: {
    home-manager.sharedModules = [ hm.session-utils ];
  };

  flake.modules.homeManager.session-utils = { pkgs, ... }: {
    services.hyprpolkitagent.enable = true;
    services.cliphist.enable = true;

    home.packages = with pkgs; [
      hyprshot
      grim
      slurp
      wl-clipboard
      playerctl
      brightnessctl
    ];

    xdg.userDirs = {
      enable = true;
      createDirectories = true;
    };
  };
}
