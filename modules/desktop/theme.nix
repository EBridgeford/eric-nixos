# Dark GTK/Qt-ish look, cursor, icons, and the system dconf service.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.theme = _: {
    home-manager.sharedModules = [ hm.theme ];

    programs.dconf.enable = true;
  };

  flake.modules.homeManager.theme = { pkgs, ... }: {
    gtk = {
      enable = true;
      theme = {
        name = "Adwaita-dark";
        package = pkgs.gnome-themes-extra;
      };
      iconTheme = {
        name = "Papirus-Dark";
        package = pkgs.papirus-icon-theme;
      };
    };
    dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
    qt = {
      enable = true;
      platformTheme.name = "adwaita";
      style.name = "adwaita-dark";
    };
    home.pointerCursor = {
      enable = true;
      name = "Bibata-Modern-Classic";
      package = pkgs.bibata-cursors;
      size = 24;
      gtk.enable = true;
      hyprcursor.enable = true;
    };
  };
}
