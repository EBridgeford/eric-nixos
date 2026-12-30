# eric-nixos

NixOS 26.11 desktops `amd` and `nvidia` (home-manager, niri 26.12 with the Noctalia 5.8 shell) and the Mac `macbook` (nix-darwin 26.11).

| Host | Platform | Install |
|---|---|---|
| `amd` | AMD iGPU | installer image, `scripts/install.sh`, or `migrate.sh` |
| `nvidia` | Nvidia Turing+ | installer image, `scripts/install.sh`, or `migrate.sh` |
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
modules/gaming.nix       Steam, Proton, gamemode, gamescope; hex.nix: Hex, voice dictation on all three machines;
                         voice-chat.nix: Discord and its filtered microphone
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

## Fresh install (erases the chosen drive)
Back up and turn Secure Boot **off**. Then:

1. Build the host's image, `nix build .#nvidia-installer-iso -o iso` (or `amd-…`), and write `iso/iso/*.iso` to a USB stick. It holds the finished system, unfree software included, so do not publish it.
2. Boot the stick in UEFI mode. The installer starts by itself: pick the drive by its number (read the list: the order can change between boots), type the login password twice, and wait. Picking the drive is the confirmation. No network is needed; with a cable plugged in, `~/eric-nixos` also gets its Git history.
3. Remove the stick and press Enter. What is left to do by hand is in `~/after-install.txt`.

Ctrl+C leaves a shell; `install-nvidia [disk]` starts it again. Only the chosen drive is written to, boot loader included. The firmware gets a new first boot entry, "Linux Boot Manager", and keeps the others: to start Windows from another drive, pick it in the firmware's boot menu at power-on.

The `nvidia` image boots with `nomodeset`: without it the 3080 Ti's screen goes black as soon as the installer starts.

Without the image, from the NixOS 26.11 minimal ISO (for `nvidia`, press `e` on its boot menu entry and add `nomodeset`) and online (`sudo nmtui`), building the system on the spot:

```sh
sudo -i
nix-shell -p git --run 'git clone https://github.com/EBridgeford/eric-nixos /root/eric-nixos'
/root/eric-nixos/scripts/install.sh amd     # or nvidia; disk as optional 2nd argument
```
## Migrate an existing NixOS (keeps partitions and /home)
Needs stock `/etc/nixos`, UEFI with a vfat `/boot`, single-line LUKS. As your normal user: clone to `~/eric-nixos`, then `~/eric-nixos/scripts/migrate.sh amd` (or `nvidia`). It keeps `system.stateVersion`, copies LUKS lines to `_carried-over.nix`, and stages the rebuild. After reboot: `sudo nix-channel --remove nixos`, then commit and push `modules/hosts/<host>`.

## Mac first activation
1. Determinate Nix stays. `gh repo clone <you>/eric-nixos ~/eric-nixos`.
2. Quit OpenCode clients and run `opencode service stop` (old `~/.opencode` copy).
3. `sudo nix run nix-darwin/nix-darwin-26.11#darwin-rebuild -- switch --flake ~/eric-nixos#macbook`. If it refuses over `/etc/bashrc` or `/etc/zshrc`, `sudo mv` each named file to `*.before-nix-darwin` and rerun.
4. Remove stale `~/.tmux.conf` and the Ghostty config under `~/Library/Application Support/` (home-manager backs them up as `*.hm-backup`). Then `chsh -s /run/current-system/sw/bin/bash` and open a new Ghostty window.
5. Identity: `git config --file ~/.config/git/work-identity user.name "Your Name"` (and `user.email`), for repositories under `~/work`. Without it, commits there are refused.
6. The OpenCode LaunchAgent `org.nix-community.home.opencode` runs `opencode serve --service` at login. Drop the old override pointing at `~/.local/bin/claude`: `opencode service unset env OPENCODE_CLAUDE_PATH`, then `opencode service restart`. Check: `launchctl print gui/$(id -u)/org.nix-community.home.opencode`, `opencode service status`, `~/Library/Logs/opencode.log`.
7. Hex moves from Homebrew to Nix: before the switch, quit it and run `brew uninstall --cask hex` (without `--zap`, which would delete its settings and history). Afterwards open it from `~/Applications/Home Manager Apps`. If macOS asks again, allow the microphone and Accessibility.

## First login (NixOS)
- `nmtui` for Wi-Fi; `gh auth login` (gh is git's credential helper); identity as Mac step 5.
- Commit generated files (Nix sees tracked files only) and push. Neovim: home-manager clones `meta.nvimRepo` to `~/.config/nvim` once.
- OpenCode: user unit `opencode` runs `opencode serve --service` from boot; clients find it via `~/.local/state/opencode/service.json`.
- Briefs: the `brief` and `weekly-review` agents (in `opencode/`) write date-named files to `~/briefs`; their schedules are OpenCode automations, recorded in `opencode/automations.json`.
- Hex downloads its speech model by itself after the first login; `hex status` says when it is ready. Its settings: run `hex`.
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
- `nvidia` stays black after the boot menu: restart and pick **NixOS (safe-graphics)** there. It is the same system without the Nvidia driver, with a text login (`eric`), network and SSH. Fix `~/eric-nixos`, then `nh os boot` and restart; `nh os switch` would start the desktop without a driver.

## Games
Steam, GE-Proton, gamemode and gamescope are the same on both desktops (`modules/gaming.nix`). Once per machine, in Steam: Settings → Storage → add `~/.nosnap/steam` and make it the default (outside the `/home` snapshots, so deleting a game frees its space); Settings → Compatibility → pick a default Proton.

Launch options are per game (Properties → General). Start with the first and add another only for the problem it names:

| Launch options | For |
|---|---|
| `gamemoderun %command%` | every game; it also holds off the idle lock |
| `PROTON_ENABLE_WAYLAND=1 gamemoderun %command%` | pointer or window trouble (GE-Proton) |
| `DXVK_CONFIG="dxvk.enableNvRawAccessChains=False" gamemoderun %command%` | nvidia: Deadlock's picture freezes while the sound goes on |
| `PROTON_NO_NTSYNC=1 gamemoderun %command%` | crashes at launch or in the first match |
| `env -u LD_PRELOAD gamescope -f -W <width> -H <height> --force-grab-cursor -- env LD_PRELOAD="$LD_PRELOAD" gamemoderun %command%` | the pointer still escapes, or the resolution is wrong |

gamescope runs inside niri, one game at a time. Moving `LD_PRELOAD` past it keeps the Steam overlay without the stutter that starts after some 20 minutes.

On nvidia the DisplayPort monitor runs at its highest rate, with VRR only while a game is fullscreen (`modules/hosts/nvidia`). If dark scenes flicker in a game, that is VRR on an OLED: cap its frame rate, or remove `on-demand=true`'s window rule.

## Voice chat
Discord's one setting per machine: User Settings → Voice & Video → Input Device → **Voice chat microphone**, then Noise Suppression → None (filtering twice only hurts your voice), and turn off echo cancellation if you wear headphones. That microphone (`modules/voice-chat.nix`) is the system's default one with everything but the near voice removed, a television's speech included. It learns who is near from the first words you say, so until then the TV can be heard. It runs on the CPU, adds about 80 ms, and only while an app records from it.

- Mod+Ctrl+M mutes or opens it; while it is muted, hold mouse 5 (the forward side button) to talk. Leave Discord itself on Voice Activity: its own push-to-talk needs a portal niri does not have. Games and browsers no longer see that button.
- Hex uses the unfiltered microphone, so muting the voice chat one never mutes dictation, and dictation works during a call. What you dictate is still heard in the call unless you mute first.
- Screen sharing picks its window or monitor in the portal's dialog. Discord on Linux shares the sound of the whole desktop or none.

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
| Right Alt (held, without Mod) | dictate with Hex; the text is pasted on release; does nothing in a game |
| Ctrl+M; mouse 5 (held, without Mod) | mute or open the voice chat microphone; talk while it is muted |
| Escape / Shift+E / Shift+Ctrl+E | lock / power menu / quit niri now, no confirmation |
| Ctrl+R | reload config |
| XF86 volume, mic, brightness, media | Noctalia, also when locked |

## Notes
- niri tiles by scrolling: windows sit in columns on an endless strip, workspaces are dynamic and vertical, and there are no pinned windows. Mod+left-drag moves and Mod+right-drag resizes are built into niri, so nothing is bound for them.
- Settings changed in Noctalia's own Settings window are saved in `~/.local/state/noctalia/settings.toml` and override `modules/noctalia.nix`.
- Neovim is a git checkout, not a flake input.
- `, <cmd>` runs an uninstalled program. `docker` is podman.