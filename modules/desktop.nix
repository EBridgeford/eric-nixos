# Hyprland session: greetd login, boot splash, lock and idle, notifications, wallpaper, overview
# plugin and session helpers (scripts in ./scripts). The compositor config is modules/hyprland.lua.
_: {
  flake.modules.nixos.workstation =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      # UWSM is deliberately not used: Hyprland handles XWayland and its own session target.
      programs.hyprland.enable = true;
      environment.sessionVariables.NIXOS_OZONE_WL = "1"; # Electron/Chromium on Wayland

      # tuigreet on tty1; --remember-session pre-selects the last session.
      services.greetd = {
        enable = true;
        useTextGreeter = true;
        # ANSI names rather than hex, so the greeter follows the terminal palette (Kanagawa via stylix).
        # greetd runs this line through /bin/sh, hence the quotes around the theme.
        settings.default_session.command = "${lib.getExe' pkgs.tuigreet "tuigreet"} --time --remember --remember-session --asterisks --theme 'border=blue;text=white;prompt=blue;time=cyan;action=blue;button=yellow;input=white' --greeting eric-nixos --cmd ${lib.getExe' config.programs.hyprland.package "start-hyprland"}";
      };

      # The splash theme comes from stylix; a third-party plymouth theme would only fight it.
      boot = {
        plymouth.enable = true;
        consoleLogLevel = lib.mkDefault 3; # quiet boot; the VM test overrides it
        kernelParams = [
          "quiet"
          "udev.log_priority=3"
          "rd.systemd.show_status=auto"
        ];
      };
    };

  flake.modules.homeManager.workstation =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.lib.stylix) colors;
      # base00..base0F from the stylix scheme as a Lua table, prepended to hyprland.lua.
      palettePreamble = ''
        -- Generated from the stylix base16 palette (modules/desktop.nix); hex without '#'.
        local palette = {
        ${lib.concatMapStringsSep "\n" (n: "  ${n} = \"${colors.${n}}\",") (
          builtins.filter (n: builtins.match "base0[0-9A-F]" n != null) (builtins.attrNames colors)
        )}
        }

      '';
      font = config.stylix.fonts.monospace.name;
      rgb = name: "rgb(${colors.${name}})";
      lock = "loginctl lock-session";
      nmcli = lib.getExe' pkgs.networkmanager "nmcli";
      bluetoothctl = lib.getExe' pkgs.bluez "bluetoothctl";
      # A swaync switch: on/off run when toggled; status is a shell test for the switch's state.
      toggle = label: on: off: status: {
        inherit label;
        type = "toggle";
        active = true;
        command = "sh -c '[[ $SWAYNC_TOGGLE_STATE == true ]] && ${on} || ${off}'";
        update-command = "sh -c '${status} && echo true || echo false'";
      };

      # Dark, mostly ink/blue/grey wallpapers that sit well under the Kanagawa scheme.
      wallpaperDir = pkgs.linkFarm "kanagawa-wallpapers" (
        map
          (name: {
            name = "${name}.png";
            path = pkgs.nixos-artwork.wallpapers.${name}.gnomeFilePath;
          })
          [
            "nineish-dark-gray"
            "simple-dark-gray"
            "gradient-grey"
            "mosaic-blue"
            "binary-blue"
            "dracula"
          ]
      );

      # Set while hypridle holds the outputs off, cleared by whatever turns them on. lock-dpms-guard
      # re-disables a re-added output only while it is set: a monitor that reconnects on input wake
      # would otherwise be switched straight back off and the lock screen never shows.
      dpmsFlag = "\${XDG_RUNTIME_DIR:?}/dpms-idle-off";
      dpms =
        name: flagCmd: action:
        pkgs.writeShellApplication {
          inherit name;
          runtimeInputs = [
            pkgs.hyprland
            pkgs.coreutils
          ];
          text = ''
            ${flagCmd}
            hyprctl dispatch 'hl.dsp.dpms({ action = "${action}" })'
          '';
        };
      dpmsIdleOff = dpms "dpms-idle-off" ''touch "${dpmsFlag}"'' "disable";
      dpmsOn = dpms "dpms-on" ''rm -f "${dpmsFlag}"'' "enable";

      # Session helpers that run for as long as the graphical session does.
      sessionService = description: service: {
        Unit = {
          Description = description;
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
        Service = {
          Restart = "on-failure";
          RestartSec = 5;
        }
        // service;
      };
    in
    {
      wayland.windowManager.hyprland = {
        enable = true;
        package = null; # the NixOS module provides Hyprland and its portal
        portalPackage = null;
        configType = "lua";
        # Writes hyprland-session.target, which the package leaves off the NixOS user unit path.
        systemd.enable = true;
        extraConfig = palettePreamble + builtins.readFile ./hyprland.lua;
      };

      programs = {
        fuzzel = {
          enable = true;
          # Font and colours from stylix; the box is a launcher-sized card with the hyprland.lua radius.
          settings = {
            main = {
              terminal = "ghostty -e";
              font = lib.mkForce "${font}:size=12"; # stylix sets the sans font here
              prompt = "❯  ";
              width = 50;
              lines = 12;
              horizontal-pad = 20;
              vertical-pad = 12;
              inner-pad = 8;
            };
            border = {
              width = 2;
              radius = 6;
            };
          };
        };

        hyprlock = {
          enable = true;
          settings = {
            general = {
              hide_cursor = true;
              ignore_empty_input = true;
            };
            background = [
              {
                monitor = "";
                path = "screenshot";
                color = rgb "base00"; # fallback if the screenshot fails
                blur_passes = 3;
                blur_size = 8;
              }
            ];
            label = [
              {
                monitor = "";
                text = "$TIME";
                font_family = font;
                font_size = 96;
                color = rgb "base05";
                position = "0, 100";
                halign = "center";
                valign = "center";
              }
              {
                monitor = "";
                text = "cmd[update:60000] date +'%A, %B %d'";
                font_family = font;
                font_size = 22;
                color = rgb "base0D";
                position = "0, 20";
                halign = "center";
                valign = "center";
              }
            ];
            input-field = [
              {
                monitor = "";
                size = "300, 56";
                outline_thickness = 3;
                position = "0, -80";
                fade_on_empty = false;
                placeholder_text = "Enter Password";
                fail_text = "$FAIL ($ATTEMPTS)";
                rounding = 6; # matches decoration.rounding in hyprland.lua
                font_family = font;
                outer_color = rgb "base03";
                inner_color = rgb "base00";
                font_color = rgb "base05";
                check_color = rgb "base0A";
                fail_color = rgb "base08";
              }
            ];
          };
        };

        satty = {
          enable = true; # PRINT region; Enter copies to the clipboard, Ctrl+S saves
          settings.general = {
            copy-command = "wl-copy";
            early-exit = true;
            output-filename = "~/Pictures/Screenshots/satty-%Y%m%d-%H%M%S.png";
          };
        };
      };

      services = {
        hypridle = {
          enable = true;
          # 0.1.8 drops the pending on-resume when an idle inhibitor is released while idle, so input never
          # wakes the monitor. Fixed on upstream main; drop the patch once nixpkgs has a release with it.
          package = pkgs.hypridle.overrideAttrs (old: {
            patches = (old.patches or [ ]) ++ [ ./_desktop/hypridle-keep-fired-listeners.patch ];
          });
          settings = {
            general = {
              lock_cmd = "pidof hyprlock || hyprlock";
              # Waking from the lock screen should never leave the panels asleep.
              unlock_cmd = lib.getExe dpmsOn;
              before_sleep_cmd = lock;
              after_sleep_cmd = lib.getExe dpmsOn;
            };
            listener = [
              {
                timeout = 600;
                on-timeout = lock;
              }
              {
                timeout = 900;
                on-timeout = lib.getExe dpmsIdleOff;
                on-resume = lib.getExe dpmsOn;
              }
            ];
          };
        };

        swaync = {
          enable = true;
          # After stylix's colour CSS: launcher-matching 6px corners and a 2px accent border.
          style = lib.mkAfter ''
            .control-center,
            .notification-content {
              border: 2px solid @base0D;
              border-radius: 6px;
            }
          '';
          settings = {
            positionX = "right";
            positionY = "top";
            control-center-margin-top = 8;
            control-center-margin-right = 8;
            timeout = 5;
            timeout-low = 3;
            timeout-critical = 0;
            fit-to-screen = true;
            hide-on-clear = true;
            widgets = [
              "title"
              "dnd"
              "volume"
              "notifications"
              "mpris"
              "inhibitors"
              "buttons-grid"
            ];
            widget-config = {
              title = {
                text = "Control Centre";
                clear-all-button = true;
                button-text = "Clear all";
              };
              dnd.text = "Do not disturb";
              volume = {
                label = "Volume";
                show-per-app = true;
              };
              mpris.autohide = true;
              inhibitors = {
                text = "Inhibitors";
                clear-all-button = true;
                button-text = "Clear all";
              };
              # Only toggles whose tools are configured here: NetworkManager and BlueZ.
              buttons-grid = {
                buttons-per-row = 4;
                actions = [
                  (toggle "Wi-Fi" "${nmcli} radio wifi on" "${nmcli} radio wifi off"
                    "[[ $(${nmcli} radio wifi) == enabled ]]"
                  )
                  (toggle "Bluetooth" "${bluetoothctl} power on" "${bluetoothctl} power off"
                    "${bluetoothctl} show | grep -q \"Powered: yes\""
                  )
                  {
                    label = "Lock";
                    type = "normal";
                    command = lock;
                  }
                ];
              };
            };
          };
        };

        # Rotates the wallpapers every 30 minutes with a short fade.
        wpaperd = {
          enable = true;
          settings.default = {
            path = "${wallpaperDir}";
            duration = "30m";
            sorting = "random";
            mode = "fit";
            transition-time = 5000;
          };
        };

        hyprpolkitagent.enable = true;
        cliphist.enable = true;

        # 4500K from 21:00 until the 07:00 identity profile.
        hyprsunset = {
          enable = true;
          settings.profile = [
            {
              time = "07:00";
              identity = true;
            }
            {
              time = "21:00";
              temperature = 4500;
            }
          ];
        };

        swayosd.enable = true; # caps-lock detection is unused, so the default libinput backend is fine
      };

      systemd.user.services = {
        # Logind idle inhibitor while any sink or source runs. hypridle honours it, so neither the lock
        # nor the DPMS-off listener fires during playback.
        sway-audio-idle-inhibit = sessionService "Inhibit idle while audio is playing" {
          ExecStart = lib.getExe' pkgs.sway-audio-idle-inhibit "sway-audio-idle-inhibit";
        };

        # A monitor in deep standby can drop off HDMI and come back on its own while locked with DPMS off.
        # Hyprland lights the re-added output, and hypridle waits for input before it turns DPMS off again,
        # so this turns it off again while hyprlock runs and the flag says the idle listener still holds it.
        lock-dpms-guard = sessionService "Keep re-added monitors off while the session is locked" {
          ExecStart = lib.getExe (
            pkgs.writeShellApplication {
              name = "lock-dpms-guard";
              runtimeInputs = [
                pkgs.socat
                pkgs.hyprland
                pkgs.procps
                pkgs.coreutils
              ];
              text = ''
                sock="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
                socat -U - "UNIX-CONNECT:$sock" | while IFS= read -r line; do
                  case "$line" in
                    monitoradded\>\>*)
                      sleep 2 # let the modeset finish before switching the output off
                      if [ -e "${dpmsFlag}" ] && pidof hyprlock >/dev/null; then
                        echo "output re-added while locked ($line); DPMS off"
                        hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })'
                      fi
                      ;;
                  esac
                done
              '';
            }
          );
          Restart = "always";
        };
      };

      # Hyprspace overview (SUPER+TAB); rendered as hl.plugin.load(...) in the generated hyprland.lua.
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
          text = builtins.readFile ./scripts/clip-menu.sh;
        })
        # Reads hyprctl's live bind registry, so the Lua config needs no second list. SUPER+SLASH.
        (writeShellApplication {
          name = "keybinds";
          runtimeInputs = [
            fuzzel
            jq
          ];
          text = builtins.readFile ./scripts/keybinds.sh;
        })
        # SUPER+SHIFT+E in hyprland.lua. hyprctl comes from the system Hyprland.
        (writeShellApplication {
          name = "powermenu";
          runtimeInputs = [
            fuzzel
            hyprshutdown
            systemd
          ];
          text = builtins.readFile ./scripts/powermenu.sh;
        })
        # SUPER+SHIFT+R records the focused output, SUPER+SHIFT+ALT+R a slurp region; either stops a recording.
        (writeShellApplication {
          name = "record-screen";
          runtimeInputs = [
            wf-recorder
            slurp
            libnotify
            pulseaudio # pactl, against PipeWire's Pulse compatibility
            coreutils
            gnused
            procps
            util-linux # setsid
          ];
          text = builtins.readFile ./scripts/record-screen.sh;
        })
        hyprshot
        grim
        slurp
        wl-clipboard
        playerctl
        brightnessctl
        wf-recorder
        hyprshutdown
        hyprpicker
        smile
        libnotify
        slack
      ];

      xdg.userDirs = {
        enable = true;
        createDirectories = true;
      };
    };
}
