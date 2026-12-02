# System dconf service plus the cursor sub-targets stylix does not set.
# Palette, GTK/Qt themes, cursor name/package/size and icons come from
# modules/desktop/stylix.nix; anything hand-written here would fight it.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.theme = _: {
    home-manager.sharedModules = [ hm.theme ];

    programs.dconf.enable = true;
  };

  flake.modules.homeManager.theme = _: {
    dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

    # stylix's cursor target sets name/package/size; the gtk and hyprcursor
    # generators are separate switches and default to off.
    home.pointerCursor = {
      gtk.enable = true;
      hyprcursor.enable = true;
    };
  };
}
