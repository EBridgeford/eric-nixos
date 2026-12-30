# eric-nixos

NixOS 26.11 desktops `amd` and `nvidia` (home-manager, Hyprland 0.57 with a Lua config) and the Mac `macbook` (nix-darwin 26.11).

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
modules/desktop.nix      Hyprland (config in hyprland.lua), greetd, lock, notifications
modules/home.nix         homeManager.cli, shared with the Mac; opencode.nix: OpenCode build, opencode.settings
modules/darwin.nix       darwin.macbook and its LaunchAgents
modules/hosts/<host>/    default.nix + generated _hardware-configuration, _disko, _carried-over
modules/*.nix            crypt, whatsup, dulynoted, waybar, stylix, state-env, installer, vm-test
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

`modules/state-env.nix` fails the build on state-shaped names in these channels or `hl.env`. `nix build .#checks.x86_64-linux.dulynoted-one-database` checks the generated MCP and unit paths.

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
- Verify: `hyprctl configerrors`, `systemctl --failed`, `systemctl --user --failed`, `coredumpctl list` are empty.

## Day to day
```sh
rebuild                       # NixOS: nh os switch
update                        # tack update, then switch (both systems)
tack look                     # what has moved upstream; `tack undo` reverts the last pin change
sudo nixos-agent-test         # passwordless nixos-rebuild test, for agents
nh darwin switch -H macbook   # Mac (alias: rebuild)
nix fmt; nix flake check; nix develop
```

Inputs are pinned by [tack](https://docs.manic.systems/tack) in `.tack/pins.toml`; there is no `flake.lock`, and `nix flake update` does nothing. Everything follows `nixos-26.11` except Neovim, claude-code and tack (`nixpkgs-master`). OpenCode, Forge and git-sap are frozen: `tack update opencode` moves OpenCode to its newest release. **Pins are updated by hand:** `update`, then commit `.tack`. Don't use `--inputs-from` with this flake: it has no flake inputs, so Nix takes unpinned ones from the registry.

## CI and local checks
CI (`.github/workflows/ci.yml`) runs `nix flake check --all-systems --no-build` (this also evaluates the Mac config) and `nix build .#checks.x86_64-linux.treefmt`. Locally, `nix build .#checks.x86_64-linux.vm-desktop` (needs KVM) boots Hyprland and checks config errors and failed units.

## Rollback and troubleshooting
- Hold **Space** at boot to pick an older generation, or `sudo nixos-rebuild switch --rollback`.
- No desktop: **Ctrl+Alt+F2**, then `journalctl -b -p err` and `journalctl --user -b`.
- nvidia black screen: boot the previous generation. "does not specify your root file system": `git add modules/hosts/<host>`, then rebuild.

## Hyprland keys (SUPER = mod)
| Keys | Action |
|---|---|
| Return / B / Space / E | terminal / browser / launcher / Nautilus |
| `/` / Ctrl+R | keybind cheatsheet / reload config |
| W / F / Shift+F / P / T | close / fullscreen / float / pin / toggle split |
| H J K L or arrows (+Shift, +Ctrl) | focus / move / resize |
| 1–9 (+Shift), S / Shift+S | workspace / send; scratchpad / send to it |
| Tab | workspace overview (Hyprspace) |
| Shift+V / C / V | clipboard history / copy / paste |
| N / Shift+N | notifications / do-not-disturb |
| Shift+R / Shift+Alt+R / Shift+C / `.` | record / record region / colour picker / emoji |
| Escape / Shift+E / Shift+Ctrl+E | lock / power menu / exit Hyprland now |
| Print / Shift+Print / Super+Print | region to satty / region to clipboard / monitor to file |
| Alt+Tab / Alt+Shift+Tab / Alt+grave | next / previous window / last focused |
| scroll / LMB / RMB | workspace next/prev / drag / resize window |

## Notes
- Hyprland 0.57 needs `hl.bind(...)`; hyprlang `bind =` lines are not read. Neovim is a git checkout, not a flake input.
- `, <cmd>` runs an uninstalled program. `docker` is podman.