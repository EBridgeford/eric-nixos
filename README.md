# eric-nixos

NixOS 26.11 desktops `amd` and `nvidia` (home-manager, niri 26.12 with the Noctalia 5.8 shell) and the Mac `macbook` (nix-darwin 26.11).

| Host | Platform | Install |
|---|---|---|
| `amd` | AMD iGPU | `scripts/install.sh`, bootstrap ISO, or `migrate.sh` |
| `nvidia` | Nvidia Turing+ | `scripts/install.sh` or `migrate.sh` |
| `macbook` | aarch64-darwin | nix-darwin activation (nothing erased) |

## Layout
Every `modules/**/*.nix` is a flake-parts module, imported automatically (paths with `/_` are skipped). Personal values are `meta` in `modules/flake.nix`; the personal git identity is in `modules/home.nix`, the work one in `~/.config/git/work-identity` (never in this public repository).

```
modules/flake.nix        meta, systems, treefmt, devshell, host wiring
modules/system.nix       boot, hardening, snapshots, user, SSH; services.nix: audio, graphics, OpenCode unit; forge.nix: Forge, the Rust toolchain, and its store and worktree timers
modules/desktop.nix      niri session, greetd, session helpers
modules/niri.kdl         niri config; @baseXX@ placeholders filled from stylix
modules/noctalia.nix     Noctalia shell: bar, launcher, notifications, lock, idle, wallpaper, night light, clipboard, polkit
modules/_desktop/wallpapers.nix  wallpapers drawn from the palette at build time
modules/scripts/         scratchpad.sh, record-screen.sh, and the maintenance scripts
modules/home.nix         homeManager.cli, shared with the Mac; opencode.nix: OpenCode build, opencode.settings
modules/darwin.nix       darwin.macbook and its LaunchAgents
modules/hosts/<host>/    default.nix + generated _hardware-configuration, _disko, _carried-over
modules/*.nix            crypt, whatsup, dulynoted, stylix, state-env, installer, vm-test
scripts/install.sh       fresh install (erases the disk); migrate.sh adopts an existing NixOS
```
## Add a feature or host
- **Linux:** `modules/<name>.nix` sets `flake.modules.nixos.workstation`; user settings go in `flake.modules.homeManager.workstation`. **Mac:** `flake.modules.darwin.macbook`. **Both:** `flake.modules.homeManager.cli`.
- **OpenCode MCP server or permission:** `opencode.settings`, never a second `opencode.json`.
- **Host:** `modules/hosts/<host>/default.nix` sets `configurations.nixos.<host>` importing `flake.modules.nixos.workstation`. Never bump `system.stateVersion`.

## State and launch sites
Bind a program's state path once, in its module, and pass it at each launch site (a unit or MCP flag, or a path compiled into the package). Never put it in a session environment: each channel reaches different processes.

| Channel | Reaches | Misses |
|---|---|---|
| `environment.variables` (NixOS) | login shells | units, GUI apps, MCP servers |
| `environment.sessionVariables` (NixOS) | PAM sessions after the switch | system units |
| `home.sessionVariables` | login shells | user manager, units, MCP servers |
| `systemd.user.sessionVariables` | user manager, next start | shells, system units |
| launchd `EnvironmentVariables` (Mac) | that one agent | everything else |

`modules/state-env.nix` fails the build on state-shaped names in these channels or `niri.kdl`'s `environment` block. `nix build .#checks.x86_64-linux.dulynoted-one-database` checks the generated MCP and unit paths.

## Fresh install (erases the chosen disk)
Back up, turn Secure Boot **off**, boot the NixOS 26.11 minimal ISO (UEFI), and get online (`sudo nmtui`). Then:

```sh
sudo -i
nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos /root/eric-nixos'
/root/eric-nixos/scripts/install.sh amd     # or nvidia; disk as optional 2nd argument
```

The script asks for the disk and host name, partitions with disko, runs `nixos-install`, sets the user's password, and copies the repo to `~/eric-nixos`. Root has no password.

**Bootstrap ISO (amd):** `nix build .#amd-installer-iso -o iso`, boot it, get online, run `install-amd [disk]`. Then adopt the real history: `git remote add origin https://github.com/EBridgeford/eric-nixos.git`, `git fetch origin && git reset origin/main && git add modules/hosts/amd`, commit, push.

## Migrate an existing NixOS (keeps partitions and /home)
Needs stock `/etc/nixos`, UEFI with a vfat `/boot`, single-line LUKS. As your normal user: clone to `~/eric-nixos`, then `~/eric-nixos/scripts/migrate.sh amd` (or `nvidia`). It keeps `system.stateVersion`, copies LUKS lines to `_carried-over.nix`, and stages the rebuild. After reboot: `sudo nix-channel --remove nixos`, then commit and push `modules/hosts/<host>`.

## Mac first activation
1. Determinate Nix stays. `gh repo clone <you>/eric-nixos ~/eric-nixos`.
2. Quit OpenCode clients and run `opencode service stop` (old `~/.opencode` copy).
3. `sudo nix run nix-darwin/nix-darwin-26.11#darwin-rebuild -- switch --flake ~/eric-nixos#macbook`. If it refuses over `/etc/bashrc` or `/etc/zshrc`, `sudo mv` each named file to `*.before-nix-darwin` and rerun.
4. Remove stale `~/.tmux.conf` and the Ghostty config under `~/Library/Application Support/` (home-manager backs them up as `*.hm-backup`). Then `chsh -s /run/current-system/sw/bin/bash` and open a new Ghostty window.
5. Identity: `git config --file ~/.config/git/work-identity user.name "Your Name"` (and `user.email`), for repositories under `~/work`. Without it, commits there are refused.
6. The OpenCode LaunchAgent `org.nix-community.home.opencode` runs `opencode serve --service` at login. Drop the old override pointing at `~/.local/bin/claude`: `opencode service unset env OPENCODE_CLAUDE_PATH`, then `opencode service restart`. Check: `launchctl print gui/$(id -u)/org.nix-community.home.opencode`, `opencode service status`, `~/Library/Logs/opencode.log`.

## First login (NixOS)
- `nmtui` for Wi-Fi; `gh auth login` (gh is git's credential helper); identity as Mac step 5.
- Commit generated files (Nix sees tracked files only) and push. Neovim: home-manager clones `meta.nvimRepo` to `~/.config/nvim` once.
- OpenCode: user unit `opencode` runs `opencode serve --service` from boot; clients find it via `~/.local/state/opencode/service.json`.
- Briefs: the `brief` and `weekly-review` agents (in `opencode/`) write date-named files to `~/briefs`; their schedules are OpenCode automations, recorded in `opencode/automations.json`.
- Verify: `niri validate` and `noctalia config validate` pass, and `systemctl --failed`, `systemctl --user --failed`, `coredumpctl list` are empty.

## Day to day
```sh
rebuild                       # NixOS: nh os switch
update                        # tack update, then switch (both systems)
tack look                     # what has moved upstream; `tack undo` reverts the last pin change
sudo nixos-agent-test         # passwordless nixos-rebuild test, for agents
nh darwin switch -H macbook   # Mac (alias: rebuild)
nix fmt; nix flake check; nix develop
```

Inputs are pinned by [tack](https://docs.manic.systems/tack) in `.tack/pins.toml`; there is no `flake.lock`, and `nix flake update` does nothing. Everything follows `nixos-26.11` except Neovim, claude-code, niri, Noctalia and tack (`nixpkgs-master`). OpenCode, Forge and git-sap are frozen: `tack update opencode` moves OpenCode to its newest release. **Pins are updated by hand:** `update`, then commit `.tack`. Don't use `--inputs-from` with this flake: it has no flake inputs, so Nix takes unpinned ones from the registry.

## CI and local checks
CI (`.github/workflows/ci.yml`) runs `nix flake check --all-systems --no-build` (this also evaluates the Mac config) and `nix build .#checks.x86_64-linux.treefmt`. Locally, `nix build .#checks.x86_64-linux.vm-desktop` (needs KVM) boots niri with Noctalia and checks the session, the lock and failed units.

## Rollback and troubleshooting
- Hold **Space** at boot to pick an older generation, or `sudo nixos-rebuild switch --rollback`.
- No desktop: **Ctrl+Alt+F2**, then `journalctl -b -p err` and `journalctl --user -b`.
- nvidia black screen: boot the previous generation. "does not specify your root file system": `git add modules/hosts/<host>`, then rebuild.

## niri keys (SUPER = mod)
| Keys | Action |
|---|---|
| Return / B / Space / E | terminal / browser / launcher / Nautilus |
| `/` | key overlay (niri's list of these binds) |
| W / F / Shift+F | close / fullscreen / float |
| M / T / R / G | maximize column / tabbed column / preset column width / center column |
| `[` / `]` | consume or expel window left / right |
| H J K L or arrows | focus column or monitor / focus window or workspace |
| Shift + H J K L or arrows | move column or monitor / move window or workspace |
| Ctrl + H / L, Ctrl + J / K | column width -40 / +40; window height +40 / -40 |
| Alt+Tab / Alt+Shift+Tab | next / previous window |
| Alt+Grave | previously focused window |
| Tab, or Mod alone on release | workspace overview |
| 1–9 (+Shift) | workspace / move window there without following it |
| Wheel down / up | next / previous workspace |
| S / Shift+S | scratchpad / send window to it |
| Shift+V / C / V | clipboard history / copy / paste |
| N / Shift+N | notifications / do-not-disturb |
| Shift+R / Shift+Alt+R / Shift+C / `.` | record / record region / colour picker / emoji |
| Print / Shift+Print / Mod+Print | annotated region / region to clipboard / monitor to file |
| Escape / Shift+E / Shift+Ctrl+E | lock / power menu / quit niri now, no confirmation |
| Ctrl+R | reload config |
| XF86 volume, mic, brightness, media | Noctalia, also when locked |

## Notes
- niri is not a tiling WM: windows sit in columns on an endless strip, workspaces are dynamic and vertical, and there are no pinned windows. Mod+left-drag moves and Mod+right-drag resizes are built into niri, so nothing is bound for them.
- Settings changed in Noctalia's own Settings window are saved in `~/.local/state/noctalia/settings.toml` and override `modules/noctalia.nix`.
- Neovim is a git checkout, not a flake input.
- `, <cmd>` runs an uninstalled program. `docker` is podman.