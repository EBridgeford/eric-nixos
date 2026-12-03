# Single source of truth for colors, fonts, cursor and icons (stylix).
# Everything else (GTK, Qt, waybar, ghostty, fuzzel, swaync, bat, ...) reads from here.
{ inputs, ... }:
{
  flake.modules.nixos.stylix =
    { pkgs, ... }:
    {
      imports = [ inputs.stylix.nixosModules.stylix ];

      # hyprlock, hyprpaper, waybar and firefox are home-manager-only targets.
      home-manager.sharedModules = [
        {
          # Dark titlebars/apps that follow the GNOME setting.
          dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

          # stylix's cursor target sets only name/package/size; the gtk and
          # hyprcursor generators are separate switches and default to off.
          home.pointerCursor = {
            gtk.enable = true;
            hyprcursor.enable = true;
          };

          stylix.targets = {
            # Our own splash-free hyprpaper config and screenshot-based hyprlock
            # background stay hand-written.
            hyprpaper.enable = false;
            hyprlock.enable = false;
            # Only inject @define-color base00..base0F; keep our layout CSS.
            waybar.addCss = false;
            # Firefox is installed system-wide without per-profile theming, so
            # the target would have nothing to write to.
            firefox.enable = false;
          };
        }
      ];

      stylix = {
        enable = true;
        # Plain source file from stylix's own tinted-schemes input, not a
        # package output: evaluation needs no build (CI uses --no-build).
        base16Scheme = "${inputs.stylix.inputs.tinted-schemes}/base16/kanagawa.yaml";
        polarity = "dark";

        fonts = {
          monospace = {
            package = pkgs.nerd-fonts.jetbrains-mono;
            name = "JetBrainsMono Nerd Font";
          };
          sansSerif = {
            package = pkgs.noto-fonts;
            name = "Noto Sans";
          };
          serif = {
            package = pkgs.noto-fonts;
            name = "Noto Serif";
          };
          emoji = {
            package = pkgs.noto-fonts-color-emoji;
            name = "Noto Color Emoji";
          };
          sizes.terminal = 12;
        };

        cursor = {
          package = pkgs.bibata-cursors;
          name = "Bibata-Modern-Classic";
          size = 24;
        };

        icons = {
          enable = true;
          package = pkgs.papirus-icon-theme;
          dark = "Papirus-Dark";
          light = "Papirus";
        };
      };
    };
}
