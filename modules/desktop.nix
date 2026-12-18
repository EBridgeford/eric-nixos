# Hyprland desktop: compositor, login, boot splash, launcher, lock/idle, notifications,
# wallpaper and session helpers.
_: {
  flake.modules.nixos.workstation =
    { config, pkgs, ... }:
    let
      # Dark, mostly ink/blue/grey wallpapers that sit well under the Kanagawa base16
      # scheme; wpaperd rotates through this directory.
      wallpaperNames = [
        "nineish-dark-gray"
        "simple-dark-gray"
        "gradient-grey"
        "mosaic-blue"
        "binary-blue"
        "dracula"
      ];
      wallpaperDir = pkgs.linkFarm "kanagawa-wallpapers" (
        map (name: {
          name = "${name}.png";
          path = pkgs.nixos-artwork.wallpapers.${name}.gnomeFilePath;
        }) wallpaperNames
      );

      # Set while hypridle's idle listener holds the outputs off, cleared by anything that turns them
      # back on. lock-dpms-guard only re-disables a re-added output while it is set: the monitor also
      # reconnects (monitoradded) when input wakes it from standby, and without the flag the guard
      # switched it straight back off, so the lock screen never came up (2026-12-18).
      dpmsIdleFlag = "\${XDG_RUNTIME_DIR:?}/dpms-idle-off";
      dpmsIdleOff = pkgs.writeShellApplication {
        name = "dpms-idle-off";
        runtimeInputs = [
          pkgs.hyprland
          pkgs.coreutils
        ];
        text = ''
          touch "${dpmsIdleFlag}"
          hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })'
        '';
      };
      dpmsOn = pkgs.writeShellApplication {
        name = "dpms-on";
        runtimeInputs = [
          pkgs.hyprland
          pkgs.coreutils
        ];
        text = ''
          rm -f "${dpmsIdleFlag}"
          hyprctl dispatch 'hl.dsp.dpms({ action = "enable" })'
        '';
      };
    in
    {
      # Hyprland handles XWayland and its own session target; UWSM is deliberately not used.
      programs.hyprland.enable = true;
      environment.sessionVariables.NIXOS_OZONE_WL = "1"; # Electron/Chromium on Wayland

      # tuigreet on tty1; --remember-session pre-selects the last session.
      services.greetd.enable = true;
      services.greetd.useTextGreeter = true;
      services.greetd.settings.default_session.command =
        "${pkgs.tuigreet}/bin/tuigreet --time --remember --remember-session --asterisks --cmd ${config.programs.hyprland.package}/bin/start-hyprland";

      boot.plymouth.enable = true;
      # The splash theme comes from stylix (a base16 Kanagawa "stylix" theme), so a
      # third-party plymouth-theme package here would only fight it via mkForce.
      boot.consoleLogLevel = pkgs.lib.mkDefault 3; # quiet boot; the VM test overrides it
      boot.kernelParams = [
        "quiet"
        "udev.log_priority=3"
        "rd.systemd.show_status=auto"
      ];

      home-manager.sharedModules = [
        ({ config, ... }: {
          wayland.windowManager.hyprland = {
            enable = true;
            package = null; # the NixOS module provides Hyprland and its portal
            portalPackage = null;
            configType = "lua";
            # Writes hyprland-session.target, which the package leaves off the NixOS user unit path.
            systemd.enable = true;
            extraConfig = builtins.readFile ./hyprland.lua;
          };

          programs.fuzzel.enable = true;
          programs.fuzzel.settings.main.terminal = "ghostty -e"; # font/colors from stylix

          programs.hyprlock.enable = true;
          programs.hyprlock.settings.general.hide_cursor = true;
          programs.hyprlock.settings.background = [
            {
              monitor = "";
              path = "screenshot";
              color = "rgb(${config.lib.stylix.colors.base00})"; # fallback if the screenshot fails
              blur_passes = 3;
              blur_size = 8;
            }
          ];
          programs.hyprlock.settings.label = [
            {
              monitor = "";
              text = "$TIME";
              font_family = config.stylix.fonts.monospace.name;
              font_size = 96;
              color = "rgb(${config.lib.stylix.colors.base05})";
              position = "0, 100";
              halign = "center";
              valign = "center";
            }
            {
              monitor = "";
              text = "cmd[update:60000] date +'%A, %B %d'";
              font_family = config.stylix.fonts.monospace.name;
              font_size = 22;
              color = "rgb(${config.lib.stylix.colors.base0D})";
              position = "0, 20";
              halign = "center";
              valign = "center";
            }
          ];
          programs.hyprlock.settings.input-field = [
            {
              monitor = "";
              size = "250, 50";
              position = "0, -80";
              fade_on_empty = false;
              rounding = 6; # matches decoration.rounding in hyprland.lua
              font_family = config.stylix.fonts.monospace.name;
              outer_color = "rgb(${config.lib.stylix.colors.base03})";
              inner_color = "rgb(${config.lib.stylix.colors.base00})";
              font_color = "rgb(${config.lib.stylix.colors.base05})";
              check_color = "rgb(${config.lib.stylix.colors.base0A})";
              fail_color = "rgb(${config.lib.stylix.colors.base08})";
            }
          ];

          services.hypridle.enable = true;
          services.hypridle.settings.general = {
            lock_cmd = "pidof hyprlock || hyprlock";
            # Waking from the lock screen should never leave the panels asleep.
            unlock_cmd = pkgs.lib.getExe dpmsOn;
            before_sleep_cmd = "loginctl lock-session";
            after_sleep_cmd = pkgs.lib.getExe dpmsOn;
          };
          services.hypridle.settings.listener = [
            {
              timeout = 600;
              on-timeout = "loginctl lock-session";
            }
            {
              timeout = 900;
              on-timeout = pkgs.lib.getExe dpmsIdleOff;
              on-resume = pkgs.lib.getExe dpmsOn;
            }
          ];

          # Logind idle inhibitor while any sink/source is running; hypridle honours it
          # (general:ignore_dbus_inhibit defaults to false), so neither the lock nor the
          # DPMS-off listener fires during playback.
          systemd.user.services.sway-audio-idle-inhibit = {
            Unit = {
              Description = "Inhibit idle while audio is playing";
              PartOf = [ "graphical-session.target" ];
              After = [ "graphical-session.target" ];
            };
            Install.WantedBy = [ "graphical-session.target" ];
            Service = {
              ExecStart = "${pkgs.sway-audio-idle-inhibit}/bin/sway-audio-idle-inhibit";
              Restart = "on-failure";
              RestartSec = 5;
            };
          };

          # A monitor in deep standby can drop off HDMI and reconnect on its own while the session is
          # locked with DPMS off. Hyprland lights the re-added output, but hypridle has already fired
          # its DPMS-off listener and waits for input before firing again, so the panel sat awake on
          # the lock screen (2026-12-17: 16:55 to 18:13). When an output is added while hyprlock is
          # running and the idle listener still holds DPMS off (dpmsIdleFlag), turn DPMS off again; input
          # wakes it as usual.
          systemd.user.services.lock-dpms-guard = {
            Unit = {
              Description = "Keep re-added monitors off while the session is locked";
              PartOf = [ "graphical-session.target" ];
              After = [ "graphical-session.target" ];
            };
            Install.WantedBy = [ "graphical-session.target" ];
            Service = {
              ExecStart = pkgs.lib.getExe (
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
                          if [ -e "${dpmsIdleFlag}" ] && pidof hyprlock >/dev/null; then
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
              RestartSec = 5;
            };
          };

          services.swaync.enable = true;
          services.swaync.settings = {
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
              dnd = {
                text = "Do not disturb";
              };
              volume = {
                label = "Volume";
                show-per-app = true;
              };
              mpris = {
                autohide = true;
              };
              inhibitors = {
                text = "Inhibitors";
                clear-all-button = true;
                button-text = "Clear all";
              };
              # Only toggles whose tools are configured here: NetworkManager and BlueZ.
              buttons-grid = {
                buttons-per-row = 4;
                actions = [
                  {
                    label = "Wi-Fi";
                    type = "toggle";
                    active = true;
                    command = "sh -c '[[ $SWAYNC_TOGGLE_STATE == true ]] && ${pkgs.networkmanager}/bin/nmcli radio wifi on || ${pkgs.networkmanager}/bin/nmcli radio wifi off'";
                    update-command = "sh -c '[[ $(${pkgs.networkmanager}/bin/nmcli radio wifi) == enabled ]] && echo true || echo false'";
                  }
                  {
                    label = "Bluetooth";
                    type = "toggle";
                    active = true;
                    command = "sh -c '[[ $SWAYNC_TOGGLE_STATE == true ]] && ${pkgs.bluez}/bin/bluetoothctl power on || ${pkgs.bluez}/bin/bluetoothctl power off'";
                    update-command = "sh -c '${pkgs.bluez}/bin/bluetoothctl show | grep -q \"Powered: yes\" && echo true || echo false'";
                  }
                  {
                    label = "Lock";
                    type = "normal";
                    command = "loginctl lock-session";
                  }
                ];
              };
            };
          };

          # wpaperd rotates the wallpapers above every 30 minutes with a short fade.
          services.wpaperd.enable = true;
          services.wpaperd.settings.default = {
            path = "${wallpaperDir}";
            duration = "30m";
            sorting = "random";
            mode = "fit";
            transition-time = 5000;
          };

          services.hyprpolkitagent.enable = true;
          services.cliphist.enable = true;

          # Night light: 4500K from 21:00 until the 07:00 identity profile.
          services.hyprsunset.enable = true;
          services.hyprsunset.settings.profile = [
            {
              time = "07:00";
              identity = true;
            }
            {
              time = "21:00";
              temperature = 4500;
            }
          ];

          # Caps-lock detection is unused, so the default libinput backend is fine.
          services.swayosd.enable = true;

          # PRINT opens a region in satty; Enter copies to the clipboard, Ctrl+S saves.
          programs.satty.enable = true;
          programs.satty.settings.general.copy-command = "wl-copy";
          programs.satty.settings.general.early-exit = true;
          programs.satty.settings.general.output-filename = "~/Pictures/Screenshots/satty-%Y%m%d-%H%M%S.png";

          home.packages = with pkgs; [
            # Fed to SUPER+SHIFT+E in hyprland.lua; hyprctl comes from the system Hyprland.
            (writeShellApplication {
              name = "powermenu";
              runtimeInputs = [
                fuzzel
                hyprshutdown
                systemd
              ];
              text = ''
                if ! choice=$(printf '%s\n' "Lock" "Logout" "Suspend" "Reboot" "Shutdown" | fuzzel --dmenu --prompt "power> "); then
                  exit 0 # dismissed
                fi
                case "$choice" in
                  Lock) loginctl lock-session ;;
                  # hyprshutdown lists the open apps, closes them gracefully and then
                  # exits Hyprland (hl.dsp.exit alone just kills the session).
                  Logout) exec hyprshutdown --top-label "Logging out..." ;;
                  Suspend) systemctl suspend ;;
                  Reboot) systemctl reboot ;;
                  Shutdown) systemctl poweroff ;;
                esac
              '';
            })
            # SUPER+SHIFT+R records the focused output, SUPER+SHIFT+ALT+R a slurp
            # selection; either invocation stops a running recording.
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
              text = ''
                state="''${XDG_RUNTIME_DIR:-/tmp}/record-screen.state"
                log="''${XDG_RUNTIME_DIR:-/tmp}/record-screen.log"

                rec_pid=""
                rec_file=""
                if [ -r "$state" ]; then
                  rec_pid=$(sed -n 's/^pid=//p' "$state")
                  rec_file=$(sed -n 's/^file=//p' "$state")
                fi

                # Toggle: any invocation while a recording runs stops it.
                if [ -n "$rec_pid" ] && kill -0 "$rec_pid" 2>/dev/null; then
                  kill -INT "$rec_pid" || true # wf-recorder finalises the file on SIGINT
                  rm -f "$state"
                  notify-send "Recording stopped" "''${rec_file:-$HOME/Videos/Recordings}"
                  exit 0
                fi
                rm -f "$state"

                # "region" records a slurp selection; otherwise wf-recorder follows the
                # focused output on its own.
                geometry=""
                if [ "''${1:-}" = region ]; then
                  geometry=$(slurp) || exit 0 # selection cancelled
                  [ -n "$geometry" ] || exit 0
                fi

                # Desktop audio: the monitor of the default sink.
                sink=$(pactl get-default-sink 2>/dev/null) || sink=""
                audio=()
                if [ -n "$sink" ]; then
                  audio=(-a "$sink.monitor")
                fi

                region_args=()
                if [ -n "$geometry" ]; then
                  region_args=(-g "$geometry")
                fi

                mkdir -p "$HOME/Videos/Recordings"
                file="$HOME/Videos/Recordings/$(date +%Y%m%d-%H%M%S).mp4"

                # setsid keeps the recorder alive once the keybind's shell exits.
                setsid wf-recorder "''${audio[@]}" "''${region_args[@]}" -f "$file" >"$log" 2>&1 &
                rec_pid=$!
                printf 'pid=%s\nfile=%s\n' "$rec_pid" "$file" >"$state"

                # Catch an immediate failure (bad audio device, no output) instead of
                # leaving a state file behind that a later toggle cannot use.
                sleep 1
                if ! kill -0 "$rec_pid" 2>/dev/null; then
                  rm -f "$state"
                  notify-send "Recording failed" "wf-recorder exited, see $log"
                  exit 1
                fi
                notify-send "Recording started" "$file"
              '';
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

          xdg.userDirs.enable = true;
          xdg.userDirs.createDirectories = true;
        })
      ];
    };
}
