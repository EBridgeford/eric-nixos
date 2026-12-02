# Screen lock and idle management.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.lock = _: {
    home-manager.sharedModules = [ hm.lock ];
  };

  flake.modules.homeManager.lock = _: {
    programs.hyprlock = {
      enable = true;
      settings = {
        general.hide_cursor = true;
        background = [
          {
            monitor = "";
            path = "screenshot";
            # Used when the screenshot cannot be captured; also tints failures.
            color = "rgb(31, 31, 40)";
            blur_passes = 3;
            blur_size = 8;
          }
        ];
        label = [
          {
            monitor = "";
            text = "$TIME";
            font_family = "JetBrainsMono Nerd Font";
            font_size = 96;
            color = "rgb(220, 215, 186)";
            position = "0, 100";
            halign = "center";
            valign = "center";
          }
          {
            monitor = "";
            text = "cmd[update:60000] date +'%A, %B %d'";
            font_family = "JetBrainsMono Nerd Font";
            font_size = 22;
            color = "rgb(126, 156, 216)";
            position = "0, 20";
            halign = "center";
            valign = "center";
          }
        ];
        input-field = [
          {
            monitor = "";
            size = "250, 50";
            position = "0, -80";
            fade_on_empty = false;
          }
        ];
      };
    };

    services.hypridle = {
      enable = true;
      settings = {
        general = {
          lock_cmd = "pidof hyprlock || hyprlock";
          before_sleep_cmd = "loginctl lock-session";
          after_sleep_cmd = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
        };
        listener = [
          {
            timeout = 600;
            on-timeout = "loginctl lock-session";
          }
          {
            timeout = 900;
            on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
            on-resume = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
          }
          # Desktop: no auto-suspend. Uncomment if wanted:
          # { timeout = 3600; on-timeout = "systemctl suspend"; }
        ];
      };
    };
  };
}
