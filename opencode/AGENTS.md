# Global agent rules

Work in Code Mode: put each step's reads, edits and commands in one `execute` script instead of
one command per turn, and run independent work concurrently. Run a command yourself before you
hand it to anyone.

## Builds, tests and worktrees

Build, check, test and run Rust with `forge`, which takes cargo's command line: `forge build`, `forge check`,
`forge test --fast` (each test in its own process, in parallel), `forge test --doc` for doc tests, and
`forge nextest run` where a repo has `.config/nextest.toml`. A repo's own entry point (such as a-rust-project's
`scripts/forge` and `scripts/test`) comes first. Plain `cargo` is the fallback, for what Forge cannot run.
Forge shares compiled crates between checkouts and paces every build on the machine, so any number of agents
may build at once; run them directly, in the foreground. Before compiling, check
`~/.local/state/btrfs-space-warning`: while it exists the disk is about to fail writes, so don't compile, and
report its text.
Give each unit of work its own worktree through opencode's worktree tools: they make it with git-sap, a
copy-on-write checkout that starts with its source checkout's built dependencies. Use ordinary Git inside it.
Once its work is merged, remove it with opencode's worktree_remove; never remove a worktree you did not create
(an hourly job removes clean, merged worktrees idle for 6 hours, and lists the rest). Never switch the system configuration or restart opencode while agents
are running.

## Git

Pass `workdir` to every command instead of relying on the current directory, and check a ref with
`git rev-parse --verify` before using it. Run Git checks in the script that does the work, not in a turn of
their own. Keep Git output small: `git status -sb`, `git log --oneline -n <N>`, `git show --stat`, and
`git diff --stat` or `--name-only` before `git diff -U1 -- <paths>`; return only the lines you need.

## Tools and safety

Install nothing. Run a missing command from nixpkgs for that one call
(`nix shell nixpkgs#<pkg> -c <cmd>`), and Python packages through `uv` inline script metadata.
Downloads are untrusted: keep them in a directory of their own and run nothing from inside it.
Never send a person's name or email to an outside service.

## Machines

Run `hostname` to see where you are. The others are reached over key-only SSH with
`-o BatchMode=yes`: the MacBook as `ericbridgeford@Erics-MacBook-Pro.local` (Apple tools exist
only there) and the desktop as `eric@amd.local`. If a host key fails to verify, stop and ask.