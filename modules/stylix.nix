{ inputs, ... }:
let
  font = package: name: { inherit package name; };
  # Shared by NixOS and nix-darwin.
  theme =
    { pkgs, ... }:
    {
      stylix = {
        enable = true;
        # Plain file from stylix's tinted-schemes input: evaluation needs no build.
        base16Scheme = "${inputs.stylix.inputs.tinted-schemes}/base16/kanagawa.yaml";
        polarity = "dark";
        fonts = {
          monospace = font pkgs.nerd-fonts.jetbrains-mono "JetBrainsMono Nerd Font";
          sansSerif = font pkgs.noto-fonts "Noto Sans";
          serif = font pkgs.noto-fonts "Noto Serif";
          emoji = font pkgs.noto-fonts-color-emoji "Noto Color Emoji";
          sizes.terminal = 12;
        };
      };
    };
in
{
  flake.modules.nixos.workstation =
    { pkgs, ... }:
    {
      imports = [
        inputs.stylix.nixosModules.stylix
        theme
      ];
      stylix.cursor = {
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Classic";
        size = 24;
      };
      # Translucent bar and launcher/notifications so the blur layer rules in hyprland.lua show.
      stylix.opacity = {
        desktop = 0.85;
        popups = 0.85;
      };
      stylix.icons = {
        enable = true;
        package = pkgs.papirus-icon-theme;
        dark = "Papirus-Dark";
        light = "Papirus";
      };
    };

  # Linux-only home-manager half; modules/system.nix imports homeManager.workstation for the NixOS user.
  flake.modules.homeManager.workstation = {
    dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
    # The cursor target sets name/package/size; gtk and hyprcursor generators default off.
    home.pointerCursor.gtk.enable = true;
    home.pointerCursor.hyprcursor.enable = true;
    stylix.targets = {
      # wpaperd and hyprlock are hand-configured; never let stylix set a path for either.
      wpaperd.enable = false;
      hyprlock.enable = false;
      # Only @define-color base00..base0F; keep our layout CSS.
      waybar.addCss = false;
      # Firefox is installed system-wide without per-profile theming.
      firefox.enable = false;
    };
  };

  flake.modules.darwin.macbook = {
    imports = [
      inputs.stylix.darwinModules.stylix
      theme
    ];
    home-manager.sharedModules = [
      {
        # macOS has no GTK/Qt/X11 targets; autoEnable would theme apps not installed here.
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
