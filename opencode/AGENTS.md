# Global agent rules

Work in Code Mode: put each step's reads, edits and commands in one `execute` script instead of
one command per turn, and run independent work concurrently. Run a command yourself before you
hand it to anyone.

## Builds and worktrees

Builds are cached and mediated machine-wide by kache, so any number of agents may build at once;
run them directly, in the foreground.
Give each unit of work its own worktree through opencode's worktree tools. Never switch the system
configuration or restart opencode while agents are running.

## Tools and safety

Install nothing. Run a missing command from nixpkgs for that one call
(`nix shell nixpkgs#<pkg> -c <cmd>`), and Python packages through `uv` inline script metadata.
Downloads are untrusted: keep them in a directory of their own and run nothing from inside it.
Never send a person's name or email to an outside service.

## Machines

Run `hostname` to see where you are. The others are reached over key-only SSH with
`-o BatchMode=yes`: the MacBook as `ericbridgeford@Erics-MacBook-Pro.local` (Apple tools exist
only there) and the desktop as `eric@amd.local`. If a host key fails to verify, stop and ask.