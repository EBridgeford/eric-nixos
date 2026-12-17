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
          # The OpenCode background service every `opencode` client discovers. Two files: the running
          # server's registration (url, pid) in ~/.local/state/opencode/service.json, which is what a
          # client reads, and its private configuration (port, password) in ~/.config/opencode/service.json.
          # A user unit, so agents get the session's SSH agent and D-Bus;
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
              # Never give up: a unit that hit a start limit stayed down for 30 min while clients
              # started stray servers. The crash/OOM restart loop is slowed by the exponential
              # backoff below instead, and Rust compiles run, and OOM, inside kache.service, not here.
              StartLimitIntervalSec = 0;
            };
            Service = {
              # A client that finds no server starts its own detached `serve --service`, outside the
              # limits below (old clients do this during a switch). Stop it first: the unit is the
              # only owner. Sessions on that server end, as they would on a restart.
              ExecStartPre = "-${master.opencode}/bin/opencode service stop";
              ExecStart = "${master.opencode}/bin/opencode serve --service";
              Restart = "always";
              # 5 s, growing to 5 min over 8 consecutive restarts; resets once it runs cleanly.
              RestartSec = 5;
              RestartSteps = 8;
              RestartMaxDelaySec = 300;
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
          # kache's daemon (configured in modules/home.nix) runs every cached Rust compile, for agents
          # and terminals alike, so it gets the containment the unit above gives agents: throttle at
          # 60% of RAM, OOM inside this unit at 70%, never the desktop, and a killed compiler is a
          # failed build rather than a reason to restart. kache's own scheduler paces compiles and
          # test binaries and backs off under memory pressure. Started at login, never by a build:
          # a daemon started from a build would live, and be capped, in that build's cgroup.
          systemd.user.services.kache = {
            Unit.Description = "kache build cache daemon";
            Service = {
              ExecStart = "${pkgs.kache}/bin/kache daemon run";
              Restart = "on-failure";
              RestartSec = 5;
              MemoryHigh = "60%";
              MemoryMax = "70%";
              MemorySwapMax = "25%";
              OOMPolicy = "continue";
              OOMScoreAdjust = 500;
              CPUWeight = 50;
              IOWeight = 50;
            };
            Install.WantedBy = [ "default.target" ];
          };
          # Every checkout and worktree owns a cargo build dir under ~/.nosnap/cargo-build
          # (<2 hex>/<hash>, several GiB each). Daily, delete any build dir with no file written in
          # 2 days and no build holding cargo's lock: it was a finished or abandoned worktree's, and
          # one that comes back rebuilds from the kache cache. Agent fan-out leaves hundreds of these
          # (404 dirs for 25 worktrees on 2026-12-17), so 14 days filled the disk.
          systemd.user.services.cargo-build-gc = {
            Unit.Description = "Delete cargo build dirs unused for 2 days";
            Service = {
              Type = "oneshot";
              Nice = 19;
              IOSchedulingClass = "idle";
              ExecStart = pkgs.lib.getExe (
                pkgs.writeShellApplication {
                  name = "cargo-build-gc";
                  runtimeInputs = [
                    pkgs.coreutils
                    pkgs.findutils
                    pkgs.util-linux
                  ];
                  text = ''
                    root="$HOME/.nosnap/cargo-build"
                    [ -d "$root" ] || exit 0
                    for d in "$root"/*/*/; do
                      d=''${d%/}
                      [ -d "$d" ] || continue
                      if [ -n "$(find "$d" -mtime -2 -print -quit)" ]; then continue; fi
                      lock="$d/debug/.cargo-build-lock"
                      if [ -e "$lock" ] && ! flock -n "$lock" true; then continue; fi
                      echo "removing $d ($(du -sh "$d" | cut -f1))"
                      rm -rf "$d"
                    done
                  '';
                }
              );
            };
          };
          systemd.user.timers.cargo-build-gc = {
            Unit.Description = "Daily cleanup of stale cargo build dirs";
            Timer = {
              OnCalendar = "daily";
              Persistent = true;
            };
            Install.WantedBy = [ "timers.target" ];
          };
          # New agent worktrees go to ~/.nosnap (outside the hourly /home snapshots, see system.nix)
          # instead of opencode's data directory: they churn constantly and their backup is git.
          # OpenCode appends the worktree name; existing worktrees stay where they were made.
          opencode.settings.worktree.directory = "~/.nosnap/worktrees";
          # df cannot see btrfs metadata exhaustion (it showed 260 GiB free while every write failed).
          # Every 15 minutes, compare unallocated space and metadata use; while low, keep a warning in
          # ~/.local/state/btrfs-space-warning (agents check it before starting builds) and notify.
          systemd.user.services.btrfs-space-check = {
            Unit.Description = "Warn when btrfs unallocated space or metadata runs low";
            Service = {
              Type = "oneshot";
              ExecStart = pkgs.lib.getExe (
                pkgs.writeShellApplication {
                  name = "btrfs-space-check";
                  runtimeInputs = [
                    pkgs.btrfs-progs
                    pkgs.coreutils
                    pkgs.gnused
                    pkgs.gawk
                    pkgs.libnotify
                    pkgs.util-linux
                  ];
                  text = ''
                    state="''${XDG_STATE_HOME:-$HOME/.local/state}/btrfs-space-warning"
                    usage=$(btrfs filesystem usage -b / 2>/dev/null)
                    unalloc=$(awk '/Device unallocated:/ {print $3}' <<<"$usage")
                    read -r msize mused < <(sed -n 's/^Metadata,[^:]*: *Size:\([0-9]*\), *Used:\([0-9]*\).*/\1 \2/p' <<<"$usage")
                    if [ -z "$unalloc" ] || [ -z "$msize" ]; then exit 0; fi
                    gib=$((unalloc / 1073741824))
                    pct=$((mused * 100 / msize))
                    if [ "$gib" -lt 20 ] && [ "$pct" -ge 85 ]; then
                      msg="btrfs /: ''${gib} GiB unallocated, metadata ''${pct}% used; writes will soon fail with ENOSPC. Run: sudo systemctl start btrfs-balance"
                      mkdir -p "$(dirname "$state")"
                      echo "$msg" > "$state"
                      logger -p user.warning -t btrfs-space-check "$msg"
                      notify-send -u critical "Disk metadata low" "$msg" || true
                    else
                      rm -f "$state"
                    fi
                  '';
                }
              );
            };
          };
          systemd.user.timers.btrfs-space-check = {
            Unit.Description = "Check btrfs space every 15 minutes";
            Timer = {
              OnBootSec = "5min";
              OnUnitActiveSec = "15min";
            };
            Install.WantedBy = [ "timers.target" ];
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
      services.blueman.enable = true;
      # Avahi/mDNS lets CUPS discover network printers; system.nix also publishes the host here.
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
      # Chromium for browse (https://github.com/anomalyco/browse): its extension lets agents drive a
      # real browser through the `browse` MCP server. Firefox stays the default browser.
      environment.systemPackages = [ pkgs.chromium ];
      # Force-install the browse extension (Chrome Web Store id, from browse's browsers.rs) via
      # /etc/chromium/policies; Chromium fetches and updates it itself. Pairing it
      # (`browse pair`) stays a one-time manual step: the token lives in ~/.local/share/browse.
      programs.chromium = {
        enable = true;
        extensions = [ "mfnicocicmmlkpjnaffgihfjhdgjkdjg" ];
      };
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
