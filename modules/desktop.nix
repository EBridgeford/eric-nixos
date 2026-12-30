# niri session with the Noctalia shell: greetd login, boot splash, and the session helpers Noctalia does not
# cover (scripts in ./scripts). The compositor config is modules/niri.kdl; the shell's is modules/noctalia.nix.
_: {
  flake.modules.nixos.workstation =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      programs.niri.enable = true; # session, user units, GNOME and GTK portals, keyring
      environment.sessionVariables.NIXOS_OZONE_WL = "1"; # Electron/Chromium on Wayland

      # tuigreet on tty1. niri is the only session, so it does not remember one.
      services.greetd = {
        enable = true;
        useTextGreeter = true;
        # ANSI names rather than hex, so the greeter follows the terminal palette (Kanagawa via stylix).
        # greetd runs this line through /bin/sh, hence the quotes around the theme.
        # niri-session starts a login shell and imports its environment into the user manager, so units and GUI
        # apps get the same variables (SSH_AUTH_SOCK among them).
        settings.default_session.command = "${lib.getExe' pkgs.tuigreet "tuigreet"} --time --remember --asterisks --theme 'border=blue;text=white;prompt=blue;time=cyan;action=blue;button=yellow;input=white' --greeting eric-nixos --cmd ${lib.getExe' config.programs.niri.package "niri-session"}";
      };

      # The splash theme comes from stylix; a third-party plymouth theme would only fight it.
      boot = {
        plymouth.enable = true;
        consoleLogLevel = lib.mkDefault 3; # quiet boot; the VM test overrides it
        kernelParams = lib.optionals config.boot.plymouth.enable [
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
      colors = config.lib.stylix.colors.withHashtag;
      bases = builtins.filter (n: builtins.match "base0[0-9A-F]" n != null) (builtins.attrNames colors);
      # It opens its bus connection at login but finishes the handshake at the first playback, where sd-bus gives up on
      # one older than 90 seconds: it dumped core, and the first seconds of sound held nothing.
      audioIdleInhibit = pkgs.sway-audio-idle-inhibit.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace src/idle.cpp --replace-fail \
            "int ret = sd_bus_default_system(&bus);" \
            "int ret = sd_bus_default_system(&bus); if (ret >= 0) ret = sd_bus_flush(bus);"
        '';
      });
    in
    {
      wayland.windowManager.niri = {
        enable = true; # writes config.kdl and validates it at build time
        # The NixOS module provides the units and the portals.
        systemd.enable = false;
        portalPackage = null;
        # KDL has no variables: @base00@..@base0F@ in niri.kdl become the stylix palette's "#rrggbb".
        extraConfig = builtins.replaceStrings (map (n: "@${n}@") bases) (map (n: colors.${n}) bases) (
          builtins.readFile ./niri.kdl
        );
      };

      # Logind idle inhibitor while any sink or source runs. Noctalia honours it, so neither the lock nor the
      # monitors-off behaviour fires during playback.
      systemd.user.services.sway-audio-idle-inhibit = {
        Unit = {
          Description = "Inhibit idle while audio is playing";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
        Service = {
          ExecStart = lib.getExe' audioIdleInhibit "sway-audio-idle-inhibit";
          Restart = "on-failure";
          RestartSec = 5;
        };
      };

      home.packages = with pkgs; [
        # niri has no scratchpad: a workspace named "scratch" that exists only while it holds windows.
        (writeShellApplication {
          name = "scratchpad";
          runtimeInputs = [
            niri
            jq
          ];
          text = builtins.readFile ./scripts/scratchpad.sh;
        })
        # SUPER+SHIFT+R records the focused output, SUPER+SHIFT+ALT+R a slurp region; either stops a recording.
        (writeShellApplication {
          name = "record-screen";
          runtimeInputs = [
            wf-recorder
            slurp
            niri
            jq
            libnotify
            pulseaudio # pactl, against PipeWire's Pulse compatibility
            coreutils
            gnused
            procps
            util-linux # setsid
          ];
          text = builtins.readFile ./scripts/record-screen.sh;
        })
        wtype # SUPER+C / SUPER+V send Ctrl+Insert / Shift+Insert
        grim
        slurp
        wl-clipboard
        playerctl
        brightnessctl
        wf-recorder
        libnotify
        slack
      ];

      xdg.userDirs = {
        enable = true;
        createDirectories = true;
      };
    };
}
