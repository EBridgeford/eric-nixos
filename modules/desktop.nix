# Hyprland desktop: compositor, login, boot splash, launcher, lock/idle, notifications,
# wallpaper and session helpers.
_: {
  flake.modules.nixos.workstation =
    { config, pkgs, ... }:
    {
      # Hyprland handles XWayland and its own session target; UWSM is deliberately not used.
      programs.hyprland.enable = true;
      environment.sessionVariables.NIXOS_OZONE_WL = "1"; # Electron/Chromium on Wayland

      # tuigreet on tty1; --remember-session pre-selects the last session.
      services.greetd.enable = true;
      services.greetd.useTextGreeter = true;
      services.greetd.settings.default_session.command =
        "${pkgs.tuigreet}/bin/tuigreet --time --remember --remember-session --asterisks --cmd ${config.programs.hyprland.package}/bin/start-hyprland";
      services.greetd.settings.default_session.user = "greeter";

      boot.plymouth.enable = true;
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
              font_family = "JetBrainsMono Nerd Font";
              font_size = 96;
              color = "rgb(${config.lib.stylix.colors.base05})";
              position = "0, 100";
              halign = "center";
              valign = "center";
            }
            {
              monitor = "";
              text = "cmd[update:60000] date +'%A, %B %d'";
              font_family = "JetBrainsMono Nerd Font";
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
            before_sleep_cmd = "loginctl lock-session";
            after_sleep_cmd = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
          };
          services.hypridle.settings.listener = [
            {
              timeout = 600;
              on-timeout = "loginctl lock-session";
            }
            {
              timeout = 900;
              on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
              on-resume = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
            }
          ];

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
              "notifications"
              "mpris"
            ];
          };

          services.hyprpaper.enable = true;
          services.hyprpaper.settings.splash = false;
          # hyprpaper >= 0.8 dropped `preload`; "*" is the wildcard WallpaperMatcher wants.
          services.hyprpaper.settings.wallpaper = [
            {
              monitor = "*";
              path = pkgs.nixos-artwork.wallpapers.nineish-dark-gray.gnomeFilePath;
              fit_mode = "cover";
            }
          ];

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
          programs.satty.package = null; # satty is in home.packages below
          programs.satty.settings.general.copy-command = "wl-copy";
          programs.satty.settings.general.early-exit = true;
          programs.satty.settings.general.output-filename = "~/Pictures/Screenshots/satty-%Y%m%d-%H%M%S.png";

          home.packages = with pkgs; [
            # Fed to SUPER+SHIFT+E in hyprland.lua; hyprctl comes from the system Hyprland.
            (writeShellScriptBin "powermenu" ''
              choice=$(printf '%s\n' "Lock" "Logout" "Suspend" "Reboot" "Shutdown" | ${fuzzel}/bin/fuzzel --dmenu --prompt "power> ")
              case "$choice" in
                Lock) loginctl lock-session ;;
                Logout) hyprctl dispatch 'hl.dsp.exit()' ;;
                Suspend) systemctl suspend ;;
                Reboot) systemctl reboot ;;
                Shutdown) systemctl poweroff ;;
              esac
            '')
            (writeShellScriptBin "record-screen" ''
              set -e
              rec="${pkgs.wl-screenrec}/bin/wl-screenrec"
              notify="${pkgs.libnotify}/bin/notify-send"
              state="''${XDG_RUNTIME_DIR:-/tmp}/record-screen.state"
              if ${pkgs.procps}/bin/pgrep -x wl-screenrec >/dev/null 2>&1; then
                file=""; [ -r "$state" ] && file=$(cat "$state")
                ${pkgs.procps}/bin/pkill -INT -x wl-screenrec || true
                [ -n "$file" ] || file="$HOME/Videos/Recordings"
                "$notify" "Recording saved" "$file"
              else
                mkdir -p "$HOME/Videos/Recordings"
                file="$HOME/Videos/Recordings/$(date +%Y%m%d-%H%M%S).mp4"
                printf '%s\n' "$file" >"$state"
                ${pkgs.coreutils}/bin/nohup "$rec" -f "$file" >/dev/null 2>&1 &
                "$notify" "Recording started" "$file"
              fi
            '')
            hyprshot
            satty
            grim
            slurp
            wl-clipboard
            playerctl
            brightnessctl
            wl-screenrec
            hyprpicker
            smile
            libnotify
          ];

          xdg.userDirs.enable = true;
          xdg.userDirs.createDirectories = true;
        })
      ];
    };
}
