# Global agent rules

## Python scripts with dependencies

When a Python script needs third-party packages (Pillow, numpy, requests, ...), don't
`pip install`, don't rely on `nix shell nixpkgs#python3Packages.*` (the interpreter
from a separate installable can't import them), and don't assume a package is installed.
Use `uv` with PEP 723 inline script metadata instead:

```python
# /// script
# requires-python = ">=3.12"
# dependencies = ["pillow"]
# ///
from PIL import Image
...
```

Run it with `uv run path/to/script.py`. For a quick one-liner, use
`uv run --with pillow python -c '...'`.

- Put scripts in a scratch or project `scripts/` directory, not next to untrusted
  downloaded files.
- Every command you hand someone else must work verbatim from a fresh shell: run it once
  yourself before reporting it.
- On NixOS, `uv` uses its own managed CPython (via nix-ld), so prebuilt wheels work. Don't
  point uv at the nix `python3`; wheels fail with `libz.so.1: cannot open shared object file`.

## Missing commands

Don't install packages or edit the system config to get a tool you need for a task. Run it
from nixpkgs for that one command instead:

```bash
nix shell nixpkgs#imagemagick -c magick in.png -resize 50% out.png
nix shell nixpkgs#sqlite -c sqlite3 -readonly app.db '.tables'
nix shell nixpkgs#ffmpeg nixpkgs#openssl -c sh -c 'ffprobe in.m4a; openssl sha256 in.m4a'
```

- `nixpkgs` is pinned to the system's nixpkgs in the flake registry, so this is fast and
  mostly comes from cache. Don't use `github:NixOS/nixpkgs` or other refs.
- If you don't know the package name, find it with
  `nix-locate --minimal --whole-name --at-root /bin/<command>`. It prints names like
  `sqlite.bin` or `imagemagick.out`. Leave off the suffix (`nixpkgs#sqlite`), and when
  several packages match, pick the one with the plain name (`ffmpeg`, not `jellyfin-ffmpeg`).
- Don't use comma (`,`): it can stop and ask you to choose between packages.
- Common ones: `sqlite` (sqlite3), `imagemagick` (magick, convert, identify), `ffmpeg`
  (ffmpeg, ffprobe), `nodejs` (node, npx), `openssl`, `bc`, `yq-go` (yq), `deadnix`,
  `statix`, `nix-diff`, `alsa-utils` (arecord), `pulseaudio` (pactl).
- Python libraries are the exception: use `uv` as described above.
- Apple tools (`xcrun`, `swift`, `plutil`, `sips`, `launchctl`) only exist on the
  MacBook. Run them there over SSH.

## Builds and worktrees

Wrap every command that compiles or runs a test suite (the gate, `cargo build/test/check/bench`,
`pytest`, `bun test`, `nix build`, release and LTO builds) as `orch-build <cmd>`, one command per
call, never nested or wrapped in `flock`. It runs 3 at once machine-wide, in arrival order, each
capped at 5 CPUs and half the RAM, and stops whatever the command left running; git, reads, ssh
and model calls stay outside it. Run long commands in the foreground with a large `timeout`;
never sleep-poll.

Work in a worktree from `orch-wt acquire <repo> <id> [base branch]` (ids without `/`): it
prints the path, reuses a free warm slot or creates a new one, so there is no limit. Merge its
branch into the base, then `orch-wt release <path>`; whoever aborts a unit frees it with
`orch-wt release --force <path>` (the branch keeps its commits). Never `git clean -x` a slot:
it deletes the warm build dir.

Never `nixos-rebuild switch` or restart the opencode service while agents are running: it
kills them mid-edit.
## State and launch sites

Where a program keeps its state belongs in the module and at its launch site, never in a session
environment (`environment.variables`, `environment.sessionVariables`, `home.sessionVariables`,
`systemd.user.sessionVariables`, `hl.env`): each reaches some starts of a program and not others, so
a second store appears with no error. Bind the path once in the module and pass it at every launch
site (a flag in the unit/MCP command, or a path compiled into the package).
`modules/state-env.nix` fails the build otherwise, and `checks.x86_64-linux.dulynoted-one-database`
reads the generated files; the rule and its table are in README "State and launch sites". Check
what a program actually resolved with `dulynoted stats` or `opencode debug paths`.
## Machines on the home network

This file is shared by every machine in the user's eric-nixos config. Run `hostname`
to see which one you are on. Reach the other machines by their mDNS `.local` name over
key-only SSH (a bare `amd` also resolves via the router's DNS, but use
`.local` because it doesn't depend on the Mac's DNS settings):

- **MacBook** (nix-darwin config `macbook`): `ssh ericbridgeford@Erics-MacBook-Pro.local`
  (the Mac account is `ericbridgeford`, not `eric`)
- **amd** (NixOS desktop): `ssh eric@amd.local`

Use `-o BatchMode=yes` so a missing key fails instead of waiting for a password. If SSH
stops with "Host key verification failed" or a changed-key warning, stop and ask the user.
Don't add `StrictHostKeyChecking=no` or `accept-new`, and don't edit `known_hosts`.
