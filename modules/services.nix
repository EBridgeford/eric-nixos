# Audio, Bluetooth, printing, keyring, fonts, graphics, browsers, removable media, 1Password, and the
# OpenCode and kache user services (OpenCode listens on 127.0.0.1 only; tunnel in).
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
      # Agent builds and kache's daemon share this containment: throttled at 60% of RAM, OOM-killed
      # inside their unit at 70%, so the kernel takes a linker, never the desktop.
      containment = {
        MemoryHigh = "60%";
        MemoryMax = "70%";
        MemorySwapMax = "25%";
        OOMPolicy = "continue"; # a killed linker is a failed build, not a reason to restart
        OOMScoreAdjust = 500; # agent processes die before desktop services (oom_score_adj 200)
        CPUWeight = 50; # builds yield CPU and disk to the desktop
        IOWeight = 50;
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
        services = {
          # The server every `opencode` client discovers: registration in ~/.local/state/opencode/service.json.
          opencode = {
            Unit = {
              Description = "OpenCode background service";
              # A start limit left clients starting stray servers for 30 minutes; backoff below paces restarts.
              StartLimitIntervalSec = 0;
            };
            Service = containment // {
              # A client with no server starts its own detached one, outside these limits; the unit owns it.
              ExecStartPre = "-${opencode}/bin/opencode service stop";
              ExecStart = "${opencode}/bin/opencode serve --service";
              Restart = "always";
              RestartSec = 5;
              RestartSteps = 8; # 5 s, growing to 5 min over 8 restarts; resets once it runs cleanly
              RestartMaxDelaySec = 300;
              WorkingDirectory = "%h";
              Environment = [
                "PATH=/run/wrappers/bin:/etc/profiles/per-user/${meta.username}/bin:/run/current-system/sw/bin"
              ];
            };
            Install.WantedBy = [ "default.target" ];
          };
          # kache's daemon runs every cached Rust compile. Started at login, never by a build: a daemon
          # started from a build would live, and be capped, in that build's cgroup.
          kache = {
            Unit.Description = "kache build cache daemon";
            Service = containment // {
              ExecStart = "${pkgs.kache}/bin/kache daemon run";
              Restart = "on-failure";
              RestartSec = 5;
            };
            Install.WantedBy = [ "default.target" ];
          };
          # Deletes each cargo build dir (<2 hex>/<hash>, GiB each) untouched for 2 days unless a build
          # holds its lock. 14 days filled the disk under agent fan-out.
          cargo-build-gc = {
            Unit.Description = "Delete cargo build dirs unused for 2 days";
            Service = {
              Type = "oneshot";
              Nice = 19;
              IOSchedulingClass = "idle";
              ExecStart = lib.getExe (
                pkgs.writeShellApplication {
                  name = "cargo-build-gc";
                  runtimeInputs = with pkgs; [
                    coreutils
                    findutils
                    util-linux
                  ];
                  text = builtins.readFile ./scripts/cargo-build-gc.sh;
                }
              );
            };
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
          cargo-build-gc = {
            Unit.Description = "Daily cleanup of stale cargo build dirs";
            Timer = {
              OnCalendar = "daily";
              Persistent = true;
            };
            Install.WantedBy = [ "timers.target" ];
          };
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

      # New agent worktrees go to ~/.nosnap, outside the /home snapshots; existing ones stay where they are.
      opencode.settings.worktree.directory = "~/.nosnap/worktrees";
    };
}
