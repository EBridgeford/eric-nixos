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

Three build lanes per machine: wrap **every** command that can compile — the gate,
`cargo test/check/build/bench`, experiments, release and LTO builds — as `orch-build <cmd>`,
with only that one command inside it. `orch-build` runs at most 3 compiles at once across all
agents (a 4th waits for a lane) and, on Linux, puts each in a systemd scope capped at 5 CPUs,
half the machine's RAM and 2 GB swap, so cargo runs `-j5` by itself. Non-build work stays outside it: sleeps
and polling, git, ssh/Mac steps, model calls, reads, and whole multi-step scripts. The lanes
are the RAM bound (unbounded parallel cold builds once exhausted RAM and crashed the desktop),
so nothing that compiles runs unwrapped, and never nest `orch-build` or wrap it in `flock`. Never sleep-poll: run long commands in the
foreground with a large `timeout`, and launch fan-out scripts with `background: true`.

- Don't create a worktree per task: `orch-wt acquire <repo> <id>` checks out `orch/<id>` in a
  free `.wt-<repo>-slot<k>` whose build dir is already warm (new slots are seed-copied) and
  prints its path. It resets a reused slot with `git reset --hard` + `git clean -fd`; never
  `-x`, which deletes the warm ignored `target/` on hosts without a build dir.
- Merge before you release: gate in the slot, run `git -C <main repo> merge --ff-only
  orch/<id>` from the main checkout, then `orch-wt release <path>`. Release refuses a slot
  whose branch is not merged unless you pass `--force`.
- A busy marker records the claiming process, session and start time. Under opencode the
  claiming process is the long-lived server, so a slot left busy by a killed agent is only
  reclaimed automatically after 12 h (`ORCH_WT_STALE_HOURS`): whoever aborts a unit frees its
  slot with `orch-wt release --force <path>` (its branch `orch/<id>` keeps the commits).
- Never point two live worktrees at one cargo build dir: freshness is mtime-based, so a
  worktree with older edits can silently test a neighbour's stale binary (false PASS/FAIL).
- Never `nixos-rebuild switch` or restart the opencode service mid-batch: it SIGTERMs running
  agents and swaps instructions under them. Deploy instruction edits between batches.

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
