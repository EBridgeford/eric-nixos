# Shared NixOS foundation: nix and nh, boot, hardening, snapshots, the desktop user, SSH, dev tooling.
{ config, inputs, ... }:
let
  inherit (config) meta;
  hm = config.flake.modules.homeManager;
  homeDir = "/home/${meta.username}";
in
{
  flake.modules.nixos.workstation =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      homeIsBtrfs = (config.fileSystems."/home".fsType or "") == "btrfs";
      rootIsBtrfs = (config.fileSystems."/".fsType or "") == "btrfs";
      # Passwordless `nixos-rebuild test` for coding agents; the boot default is left alone.
      agent-test = pkgs.writeShellApplication {
        name = "nixos-agent-test";
        runtimeInputs = [ config.system.build.nixos-rebuild ];
        text = ''
          exec nixos-rebuild test --flake "${homeDir}/${meta.repoDir}#${config.networking.hostName}"
        '';
      };
    in
    {
      imports = [
        inputs.disko.nixosModules.disko
        inputs.home-manager.nixosModules.home-manager
        inputs.nix-index-database.nixosModules.nix-index
      ];

      nixpkgs = {
        hostPlatform = lib.mkDefault "x86_64-linux";
        config.allowUnfree = true; # nvidia driver, claude-code
        # Claude Code from nixpkgs master: opencode's claude-agent provider runs this `claude`, and the models it
        # offers (e.g. Opus 5.6) are the ones that CLI knows; the stable channel lags behind.
        overlays = [
          (_: prev: {
            inherit
              (import inputs.nixpkgs-master {
                inherit (prev.stdenv.hostPlatform) system;
                config.allowUnfree = true;
              })
              claude-code
              ;
          })
        ];
      };
      nix = {
        channel.enable = false; # flake-only; the flake module sets NIX_PATH and the registry
        settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          trusted-users = [
            "root"
            "@wheel"
          ];
          allowed-users = [
            "root"
            "@wheel"
          ];
          auto-optimise-store = true;
        };
      };
      programs = {
        nh = {
          enable = true;
          flake = "${homeDir}/${meta.repoDir}";
          clean = {
            enable = true;
            extraArgs = "--keep-since 14d --keep 10";
          };
        };
        nix-ld.enable = true; # prebuilt dynamic binaries, e.g. uv's managed CPython (home.nix)
        nix-index.enable = true; # bash integration: a missing command suggests its package
        command-not-found.enable = false; # asserts against nix-index's bash hook
        nix-index-database.comma.enable = true;
      };
      environment.systemPackages = with pkgs; [
        git
        curl
        wget
        vim
        htop
        pciutils
        usbutils
        nvd
        nix-output-monitor
        agent-test
      ];

      boot = {
        loader = {
          systemd-boot = {
            enable = true;
            configurationLimit = 10;
            editor = false; # init=/bin/sh would give a root shell at the console
            bootCounting.enable = true; # a generation that never reaches boot-complete is skipped
          };
          efi.canTouchEfiVariables = true;
        };
        tmp.cleanOnBoot = true;
        kernel.sysctl = {
          "kernel.dmesg_restrict" = 1; # unprivileged users cannot read the kernel log
          "kernel.unprivileged_bpf_disabled" = 1; # no unprivileged eBPF surface
          # SysRq 244: sync, remount-ro, OOM kill, reboot, unraw. Alt+SysRq+F unjams a thrashing box;
          # Alt+SysRq+R,E,I,S,U,B reboots it cleanly.
          "kernel.sysrq" = 244;
        };
      };
      hardware = {
        cpu.amd.updateMicrocode = true;
        enableRedistributableFirmware = true;
      };
      networking.networkmanager.enable = true;
      time.timeZone = meta.timeZone;
      zramSwap = {
        enable = true;
        memoryPercent = 100; # all of RAM; the 50% default can OOM big builds
      };

      services = {
        journald.settings.Journal.SystemMaxUse = "500M";
        fwupd.enable = true;
        power-profiles-daemon.enable = true; # tlp and auto-cpufreq conflict with it
        smartd.enable = true;
        openssh = {
          enable = true; # key-only, for the Mac
          settings = {
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
            PermitRootLogin = "no";
          };
        };
        avahi.settings.publish = {
          disable-publishing = false; # publish this host as <hostname>.local
          publish-addresses = true;
        };
        snapper = lib.mkIf homeIsBtrfs {
          snapshotInterval = "hourly";
          cleanupInterval = "1d";
          configs.home = {
            SUBVOLUME = "/home";
            ALLOW_USERS = [ meta.username ];
            TIMELINE_CREATE = true;
            TIMELINE_CLEANUP = true;
            TIMELINE_LIMIT_HOURLY = 12;
            TIMELINE_LIMIT_DAILY = 7;
            TIMELINE_LIMIT_WEEKLY = 4;
            TIMELINE_LIMIT_MONTHLY = 2;
            TIMELINE_LIMIT_YEARLY = 0;
          };
        };
        btrfs.autoScrub = lib.mkIf rootIsBtrfs {
          enable = true;
          interval = "monthly";
          fileSystems = [ "/" ];
        };
      };

      systemd = {
        # Backstop: at 90% swap, kill the cgroup with the most swap rather than thrash until the kernel
        # OOM killer picks a desktop daemon. Fedora's root-slice default; enableRootSlice would pick Hyprland.
        slices."-".sliceConfig.ManagedOOMSwap = "kill";
        # ~/.nosnap is a nested btrfs subvolume outside the /home snapshots: rebuildable data only.
        tmpfiles.rules = [
          "v ${homeDir}/.nosnap 0755 ${meta.username} users -"
          "d ${homeDir}/.nosnap/worktrees 0755 ${meta.username} users -" # agent worktrees: churn daily, git is the backup
        ];
        coredump.settings.Coredump.MaxUse = "1G"; # crashing linkers dumped core on a full disk
        # df cannot see btrfs metadata exhaustion (writes fail with ENOSPC while df shows space): the
        # kernel reclaims sparse data chunks as they free, and a weekly balance compacts the rest.
        services = lib.optionalAttrs rootIsBtrfs {
          btrfs-reclaim = {
            description = "Enable btrfs dynamic and periodic data block group reclaim";
            wantedBy = [ "multi-user.target" ];
            after = [ "local-fs.target" ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
            };
            script = builtins.readFile ./scripts/btrfs-reclaim.sh;
          };
          btrfs-balance = {
            description = "Compact sparse btrfs block groups";
            # Also at boot and on activation: reclaim only acts on block groups that see new frees.
            wantedBy = [ "multi-user.target" ];
            after = [ "local-fs.target" ];
            path = [ pkgs.btrfs-progs ];
            serviceConfig = {
              Type = "oneshot";
              Nice = 19;
              IOSchedulingClass = "idle";
            };
            script = builtins.readFile ./scripts/btrfs-balance.sh;
          };
        };
        timers = lib.optionalAttrs rootIsBtrfs {
          btrfs-balance = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "weekly";
              Persistent = true;
              RandomizedDelaySec = "1h";
            };
          };
        };
      };

      security = {
        apparmor.enable = true;
        sudo-rs = {
          enable = true;
          execWheelOnly = true;
          extraRules = [
            {
              users = [ meta.username ];
              commands = [
                {
                  command = ''/run/current-system/sw/bin/nixos-agent-test ""''; # "" forbids arguments
                  options = [ "NOPASSWD" ];
                }
              ];
            }
          ];
        };
      };

      users.users.${meta.username} = {
        isNormalUser = true;
        extraGroups = [
          "wheel"
          "networkmanager"
          "video"
          "audio"
        ];
        shell = pkgs.bashInteractive;
        openssh.authorizedKeys.keys = meta.sshKeys;
      };
      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        backupFileExtension = "hm-backup";
        users.${meta.username} = {
          # The same cli module as the Mac, plus the desktop.
          imports = [
            hm.cli
            hm.workstation
          ];
          home = {
            inherit (meta) username;
            homeDirectory = homeDir;
            stateVersion = "26.11"; # >= 26.05 makes the Hyprland module emit hyprland.lua
          };
        };
      };

      virtualisation.podman = {
        enable = true;
        dockerCompat = true;
        defaultNetwork.settings.dns_enabled = true;
      };
    };
}
