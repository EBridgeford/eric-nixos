# Status bar, bound to graphical-session.target. Colour names come from stylix's
# @define-color base00..base0F block (its CSS injection is off), so only those are used.
_: {
  flake.modules.nixos.workstation.home-manager.sharedModules = [
    (
      { config, lib, ... }:
      {
        programs.waybar = {
          enable = true;
          systemd.enable = true;
          settings.main = {
            layer = "top";
            position = "top";
            height = 28;
            modules-left = [
              "hyprland/workspaces"
              "hyprland/window"
            ];
            modules-center = [ "clock" ];
            modules-right = [
              "mpris"
              "tray"
              "pulseaudio"
              "network"
              "bluetooth"
              "temperature"
              "cpu"
              "memory"
              "custom/power"
            ];
            "hyprland/workspaces" = {
              format = "{icon}";
              format-icons = {
                "1" = "1";
                "2" = "2";
                "3" = "3";
                "4" = "4";
                "5" = "5";
                default = "•";
              };
              # 1-5 on every output; the live workspace replaces the placeholder.
              persistent-workspaces."*" = [
                "1"
                "2"
                "3"
                "4"
                "5"
              ];
            };
            "hyprland/window" = {
              format = "{}";
              max-length = 50;
              separate-outputs = true;
              tooltip = false;
            };
            tray = {
              icon-size = 16;
              spacing = 8;
            };
            # Waybar 0.16 has no scroll handlers on mpris, so buttons do prev/next.
            mpris = {
              format = "{player_icon}  {dynamic}";
              format-paused = "{status_icon}  <i>{dynamic}</i>";
              player-icons.default = "󰎆";
              status-icons = {
                playing = "󰏦";
                paused = "󰏤";
              };
              title-len = 40;
              dynamic-len = 50;
              tooltip-format = "{player} ({status})\n{artist} — {title}";
            };
            clock = {
              format = "{:%a %b %d  %H:%M}";
              tooltip-format = "<tt>{calendar}</tt>";
              calendar = {
                mode = "month";
                weeks-pos = "right";
                iso8601 = true;
              };
              actions.on-click-right = "mode";
            };
            # k10temp (PCI 0000:00:18.3 on AMD family 17h+); falls back to
            # thermal_zone0 when absent (e.g. in the VM), never errors.
            temperature = {
              hwmon-path-abs = "/sys/devices/pci0000:00/0000:00:18.3/hwmon";
              input-filename = "temp1_input";
              interval = 5;
              warning-threshold = 85;
              critical-threshold = 95;
              format = "󰔏  {temperatureC}°";
              format-warning = "󰔏  {temperatureC}°";
              format-critical = "󰔏  {temperatureC}°";
              tooltip-format = "CPU {temperatureC}°C";
            };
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
            cpu.format = "󰻠  {usage}%";
            memory.format = "󰍛  {used:0.1f}G";
            "custom/power" = {
              format = "⏻";
              on-click = "powermenu";
              tooltip = false;
            };
          };
          # Compact Kanagawa bar; mkAfter puts these rules below stylix's @define-color block. The bar
          # background takes stylix.opacity.desktop so the blur-waybar layer rule in hyprland.lua shows.
          style = lib.mkAfter ''
            * { border: none; border-radius: 0; min-height: 0; }
            window#waybar { background: alpha(@base00, ${toString config.stylix.opacity.desktop}); color: @base05; border-bottom: 1px solid @base01; }
            #workspaces button { padding: 0 9px; margin: 3px 1px; border-radius: 4px; color: @base04; background: transparent; }
            #workspaces button:hover { background: @base01; color: @base05; }
            #workspaces button.active { background: @base02; color: @base05; font-weight: bold; }
            #workspaces button.urgent { background: @base08; color: @base00; }
            #workspaces button.empty { color: @base03; }
            #clock, #tray, #pulseaudio, #network, #bluetooth, #temperature, #cpu, #memory, #mpris, #window, #custom-power { padding: 0 9px; margin: 3px 0; color: @base05; }
            #clock { color: @base0D; font-weight: bold; }
            #window { color: @base04; }
            window#waybar.empty #window { padding: 0; }
            #mpris { color: @base0C; }
            #mpris.paused { color: @base03; }
            #pulseaudio.muted { color: @base03; }
            #network.disconnected { color: @base08; }
            #bluetooth.disabled, #bluetooth.off { color: @base03; }
            #temperature { color: @base0A; }
            #temperature.warning { color: @base09; }
            #temperature.critical { color: @base08; font-weight: bold; }
            #cpu { color: @base0A; }
            #memory { color: @base0B; }
            #custom-power { color: @base08; font-size: 16px; padding: 0 12px; }
            #custom-power:hover { background: @base01; }
          '';
        };
      }
    )
  ];
}
