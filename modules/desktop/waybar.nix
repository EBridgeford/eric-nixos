# Status bar. Runs as a systemd user service bound to graphical-session.target.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.waybar = _: {
    home-manager.sharedModules = [ hm.waybar ];
  };

  flake.modules.homeManager.waybar = _: {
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
      # Compact Kanagawa-ish dark bar. Workspace buttons get a filled active
      # state so the focused workspace is obvious at a glance.
      style = ''
        * {
          font-family: "JetBrainsMono Nerd Font";
          font-size: 13px;
          border: none;
          border-radius: 0;
          min-height: 0;
        }

        window#waybar {
          background: #1f1f28;
          color: #dcd7ba;
          border-bottom: 1px solid #2a2a37;
        }

        #workspaces button {
          padding: 0 8px;
          margin: 3px 2px;
          border-radius: 4px;
          color: #c8c093;
          background: transparent;
        }

        #workspaces button:hover {
          background: #2a2a37;
          color: #dcd7ba;
        }

        #workspaces button.active {
          background: #2d4f67;
          color: #dcd7ba;
          font-weight: bold;
        }

        #workspaces button.urgent {
          background: #e46876;
          color: #1f1f28;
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
          color: #dcd7ba;
        }

        #clock {
          color: #7e9cd8;
          font-weight: bold;
        }

        #pulseaudio.muted {
          color: #727169;
        }

        #network.disconnected {
          color: #e46876;
        }

        #bluetooth.disabled,
        #bluetooth.off {
          color: #727169;
        }

        #cpu {
          color: #e6c384;
        }

        #memory {
          color: #98bb6c;
        }

        #custom-power {
          color: #e46876;
          font-size: 16px;
          padding: 0 12px;
        }

        #custom-power:hover {
          background: #2a2a37;
        }
      '';
    };
  };
}
