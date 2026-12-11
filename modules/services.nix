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
      # Port from ~/.config/opencode/service.json (`opencode service get port`).
      opencodePort = 4096;
      # ExecStartPre: TERM (then KILL after ~7 s) any opencode server listening on the port. Never
      # touches a non-opencode process; a port held by something else is left for ExecStart to report.
      evictStrayServer = pkgs.writeShellScript "opencode-evict-stray-server" ''
        PATH=${
          pkgs.lib.makeBinPath [
            pkgs.iproute2
            pkgs.coreutils
            pkgs.gnugrep
          ]
        }
        port=${toString opencodePort}
        for i in $(seq 1 30); do
          pids=$(ss -Hltnp "sport = :$port" | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u)
          [ -n "$pids" ] || exit 0
          for p in $pids; do
            exe=$(readlink "/proc/$p/exe" || true)
            case $exe in
              */bin/.opencode-wrapped | */bin/opencode) ;;
              *) echo "port $port is held by pid $p ($exe), not an opencode server; leaving it" >&2; exit 0 ;;
            esac
            if [ "$i" -eq 1 ]; then echo "stopping stray opencode server pid $p ($exe) on port $port" >&2; kill -TERM "$p" || true; fi
            if [ "$i" -eq 15 ]; then kill -KILL "$p" || true; fi
          done
          sleep 0.5
        done
        echo "port $port still busy after 15 s" >&2
      '';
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
              # Never give up: a unit that hit a start limit stayed down for 30 min while clients
              # started stray servers. The crash/OOM restart loop is slowed by the exponential
              # backoff below instead, and builds now OOM inside app-orchbuild.slice, not here.
              StartLimitIntervalSec = 0;
            };
            Service = {
              # Any `opencode` client that finds no server on the port starts its own detached
              # `serve --service` (reparented to PID 1, it outlives the client). This unit then exits 0
              # on the busy port every 5 s, hits the start limit and stays failed while the stray server,
              # outside every cgroup limit below, runs the agents (2026-12-07 to 12-08, across two
              # switches). So before each start, stop whatever opencode server holds the port: the unit
              # is the only owner. Sessions on the stray server end, as they would on a restart.
              ExecStartPre = "${evictStrayServer}";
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
          # `orch-build` (opencode/bin) runs each compile in its own transient scope (5 CPUs, half the
          # RAM per lane), which moves it out of opencode.service's cgroup. This slice gives those
          # scopes the same aggregate containment the service gives everything else: all lanes
          # together throttle at 60% of RAM and OOM inside the slice at 70%, never the desktop.
          # oom_score_adj 500 is inherited from the agent that started the build.
          systemd.user.slices.app-orchbuild = {
            Unit.Description = "Agent build lanes (orch-build)";
            Slice = {
              MemoryHigh = "60%";
              MemoryMax = "70%";
              MemorySwapMax = "25%";
              CPUWeight = 50;
              IOWeight = 50;
            };
          };
          # Uncapped orch-wt slots each own a cargo build dir under ~/.nosnap/cargo-build
          # (<2 hex>/<hash>, several GiB once it diverges from its reflinked seed). Weekly, delete
          # any build dir with no file written in 14 days and no build holding its lock: it was a
          # finished or abandoned worktree's, and a slot that comes back just rebuilds cold.
          systemd.user.services.cargo-build-gc = {
            Unit.Description = "Delete cargo build dirs unused for 14 days";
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
                      if [ -n "$(find "$d" -mtime -14 -print -quit)" ]; then continue; fi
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
            Unit.Description = "Weekly cleanup of stale cargo build dirs";
            Timer = {
              OnCalendar = "weekly";
              Persistent = true;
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
      # Chromium for browse (https://github.com/anomalyco/browse): its extension lets agents drive a
      # real browser through the `browse` MCP server. Firefox stays the default browser.
      environment.systemPackages = [ pkgs.chromium ];
      # Force-install the browse extension (Chrome Web Store id, from browse's browsers.rs) via
      # /etc/chromium/policies; Chromium fetches and updates it itself. Pairing it with the relay
      # (`browse install`) stays a one-time manual step: the token lives in ~/.local/share/browse.
      programs.chromium = {
        enable = true;
        extensions = [ "mfnicocicmmlkpjnaffgihfjhdgjkdjg" ];
      };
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
