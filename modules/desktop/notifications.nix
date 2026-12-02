# Desktop notifications (swaync).
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.notifications = _: {
    home-manager.sharedModules = [ hm.notifications ];
  };

  flake.modules.homeManager.notifications = _: {
    services.swaync = {
      enable = true;
      settings = {
        positionX = "right";
        positionY = "top";
        control-center-margin-top = 8;
        control-center-margin-right = 8;
        timeout = 5;
        timeout-low = 3;
        timeout-critical = 0;
        fit-to-screen = true;
        hide-on-clear = true;
        widgets = [
          "title"
          "dnd"
          "notifications"
          "mpris"
        ];
      };
    };
  };
}
