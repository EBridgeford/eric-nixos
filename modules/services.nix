# Audio, Bluetooth, printing, keyring, fonts, graphics, browsers, removable media, 1Password, and the
# OpenCode user service (OpenCode listens on 127.0.0.1 only; tunnel in).
{ config, inputs, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.workstation =
    { pkgs, ... }:
    {
      security.rtkit.enable = true;
      services = {
        pipewire = {
          enable = true;
          alsa.enable = true;
          pulse.enable = true;
        };
        blueman.enable = true;
        printing.enable = true;
        avahi = {
          enable = true;
          nssmdns4 = true; # lets CUPS find network printers
          openFirewall = true;
        };
        gnome.gnome-keyring.enable = true;
        gvfs.enable = true;
      };
      hardware = {
        bluetooth.enable = true;
        graphics.enable = true;
      };
      programs = {
        seahorse.enable = true; # GUI for the keyring
        firefox = {
          enable = true;
          policies = {
            DisableTelemetry = true;
            DisablePocket = true;
            DontCheckDefaultBrowser = true;
          };
        };
        # Chromium is the browser for browse's agent MCP server; Firefox stays the default.
        chromium = {
          enable = true;
          extensions = [ "mfnicocicmmlkpjnaffgihfjhdgjkdjg" ]; # browse's extension; `browse pair` stays manual
        };
        _1password-gui = {
          enable = true;
          polkitPolicyOwners = [ meta.username ];
        };
      };
      fonts.packages = with pkgs; [ noto-fonts-cjk-sans ];
      environment.systemPackages = [ pkgs.chromium ];
      # HM activation runs dconf on a throwaway bus where gvfsd-fuse crashes; local VFS there only.
      systemd.services."home-manager-${meta.username}".environment.GIO_USE_VFS = "local";
      # The user manager and the OpenCode unit run from boot, without a login.
      users.users.${meta.username}.linger = true;
    };

  flake.modules.homeManager.workstation =
    { pkgs, lib, ... }:
    let
      opencode = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.opencode; # same build as modules/home.nix
      # Capacity for OpenCode itself. Every command an agent runs (shell tool, automations, terminals) starts through
      # $SHELL, which is agentShell: it moves the command into its own scope in agents.slice, so builds and tests
      # never share a cgroup with the server and its MCP servers. Under load the server keeps its full CPU and IO share
      # and is never throttled or OOM-killed for a build's memory; agents.slice takes whatever the desktop and the
      # server leave, throttled at 60% of RAM and OOM-killed inside the slice at 70%.
      # The scope keeps the command's PID, process group, environment and stdio (systemd-run --scope execs in
      # place), so OpenCode stops it as before, and BindsTo stops it with the service, as when it ran inside it.
      agentShell = pkgs.writeShellScriptBin "bash" ''
        bash=${pkgs.bashInteractive}/bin/bash
        cgroup=$(</proc/self/cgroup)
        # Only from the server itself: a nested shell, or one outside the service, runs as it is.
        if [[ $cgroup == */opencode.service && -S "''${XDG_RUNTIME_DIR:-/run/user/$UID}/bus" ]]; then
          exec ${pkgs.systemd}/bin/systemd-run --user --scope --quiet --collect --slice=agents.slice \
            --property=BindsTo=opencode.service \
            -- ${pkgs.util-linux}/bin/choom -n 500 -- "$bash" "$@"
        fi
        exec "$bash" "$@"
      '';
      agentsSlice = {
        Unit.Description = "Commands OpenCode's agents run: builds, tests, mutation runs";
        Slice = {
          CPUWeight = 20; # yields to the server and the desktop (100); idle CPU is still all theirs
          IOWeight = 20;
          MemoryHigh = "60%";
          MemoryMax = "70%"; # the kernel kills a linker in here, never the server or the desktop
          MemorySwapMax = "25%";
        };
      };
    in
    {
      services.udiskie = {
        enable = true;
        automount = true;
        tray = "auto";
      };
      # gcr-ssh-agent exports SSH_AUTH_SOCK only to the systemd user manager; Hyprland starts from greetd.
      home.sessionVariables.SSH_AUTH_SOCK = "\${XDG_RUNTIME_DIR:-/run/user/$UID}/gcr/ssh";
      home.packages = with pkgs; [
        pavucontrol
        nautilus
        imv
        mpv
        papers
      ];
      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "text/html" = "firefox.desktop";
          "x-scheme-handler/http" = "firefox.desktop";
          "x-scheme-handler/https" = "firefox.desktop";
          "x-scheme-handler/about" = "firefox.desktop";
          "x-scheme-handler/unknown" = "firefox.desktop";
          "inode/directory" = "org.gnome.Nautilus.desktop";
          "image/png" = "imv.desktop";
          "image/jpeg" = "imv.desktop";
          "image/gif" = "imv.desktop";
          "image/webp" = "imv.desktop";
          "video/mp4" = "mpv.desktop";
          "video/x-matroska" = "mpv.desktop";
          "video/webm" = "mpv.desktop";
          "audio/mpeg" = "mpv.desktop";
          "audio/flac" = "mpv.desktop";
          "application/pdf" = "org.gnome.Papers.desktop";
        };
      };

      systemd.user = {
        slices.agents = agentsSlice;
        services = {
          # The server every `opencode` client discovers: registration in ~/.local/state/opencode/service.json.
          opencode = {
            Unit = {
              Description = "OpenCode background service";
              # A start limit left clients starting stray servers for 30 minutes; backoff below paces restarts.
              StartLimitIntervalSec = 0;
            };
            Service = {
              # A client with no server starts its own detached one, without agentShell; the unit owns it.
              ExecStartPre = "-${opencode}/bin/opencode service stop";
              ExecStart = "${opencode}/bin/opencode serve --service";
              Restart = "always";
              RestartSec = 5;
              RestartSteps = 8; # 5 s, growing to 5 min over 8 restarts; resets once it runs cleanly
              RestartMaxDelaySec = 300;
              WorkingDirectory = "%h";
              Environment = [
                "PATH=/run/wrappers/bin:/etc/profiles/per-user/${meta.username}/bin:/run/current-system/sw/bin"
                "SHELL=${agentShell}/bin/bash"
              ];
              # A memory backstop for the server and its MCP servers alone; builds are in agents.slice.
              MemoryMax = "30%";
            };
            Install.WantedBy = [ "default.target" ];
          };
          # df cannot see btrfs metadata exhaustion. While it is low, the warning file tells agents to hold builds.
          btrfs-space-check = {
            Unit.Description = "Warn when btrfs unallocated space or metadata runs low";
            Service = {
              Type = "oneshot";
              ExecStart = lib.getExe (
                pkgs.writeShellApplication {
                  name = "btrfs-space-check";
                  runtimeInputs = with pkgs; [
                    btrfs-progs
                    coreutils
                    gnused
                    gawk
                    libnotify
                    util-linux
                  ];
                  text = builtins.readFile ./scripts/btrfs-space-check.sh;
                }
              );
            };
          };
        };
        timers = {
          btrfs-space-check = {
            Unit.Description = "Check btrfs space every 15 minutes";
            Timer = {
              OnBootSec = "5min";
              OnUnitActiveSec = "15min";
            };
            Install.WantedBy = [ "timers.target" ];
          };
        };
      };

    };
}
