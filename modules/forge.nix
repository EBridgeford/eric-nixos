# Forge (https://github.com/0xtlt/forge): the Rust toolchain every checkout builds, checks and tests with.
# `forge` takes cargo's command line, compiles with its own backend (LLVM per crate only where it must) and shares
# compiled crates between checkouts through one content-addressed store, as reflink clones on btrfs. Plain `cargo`
# (nixpkgs) stays on PATH as the fallback; nothing wraps or redirects it.
#
# - The store is bound here, in the wrapper (FORGE_HOME), never in a session variable (README "State and launch
#   sites"). On Linux it sits in ~/.nosnap, outside the hourly /home snapshots, on the same btrfs filesystem as the
#   checkouts and worktrees.
# - _forge/btrfs-subvolume-reflink.patch: Forge treats a different st_dev as a different filesystem, so it copies
#   instead of cloning between btrfs subvolumes (~ and ~/.nosnap). The patch compares the btrfs filesystem UUID.
#   Drop it once upstream fixes this.
# - Same revision as a-rust-project's flake input, so both use one toolchain and one store layout.
# - New opencode worktrees are reflink copies of their checkout with built dependencies seeded by Forge
#   (opencode/plugins/cow-worktrees). Daily timers keep the store under a budget and remove worktrees that are
#   clean, merged and idle.
{ inputs, ... }:
let
  storeBudget = "80G";
  storeMaxAge = "14d";
  worktreeIdleDays = 3;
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
      inherit (pkgs.stdenv.hostPlatform) system isLinux isDarwin;
      forgeFlake = inputs.forge;
      forgePkgs = import forgeFlake.inputs.nixpkgs {
        inherit system;
        overlays = [ forgeFlake.inputs.rust-overlay.overlays.default ];
      };
      # The toolchain the plugin is built for (rust-toolchain.toml in the forge input), with the std of the
      # targets builds here use. On x86_64-linux this is the same list as a-rust-project's nix/forge.nix.
      toolchain =
        (forgePkgs.rust-bin.fromRustupToolchainFile "${forgeFlake}/rust-toolchain.toml").override
          {
            targets =
              lib.optionals isLinux [
                "x86_64-unknown-linux-gnu"
                "aarch64-unknown-linux-gnu"
              ]
              ++ lib.optional isDarwin "aarch64-apple-darwin"
              ++ [ "wasm32-unknown-unknown" ];
          };
      unwrapped = forgeFlake.packages.${system}.forge-unwrapped.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./_forge/btrfs-subvolume-reflink.patch ];
      });
      plugin = "librustc_codegen_forge.${if isDarwin then "dylib" else "so"}";
      forgeHome =
        if isLinux then
          "${config.home.homeDirectory}/.nosnap/forge"
        else
          "${config.home.homeDirectory}/.forge";
      forge = pkgs.symlinkJoin {
        name = "forge-${unwrapped.version}";
        paths = [ unwrapped ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        # cargo-nextest serves `forge nextest`. The toolchain goes last on PATH: forge passes it to cargo itself.
        postBuild = ''
          rm "$out/bin/forge"
          makeWrapper "${unwrapped}/bin/forge" "$out/bin/forge" \
            --set-default FORGE_HOME "${forgeHome}" \
            --set-default FORGE_CARGO "${toolchain}/bin/cargo" \
            --set-default FORGE_RUSTC "${toolchain}/bin/rustc" \
            --set-default FORGE_BACKEND "${unwrapped}/backend/${plugin}" \
            --suffix PATH : "${
              lib.makeBinPath [
                pkgs.cargo-nextest
                toolchain
                pkgs.stdenv.cc
              ]
            }"
        '';
        meta = unwrapped.meta // {
          mainProgram = "forge";
        };
      };
    in
    {
      home.packages = [ forge ];

      # opencode creates worktrees through this strategy: reflink copies of the checkout's clean tracked files,
      # then `forge worktree seed` from the source checkout's target/. Linux only (GNU cp, btrfs).
      opencode.settings.plugins = lib.optional isLinux {
        package = "${../opencode/plugins/cow-worktrees}";
        options.forge = lib.getExe forge;
      };

      systemd.user = lib.mkIf isLinux {
        services = {
          forge-store-gc = {
            Unit.Description = "Prune Forge's store: entries unused for ${storeMaxAge}, then down to ${storeBudget}";
            Service = {
              Type = "oneshot";
              Nice = 19;
              IOSchedulingClass = "idle";
              # A store busy with a build is skipped; the next run collects it.
              ExecStart = "${lib.getExe forge} store gc --older-than ${storeMaxAge} --max-size ${storeBudget} --lock-timeout 0";
              SuccessExitStatus = [ 1 ];
            };
          };
          worktree-gc = {
            Unit.Description = "Remove agent worktrees that are clean, merged and idle for ${toString worktreeIdleDays} days";
            Service = {
              Type = "oneshot";
              Nice = 19;
              IOSchedulingClass = "idle";
              Environment = [
                "WORKTREE_GC_IDLE_DAYS=${toString worktreeIdleDays}"
                "WORKTREE_GC_ROOTS=${config.home.homeDirectory}/.nosnap/worktrees:${config.home.homeDirectory}/.local/share/opencode/worktree"
              ];
              ExecStart = lib.getExe (
                pkgs.writeShellApplication {
                  name = "worktree-gc";
                  runtimeInputs = with pkgs; [
                    coreutils
                    findutils
                    gawk
                    git
                    gnugrep
                  ];
                  text = builtins.readFile ./scripts/worktree-gc.sh;
                }
              );
            };
          };
        };
        timers = {
          forge-store-gc = {
            Unit.Description = "Daily Forge store pruning";
            Timer = {
              OnCalendar = "daily";
              Persistent = true;
            };
            Install.WantedBy = [ "timers.target" ];
          };
          worktree-gc = {
            Unit.Description = "Daily removal of finished agent worktrees";
            Timer = {
              OnCalendar = "daily";
              Persistent = true;
            };
            Install.WantedBy = [ "timers.target" ];
          };
        };
      };
    };
}
