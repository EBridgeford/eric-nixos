# Workflow helpers on top of desktop.nix: clipboard history with image previews, a keybind
# cheatsheet built from the live compositor, and the Hyprspace workspace overview plugin.
_: {
  flake.modules.homeManager.workstation =
    { pkgs, ... }:
    {
      # Rendered as hl.plugin.load(...) in the generated hyprland.lua; Hyprland >= 0.55 loads plugins that way.
      wayland.windowManager.hyprland.plugins = [ pkgs.hyprlandPlugins.hyprspace ];

      home.packages = with pkgs; [
        # cliphist history in fuzzel; image entries get thumbnails. SUPER+SHIFT+V in hyprland.lua.
        (writeShellApplication {
          name = "clip-menu";
          runtimeInputs = [
            cliphist
            fuzzel
            wl-clipboard
            imagemagick
            coreutils
          ];
          text = builtins.readFile ./desktop/clip-menu.sh;
        })
        # Reads hyprctl's live bind registry, so the Lua config needs no second list. SUPER+SLASH.
        (writeShellApplication {
          name = "keybinds";
          runtimeInputs = [
            fuzzel
            jq
          ];
          text = builtins.readFile ./desktop/keybinds.sh;
        })
      ];
    };
}
