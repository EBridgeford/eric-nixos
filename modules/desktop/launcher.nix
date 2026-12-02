# Application launcher (fuzzel) and the powermenu script bound to SUPER+SHIFT+E.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.launcher = _: {
    home-manager.sharedModules = [ hm.launcher ];
  };

  flake.modules.homeManager.launcher = { pkgs, ... }: {
    programs.fuzzel = {
      enable = true;
      # Font and colors come from the stylix target.
      settings.main.terminal = "ghostty -e";
    };

    home.packages = [
      # Fed to SUPER+SHIFT+E (bound in hyprland.lua). hyprctl is resolved from the
      # system PATH because the Hyprland package is installed system-wide.
      (pkgs.writeShellScriptBin "powermenu" ''
        choice=$(printf '%s\n' "Lock" "Logout" "Suspend" "Reboot" "Shutdown" \
          | ${pkgs.fuzzel}/bin/fuzzel --dmenu --prompt "power> ")

        case "$choice" in
          Lock) loginctl lock-session ;;
          Logout) hyprctl dispatch 'hl.dsp.exit()' ;;
          Suspend) systemctl suspend ;;
          Reboot) systemctl reboot ;;
          Shutdown) systemctl poweroff ;;
        esac
      '')
    ];
  };
}
