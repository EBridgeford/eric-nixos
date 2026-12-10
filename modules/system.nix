# Shared NixOS foundation: nix/nh, boot/base, hardening, snapshots, the desktop user, SSH, agent rebuild, dev tooling.
{ config, inputs, ... }:
let
  inherit (config) meta;
  hm = config.flake.modules.homeManager;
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
      # Passwordless activate for a coding agent; root-equivalent, but "test" leaves the boot default alone.
      agent-test = pkgs.writeShellApplication {
        name = "nixos-agent-test";
        runtimeInputs = [ config.system.build.nixos-rebuild ];
        text = ''
          exec nixos-rebuild test --flake "/home/${meta.username}/${meta.repoDir}#${config.networking.hostName}"
        '';
      };
    in
    {
      imports = [
        inputs.disko.nixosModules.disko
        inputs.home-manager.nixosModules.home-manager
        inputs.nix-index-database.nixosModules.nix-index
      ];

      # Nix daemon, nh, and baseline CLI packages.
      nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
      nixpkgs.config.allowUnfree = true; # nvidia driver, claude-code
      nix.settings = {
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
      nix.channel.enable = false; # flake-only; the flake module sets NIX_PATH and the registry
      programs.nh = {
        enable = true;
        flake = "/home/${meta.username}/${meta.repoDir}";
        clean.enable = true;
        clean.extraArgs = "--keep-since 14d --keep 10";
      };
      programs.nix-ld.enable = true; # prebuilt dynamic binaries fetched by e.g. OpenCode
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

      # Boot, networking, firmware, swap, and home-manager wiring.
      boot.loader.systemd-boot = {
        enable = true;
        configurationLimit = 10;
        editor = false; # otherwise init=/bin/sh gives a root shell at the console
        bootCounting.enable = true; # a generation that never reaches boot-complete is skipped
      };
      boot.loader.efi.canTouchEfiVariables = true;
      networking.networkmanager.enable = true;
      time.timeZone = meta.timeZone;
      hardware.cpu.amd.updateMicrocode = true;
      hardware.enableRedistributableFirmware = true;
      services.fwupd.enable = true;
      services.power-profiles-daemon.enable = true; # tlp and auto-cpufreq conflict with it
      services.smartd.enable = true;
      zramSwap = {
        enable = true;
        memoryPercent = 100; # all of RAM; the 50% cap can OOM big builds
      };
      # Backstop for any runaway (agents, nix builds, browser): once swap is 90% full (oomd's
      # SwapUsedLimit default), systemd-oomd kills the cgroup using the most swap. Without it, full
      # zram thrashes until the kernel OOM killer fires, and that killer prefers the oom_score_adj 200
      # desktop daemons to the hog. This is Fedora's root-slice default. NixOS's enableRootSlice sets
      # pressure-based killing instead, which can pick the Hyprland session scope.
      systemd.slices."-".sliceConfig.ManagedOOMSwap = "kill";
      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        backupFileExtension = "hm-backup";
      };

      # Baseline hardening (framework only).
      boot.tmp.cleanOnBoot = true;
      services.journald.settings.Journal.SystemMaxUse = "500M";
      boot.kernel.sysctl = {
        "kernel.dmesg_restrict" = 1; # unprivileged users cannot read the kernel log
        "kernel.unprivileged_bpf_disabled" = 1; # close the unprivileged eBPF surface
        # Keyboard SysRq: sync(16), remount-ro(32), signal/OOM-kill(64), reboot(128), unraw(4).
        # When the box thrashes, Alt+SysRq+F runs the OOM killer and Alt+SysRq+R,E,I,S,U,B reboots
        # cleanly, so there is no need to hold the power button.
        "kernel.sysrq" = 244;
      };
      security.apparmor.enable = true;
      security.sudo-rs = {
        enable = true;
        execWheelOnly = true;
        extraRules = [
          {
            users = [ meta.username ];
            commands = [
              {
                command = ''/run/current-system/sw/bin/nixos-agent-test ""''; # the "" forbids arguments
                options = [ "NOPASSWD" ];
              }
            ];
          }
        ];
      };

      # ~/.nosnap is a nested btrfs subvolume, so the /home snapshots below skip it: rebuildable data
      # only (Cargo build-dir, see home.nix). Build dirs unused for 14 days (abandoned agent worktrees)
      # are deleted by systemd-tmpfiles; Cargo rebuilds anything it still needs.
      systemd.tmpfiles.rules = [
        "v /home/${meta.username}/.nosnap 0755 ${meta.username} users -"
        "d /home/${meta.username}/.nosnap/cargo-build 0755 ${meta.username} users 14d"
      ];

      # Hourly /home snapshots and monthly / scrub; gated on btrfs for migrated hosts.
      services.snapper = lib.mkIf homeIsBtrfs {
        snapshotInterval = "hourly";
        cleanupInterval = "1d";
        configs.home = {
          SUBVOLUME = "/home";
          ALLOW_USERS = [ meta.username ];
          TIMELINE_CREATE = true;
          TIMELINE_CLEANUP = true;
          TIMELINE_LIMIT_HOURLY = 24;
          TIMELINE_LIMIT_DAILY = 7;
          TIMELINE_LIMIT_WEEKLY = 4;
          TIMELINE_LIMIT_MONTHLY = 6;
          TIMELINE_LIMIT_YEARLY = 0;
        };
      };
      services.btrfs.autoScrub = lib.mkIf rootIsBtrfs {
        enable = true;
        interval = "monthly";
        fileSystems = [ "/" ];
      };

      # The single desktop user; home-manager imports the same cli module as the Mac.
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
      home-manager.users.${meta.username} = {
        imports = [ hm.cli ];
        home.username = meta.username;
        home.homeDirectory = "/home/${meta.username}";
        home.stateVersion = "26.11"; # >= 26.05 makes the Hyprland module emit hyprland.lua
      };

      # Key-only SSH for the Mac, published over mDNS as <hostname>.local.
      services.openssh = {
        enable = true;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
        };
      };
      services.avahi.settings.publish = {
        "disable-publishing" = false;
        publish-addresses = true;
      };

      # comma, prebuilt nix-index suggestions, and rootless podman.
      programs.nix-index = {
        enable = true;
        enableBashIntegration = true; # missing command -> suggested package
      };
      programs.command-not-found.enable = false; # asserts against nix-index's bash hook
      programs.nix-index-database.comma.enable = true;
      virtualisation.podman = {
        enable = true;
        dockerCompat = true;
        defaultNetwork.settings.dns_enabled = true;
      };
    };
}
