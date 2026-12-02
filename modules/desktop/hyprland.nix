# Hyprland desktop: compositor. The compositor is a system package; the user-side
# configuration is the matching homeManager aspect (same name).
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.hyprland = _: {
    home-manager.sharedModules = [ hm.hyprland ];

    # Hyprland from nixpkgs (Hydra-cached, 0.57.x on 26.11). XWayland is on by default.
    # UWSM deliberately not used: Hyprland now manages hyprland-session.target /
    # graphical-session.target itself (home-manager writes the hyprland-session.target
    # unit; see the homeManager.hyprland aspect), and the Hyprland wiki calls UWSM
    # "for advanced users".
    # Brings xdg-desktop-portal-hyprland; the GTK portal (file pickers) is already pulled in.
    programs.hyprland.enable = true;

    environment.sessionVariables.NIXOS_OZONE_WL = "1"; # Electron/Chromium on Wayland
  };

  flake.modules.homeManager.hyprland = _: {
    wayland.windowManager.hyprland = {
      enable = true;
      # The NixOS module (the nixos.hyprland aspect) provides Hyprland + its portal.
      package = null;
      portalPackage = null;
      configType = "lua"; # default for home.stateVersion >= 26.05; explicit for clarity
      # Hyprland 0.57.2 itself imports the env and runs "systemctl --user start
      # hyprland-session.target" on startup (src/Compositor.cpp ~L806-814), but the
      # nixpkgs package only ships that unit under share/systemd/user, which is not on
      # the NixOS user unit path, so the start silently fails. HM's systemd.enable
      # writes ~/.config/systemd/user/hyprland-session.target (BindsTo
      # graphical-session.target) and adds the hl.on("hyprland.start") env-import
      # hook, so everything WantedBy=graphical-session.target (waybar, hypridle,
      # hyprpaper, cliphist, polkit agent) reliably starts.
      systemd.enable = true;
      extraConfig = builtins.readFile ./hyprland.lua;
    };
  };
}
