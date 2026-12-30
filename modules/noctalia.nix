# The Noctalia shell: bar, launcher, notifications, lock, idle, wallpaper, night light, clipboard and polkit agent.
_: {
  flake.modules.homeManager.workstation =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      colors = config.lib.stylix.colors.withHashtag;
      wallpapers = pkgs.callPackage ./_desktop/wallpapers.nix { inherit colors; };

      # The shell can restart behind the lock screen. Put the lock back up so it cannot leave a dead session.
      relock = pkgs.writeShellApplication {
        name = "noctalia-relock";
        runtimeInputs = [
          pkgs.systemd
          config.programs.noctalia.package
        ];
        text = ''
          locked=$(loginctl show-session "''${XDG_SESSION_ID:-}" -p LockedHint --value 2>/dev/null || true)
          if [ "$locked" = yes ]; then
            noctalia msg session lock
          fi
        '';
      };
    in
    {
      programs.noctalia = {
        enable = true;
        systemd.enable = true;

        customPalettes.stylix.dark = {
          # Stylix's hover is bright cyan, which flashes on every pointer move.
          mHover = lib.mkForce colors.base02;
          mOnHover = lib.mkForce colors.base05;
          # The violet secondary is loud on every chip; a muted grey keeps it quiet.
          mSecondary = lib.mkForce colors.base04;
          mOnSecondary = lib.mkForce colors.base00;
        };

        settings = {
          shell = {
            # Declared here, so there is nothing to set up on first run.
            setup_wizard_enabled = false;
            # Apps the shell starts survive a shell restart.
            launch_apps_as_systemd_services = true;
            polkit_agent = true;
            telemetry_enabled = false;
            offline_mode = true;
            niri_overview_type_to_launch_enabled = true;
            niri_overview_close_on_launch_enabled = true;
            animation.speed = 0.9;
            shadow.alpha = 0.3;
            panel.transparency_mode = "soft";
            launcher.fetch_exchange_rates = false;
            screenshot.directory = "~/Pictures/Screenshots";
            # The default actions, without the red Shut down button.
            session.actions = map (action: { inherit action; }) [
              "lock"
              "logout"
              "lock_and_suspend"
              "reboot"
              "shutdown"
            ];
          };

          # No network calls the user did not ask for. The palette catalogue is fetched at every start unless
          # offline_mode is on; the cost is album art and notification images served over HTTP.
          weather.enabled = false;
          location.auto_locate = false;
          theme.templates.enable_community_templates = false;
          # Without these it clones two plugin repositories at the first start, offline_mode or not.
          plugins = {
            auto_update = "none";
            source = [ ];
          };

          bar.main = {
            layer = "top";
            position = "top";
            thickness = 32;
            margin_edge = 8;
            margin_ends = 12;
            radius = 12;
            background_opacity = config.stylix.opacity.desktop;
            compositor_blur = true;
            shadow = true;
            widget_spacing = 12;
            start = [
              "workspaces"
              "active_window"
            ];
            center = [ "clock" ];
            end = [
              "media"
              "tray"
              "cpu"
              "cpu-temp"
              "ram"
              "network"
              "bluetooth"
              "volume"
              "notifications"
              "control-center"
              "session"
            ];
          };

          widget = {
            workspaces = {
              style = "minimal";
              label_source = "id";
              # Only the focused workspace takes the accent.
              focused_color = "primary";
              occupied_color = "on_surface_variant";
              empty_color = "outline_variant";
            };
            active_window = {
              display = "text_only";
              color = "on_surface_variant";
            };
            clock.format = "{:%a %b %d  %H:%M}";
            media.hide_when_no_media = true;
            cpu = {
              type = "sysmon";
              stat = "cpu_usage";
              peek = true;
            };
            "cpu-temp" = {
              type = "sysmon";
              stat = "cpu_temp";
              peek = true;
            };
            ram = {
              type = "sysmon";
              stat = "ram_used";
              peek = true;
            };
            network.show_label = false;
          };

          notification = {
            position = "top_right";
            # Below the bar: its margin plus its thickness, with a small gap.
            offset_x = 12;
            offset_y = 48;
          };

          osd.position = "bottom_center";

          wallpaper = {
            enabled = true;
            directory = "${wallpapers}";
            fill_mode = "crop";
            transition = [ "fade" ];
            transition_duration = 3000;
            default.path = "${wallpapers}/dusk.png";
            automation = {
              enabled = true;
              interval_seconds = 1800;
              order = "random";
            };
          };

          backdrop.enabled = true;

          lockscreen = {
            enabled = true;
            # logind gives five seconds before sleep, so the lock has to be up within that.
            lock_before_suspend = true;
            transition = [ "fade" ];
            transition_duration = 600;
            blurred_desktop = false;
            blur_intensity = 0.6;
            tint_intensity = 0.4;
          };

          idle = {
            behavior_order = [
              "lock"
              "screen-off"
            ];
            # Any input during the fade cancels the timeout.
            pre_action_fade_seconds = 3;
            behavior = {
              lock = {
                enabled = true;
                timeout = 600;
                action = "lock";
              };
              "screen-off" = {
                enabled = true;
                timeout = 900;
                action = "screen_off";
              };
            };
          };

          nightlight = {
            enabled = true;
            temperature_day = 6500;
            temperature_night = 4500;
          };
          location = {
            custom_schedule = true;
            sunset = "21:00";
            sunrise = "07:00";
          };

          dock.enabled = false;
          desktop_widgets.enabled = false;
          audio.enable_sounds = false;
          calendar.enabled = false;

          control_center.shortcuts = map (type: { inherit type; }) [
            "wifi"
            "bluetooth"
            "nightlight"
            "notification"
            "caffeine"
            "power_profile"
          ];

          hooks.started = lib.getExe relock;
        };
      };

      systemd.user.services.noctalia.Service = {
        # A shell that dies behind the lock comes back at once rather than after systemd's back-off.
        Restart = lib.mkForce "always";
        RestartSec = 1;
      };
    };
}
