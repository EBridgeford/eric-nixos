# Network, time zone, and locale.
{ config, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.networking = _: {
    networking.networkmanager.enable = true;
    time.timeZone = meta.timeZone;
    i18n.defaultLocale = "en_US.UTF-8";
  };
}
