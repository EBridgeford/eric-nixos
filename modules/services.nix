# Audio, Bluetooth, printing, keyring, fonts, graphics, Firefox, removable media,
# viewers, 1Password and the OpenCode background service (127.0.0.1 only, tunnel in).
{ config, inputs, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.workstation =
    { pkgs, ... }:
    let
      # Same nixpkgs-master OpenCode as modules/home.nix, so client and server match.
      master = inputs.nixpkgs-master.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      home-manager.sharedModules = [
        ({ pkgs, ... }: {
          services.udiskie.enable = true;
          services.udiskie.automount = true;
          services.udiskie.tray = "auto";
          # gcr-ssh-agent exports SSH_AUTH_SOCK only to the systemd user manager;
          # Hyprland starts from greetd, so export it as a session variable too.
          home.sessionVariables.SSH_AUTH_SOCK = "\${XDG_RUNTIME_DIR:-/run/user/$UID}/gcr/ssh";
          # The OpenCode background service every `opencode` client discovers (port and password in
          # ~/.config/opencode/service.json). A user unit, so agents get the session's SSH agent and D-Bus;
          # home-manager restarts it whenever the package changes, keeping server and CLI on one version.
          #
          # Agents run builds and tests inside this unit's cgroup. On 2026-12-07 five parallel
          # `cargo test --workspace` gates (~80 linkers at 0.5-0.9 GB) filled RAM and zram. The kernel
          # OOM killer then took out the desktop (its daemons have oom_score_adj 200, linkers had 0), and
          # each OOM restarted this unit, which resumed the sessions and relaunched the builds (24
          # restarts, then a hard reset). The settings below contain that:
          systemd.user.services.opencode = {
            Unit = {
              Description = "OpenCode background service";
              # Stop a crash/OOM restart loop: give up after 5 starts in 30 min
              # (recover with `systemctl --user reset-failed opencode && systemctl --user start opencode`).
              StartLimitIntervalSec = 1800;
              StartLimitBurst = 5;
            };
            Service = {
              ExecStart = "${master.opencode}/bin/opencode serve --service";
              Restart = "always";
              RestartSec = 5;
              WorkingDirectory = "%h";
              Environment = [
                "PATH=/run/wrappers/bin:/etc/profiles/per-user/${meta.username}/bin:/run/current-system/sw/bin"
              ];
              # Hard cap for everything agents start (percent of RAM / of swap): throttle at 60%,
              # cgroup-local OOM at 70%, so the kernel kills the biggest process in here (a linker),
              # never the desktop.
              MemoryHigh = "60%";
              MemoryMax = "70%";
              MemorySwapMax = "25%";
              # A linker killed by the cap is a failed build, not a reason to restart the server
              # (the default `stop` restarts it, which resumes sessions and reruns the builds).
              OOMPolicy = "continue";
              # If memory still runs out system-wide, agent processes die before desktop services (200).
              OOMScoreAdjust = 500;
              # Builds yield CPU and disk to the desktop under contention.
              CPUWeight = 50;
              IOWeight = 50;
            };
            Install.WantedBy = [ "default.target" ];
          };
          home.packages = with pkgs; [
            pavucontrol
            nautilus
            imv
            mpv
            papers
          ];
          xdg.mimeApps.enable = true;
          xdg.mimeApps.defaultApplications = {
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
        })
      ];

      security.rtkit.enable = true;
      services.pipewire.enable = true;
      services.pipewire.alsa.enable = true;
      services.pipewire.pulse.enable = true;
      hardware.bluetooth.enable = true;
      hardware.bluetooth.powerOnBoot = true;
      services.blueman.enable = true;
      # Avahi/mDNS lets CUPS discover network printers; ssh.nix also publishes here.
      services.printing.enable = true;
      services.avahi.enable = true;
      services.avahi.nssmdns4 = true;
      services.avahi.openFirewall = true;
      services.gnome.gnome-keyring.enable = true;
      programs.seahorse.enable = true; # GUI for the gnome-keyring
      fonts.packages = with pkgs; [ noto-fonts-cjk-sans ];
      hardware.graphics.enable = true;
      programs.firefox.enable = true;
      programs.firefox.policies.DisableTelemetry = true;
      programs.firefox.policies.DisablePocket = true;
      programs.firefox.policies.DontCheckDefaultBrowser = true;
      services.udisks2.enable = true;
      services.gvfs.enable = true;
      # HM activation applies dconf on a throwaway bus where gvfsd-fuse crashes;
      # pin VFS to local there only, the real session still uses gvfs.
      systemd.services."home-manager-${meta.username}".environment.GIO_USE_VFS = "local";
      programs._1password-gui.enable = true;
      programs._1password-gui.polkitPolicyOwners = [ meta.username ];

      # Keep the user manager (and the OpenCode user service) running from boot, without a login,
      # so the server stays reachable over an SSH tunnel.
      users.users.${meta.username}.linger = true;
    };
}
