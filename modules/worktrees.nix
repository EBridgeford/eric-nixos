# Agent worktrees. opencode creates and removes them through opencode/plugins/sap-worktrees, with git-sap
# (~/projects/sap-linux, a Linux/btrfs port of https://github.com/rtzll/sap): ordinary linked worktrees whose tracked
# files are reflink clones of the source checkout's, each verified against its blob. A Rust worktree then gets its
# source checkout's built dependencies from `forge worktree seed`.
#
# Where: ~/.nosnap/worktrees, outside the hourly /home snapshots. Reflinks cross btrfs subvolumes, and sap stages
# beside the destination (renames cannot cross them), so the checkouts can stay in ~. target/ is a plain
# directory: the whole subvolume is unsnapshotted.
#
# git-sap is the Blood build in that checkout (`blood build --release -o git-sap`), not a Nix package: the
# Blood release binary runs only through nix-ld, which the build sandbox lacks. Without it the plugin checks
# out with Git, and nothing else changes.
#
# Cleanup, two ways, both through `git worktree remove` (never deletes tracked changes or untracked files
# without force, never deletes a branch):
# - opencode's worktree_remove (agents call it once their work is merged, opencode/AGENTS.md; opencode also calls
#   it to roll back a failed create).
# - worktree-gc, hourly: removes worktrees that are clean, merged into their repository's default branch, idle for
#   idleHours and not anyone's working directory; lists every other one with the reason. Also clears sap staging
#   left over a day by failed creations.
_:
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
    in
    lib.mkIf isLinux {
      opencode.settings = {
        worktree.directory = "${home}/.nosnap/worktrees";
        plugins = [
          {
            package = "${../opencode/plugins/sap-worktrees}";
            options = {
              sap = "${home}/projects/sap-linux/git-sap";
              forge = lib.getExe config.forge.package;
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
              # ~/.nosnap/worktrees now; the other two hold worktrees from before.
              "WORKTREE_GC_ROOTS=${home}/.nosnap/worktrees:${home}/.worktrees:${home}/.local/share/opencode/worktree"
            ];
            ExecStart = lib.getExe (
              pkgs.writeShellApplication {
                name = "worktree-gc";
                runtimeInputs = [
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
