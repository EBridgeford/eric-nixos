# Colours and fonts (stylix), shared by the NixOS desktops and the Mac.
# The NixOS aspect adds cursor, icons and the dconf/pointer-cursor
# home-manager block; those targets are Linux-only.
{ inputs, ... }:
let
  # One colour scheme and font set for both platforms.
  theme =
    { pkgs, ... }:
    {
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
      };
    };
in
{
  flake.modules.nixos.stylix =
    { pkgs, ... }:
    {
      imports = [
        inputs.stylix.nixosModules.stylix
        theme
      ];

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

  # No cursor/icons/dconf on darwin: macOS has no GTK/hyprcursor target.
  # The system-level darwin module keeps autoEnable so fonts still install via
  # fonts.packages; only the home-manager side is narrowed.
  flake.modules.darwin.stylix = {
    imports = [
      inputs.stylix.darwinModules.stylix
      theme
    ];

    home-manager.sharedModules = [
      {
        # On the Mac only the CLI tools from homeManager.cli are themed.
        # autoEnable would also write GTK/Qt/X11, Vencord, blender, gdu, forge,
        # ... configs for apps that are not installed here.
        stylix.autoEnable = false;
        stylix.targets = {
          ghostty.enable = true;
          bat.enable = true;
          btop.enable = true;
          fzf.enable = true;
          tmux.enable = true;
          starship.enable = true;
          lazygit.enable = true;
          font-packages.enable = true;
        };
      }
    ];
  };
}
