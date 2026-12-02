# Status bar. Runs as a systemd user service bound to graphical-session.target.
# Colors come from stylix's @define-color base00..base0F block (addCss = false),
# so the CSS below only uses those names.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.waybar = _: {
    home-manager.sharedModules = [ hm.waybar ];
  };

  flake.modules.homeManager.waybar =
    { lib, ... }:
    {
      programs.waybar = {
        enable = true;
        systemd.enable = true;
        settings.main = {
          layer = "top";
          position = "top";
          height = 28;
          modules-left = [ "hyprland/workspaces" ];
          modules-center = [ "clock" ];
          modules-right = [
            "tray"
            "pulseaudio"
            "network"
            "bluetooth"
            "cpu"
            "memory"
            "custom/power"
          ];
          clock.format = "{:%a %b %d  %H:%M}";
          pulseaudio = {
            format = "{icon}  {volume}%";
            format-muted = "󰝟  muted";
            format-icons = [
              "󰕿"
              "󰖀"
              "󰕾"
            ];
            on-click = "pavucontrol";
          };
          network = {
            format-wifi = "󰤨  {essid}";
            format-ethernet = "󰈀  eth";
            format-disconnected = "󰤭  offline";
            on-click = "ghostty -e nmtui";
          };
          bluetooth = {
            format = "󰂯  {status}";
            format-connected = "󰂱  {device_alias}";
            format-disabled = "󰂲  off";
            on-click = "blueman-manager";
          };
          cpu.format = "  {usage}%";
          memory.format = "  {used:0.1f}G";
          "custom/power" = {
            format = "⏻";
            on-click = "powermenu";
            tooltip = false;
          };
        };
        # Compact Kanagawa dark bar. Workspace buttons get a filled active
        # state so the focused workspace is obvious at a glance. mkAfter keeps
        # our rules below stylix's @define-color declarations.
        style = lib.mkAfter ''
          * {
            border: none;
            border-radius: 0;
            min-height: 0;
          }

          window#waybar {
            background: @base00;
            color: @base05;
            border-bottom: 1px solid @base01;
          }

          #workspaces button {
            padding: 0 8px;
            margin: 3px 2px;
            border-radius: 4px;
            color: @base04;
            background: transparent;
          }

          #workspaces button:hover {
            background: @base01;
            color: @base05;
          }

          #workspaces button.active {
            background: @base02;
            color: @base05;
            font-weight: bold;
          }

          #workspaces button.urgent {
            background: @base08;
            color: @base00;
          }

          #clock,
          #tray,
          #pulseaudio,
          #network,
          #bluetooth,
          #cpu,
          #memory,
          #custom-power {
            padding: 0 9px;
            margin: 3px 0;
            color: @base05;
          }

          #clock {
            color: @base0D;
            font-weight: bold;
          }

          #pulseaudio.muted {
            color: @base03;
          }

          #network.disconnected {
            color: @base08;
          }

          #bluetooth.disabled,
          #bluetooth.off {
            color: @base03;
          }

          #cpu {
            color: @base0A;
          }

          #memory {
            color: @base0B;
          }

          #custom-power {
            color: @base08;
            font-size: 16px;
            padding: 0 12px;
          }

          #custom-power:hover {
            background: @base01;
          }
        '';
      };
    };
}
