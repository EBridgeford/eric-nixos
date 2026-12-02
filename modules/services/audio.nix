# PipeWire audio stack (system) and the volume GUI (home).
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.audio = {
    home-manager.sharedModules = [ hm.audio ];

    # Realtime scheduling for PipeWire / WirePlumber.
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      wireplumber.enable = true;
    };
  };

  flake.modules.homeManager.audio = { pkgs, ... }: {
    home.packages = [ pkgs.pavucontrol ];
  };
}
