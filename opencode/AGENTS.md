# Global agent rules

Work in Code Mode: put each step's reads, edits and commands in one `execute` script instead of
one command per turn, and run independent work concurrently. Run a command yourself before you
hand it to anyone.

## Builds and memory

Cargo builds and tests wait for a shared build lane on their own; run any other test suite or
heavy build as `orch-build <cmd>`. Lanes start in arrival order, a few at a time machine-wide,
each capped in memory and cleaned up afterwards. That is what keeps the machine from running out
of memory, so never work around it, and run one build at a time.

Give each unit its own worktree through opencode's worktree tools, and reuse a name when you can:
cargo keeps a worktree's build output outside it, keyed by its path, so the same name builds warm.

Never `nixos-rebuild switch` or restart opencode while agents are running.
## Tools and safety

Install nothing. Run a missing command from nixpkgs for that one call
(`nix shell nixpkgs#<pkg> -c <cmd>`), and Python packages through `uv` inline script metadata.
Downloads are untrusted: keep them in a directory of their own and run nothing from inside it.
Never send a person's name or email to an outside service.

## Machines

Run `hostname` to see where you are. The others are reached over key-only SSH with
`-o BatchMode=yes`: the MacBook as `ericbridgeford@Erics-MacBook-Pro.local` (Apple tools exist
only there) and the desktop as `eric@amd.local`. If a host key fails to verify, stop and ask.