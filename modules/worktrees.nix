# Agent worktrees. opencode creates and removes them through opencode/plugins/twig-worktrees, with git-twig
# (https://github.com/leostera/git-twig): ordinary linked worktrees whose files are copy-on-write clones of a donor
# checkout, verified against the commit. A Rust worktree's target/ is a btrfs subvolume of its own, seeded by
# `forge worktree seed` from the source checkout.
#
# Where: ~/.worktrees, on the /home subvolume. Twig renames its staging (in the repository's .git/twigs) into the
# destination, and a rename cannot cross btrfs subvolumes, so worktrees must live on the subvolume of the checkouts'
# .git (not ~/.nosnap). Snapshots keep little of them: their files are clones of the checkout's, and target/ is a
# nested subvolume, which snapshots skip.
#
# Cleanup, two ways, both through `git twig remove` (Git's removal: never deletes tracked changes or untracked
# files without force, never deletes a branch):
# - opencode's worktree_remove (agents call it once their work is merged, opencode/AGENTS.md; opencode also calls
#   it to roll back a failed create).
# - worktree-gc, hourly: removes worktrees that are clean, merged into their repository's default branch, idle for
#   idleHours and not anyone's working directory; lists every other one with the reason. Also clears twig staging
#   left over a day by failed creations.
{ inputs, ... }:
let
  idleHours = 6;
in
{
  flake.modules.homeManager.cli =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) isLinux;
      home = config.home.homeDirectory;
      # From source at the pinned input (dependencies: anyhow, libc). Its tests need reflink filesystem images.
      git-twig = pkgs.rustPlatform.buildRustPackage {
        pname = "git-twig";
        version = (lib.importTOML "${inputs.git-twig}/Cargo.toml").workspace.package.version;
        src = inputs.git-twig;
        cargoLock.lockFile = "${inputs.git-twig}/Cargo.lock";
        cargoBuildFlags = [
          "-p"
          "git-twig"
        ];
        doCheck = false;
        postInstall = ''
          install -Dm644 crates/git-twig/man/git-twig.1 "$out/share/man/man1/git-twig.1"
        '';
        meta = {
          description = "Lightweight Git worktrees using native copy-on-write files";
          homepage = "https://github.com/leostera/git-twig";
          license = lib.licenses.mit;
          mainProgram = "git-twig";
        };
      };
    in
    lib.mkIf isLinux {
      home.packages = [ git-twig ];

      opencode.settings = {
        worktree.directory = "${home}/.worktrees";
        plugins = [
          {
            package = "${../opencode/plugins/twig-worktrees}";
            options = {
              twig = lib.getExe git-twig;
              forge = lib.getExe config.forge.package;
              btrfs = "${pkgs.btrfs-progs}/bin/btrfs";
            };
          }
        ];
      };

      systemd.user = {
        services.worktree-gc = {
          Unit.Description = "Remove agent worktrees that are clean, merged and idle for ${toString idleHours} hours";
          Service = {
            Type = "oneshot";
            Nice = 19;
            IOSchedulingClass = "idle";
            Environment = [
              "WORKTREE_GC_IDLE_HOURS=${toString idleHours}"
              # ~/.worktrees now; the other two hold worktrees from before.
              "WORKTREE_GC_ROOTS=${home}/.worktrees:${home}/.nosnap/worktrees:${home}/.local/share/opencode/worktree"
            ];
            ExecStart = lib.getExe (
              pkgs.writeShellApplication {
                name = "worktree-gc";
                runtimeInputs = [
                  git-twig
                  pkgs.coreutils
                  pkgs.findutils
                  pkgs.git
                  pkgs.gnugrep
                  pkgs.procps
                ];
                text = builtins.readFile ./scripts/worktree-gc.sh;
              }
            );
          };
        };
        timers.worktree-gc = {
          Unit.Description = "Hourly removal of finished agent worktrees";
          Timer = {
            OnCalendar = "hourly";
            Persistent = true;
          };
          Install.WantedBy = [ "timers.target" ];
        };
      };
    };
}
