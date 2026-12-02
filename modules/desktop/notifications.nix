# Desktop notifications.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.notifications = _: {
    home-manager.sharedModules = [ hm.notifications ];
  };

  flake.modules.homeManager.notifications = _: {
    services.mako = {
      enable = true;
      settings.default-timeout = 5000;
    };
  };
}
