# eric-nixos

AMD desktops `amd`/`nvidia` and an Apple Silicon Mac `macbook`: NixOS 26.11 + home-manager 26.11 + Hyprland 0.57 (Lua), nix-darwin 26.11.

| Host | Platform | Kernel | Install |
|---|---|---|---|
| `amd` | AMD iGPU | `linuxPackages_latest` | install.sh or migrate.sh |
| `nvidia` | Nvidia dGPU (Turing+, open modules) | default (6.18 LTS) | install.sh or migrate.sh |
| `macbook` | aarch64-darwin | macOS | nix-darwin first activation (nothing erased) |

## Layout
`flake.nix` = `flake-parts` + `import-tree ./modules`: every `*.nix` under `modules/` is a flake-parts module (paths containing `/_` are skipped) and is imported automatically.

```
flake.nix                 inputs + mkFlake (import-tree ./modules)
modules/flake.nix         meta (personal values), systems, treefmt, devshell, host wiring, darwin-eval check
modules/system.nix        nix/nh, boot, networking, firmware, hardening, snapshots, user, SSH, agent rebuild, dev tools
modules/services.nix      audio, bluetooth, printing, keyring, fonts, graphics, firefox, files, media, 1Password, opencode user service
modules/desktop.nix       hyprland, greetd, plymouth, launcher/powermenu, lock/idle, notifications, wallpaper, session helpers
modules/waybar.nix        waybar
modules/hyprland.lua      Hyprland config (read by desktop.nix)
modules/hypr-extras.nix   clip-menu, keybind cheatsheet, Hyprspace overview plugin
modules/stylix.nix        theme (base16 Kanagawa, fonts); NixOS and Mac
modules/home.nix          flake.modules.homeManager.cli: shell, git, terminal, tmux, neovim, ai
modules/opencode.nix      opencode config files; opencode.json is assembled from `opencode.settings`
modules/crypt.nix         Crypt mail: package, user service, MCP server, no-sending rules (Linux)
modules/whatsup.nix       whatsup calendar: package and MCP server (Linux)
modules/dulynoted.nix     dulynoted notes: service, tunnel, sync and MCP server (amd)
modules/state-env.nix     no state path in a session environment: assertion for NixOS and the Mac
modules/darwin.nix        the Mac (flake.modules.darwin.macbook + flake.darwinConfigurations.macbook), opencode LaunchAgent
modules/installer.nix     amd-installer bootstrap ISO
modules/vm-test.nix       checks.x86_64-linux.vm-desktop
modules/hosts/<host>/     default.nix + generated _hardware-configuration.nix, _disko.nix, _carried-over.nix
templates/disko-btrfs.nix GPT, 1G ESP at /boot, btrfs @root/@home/@nix (+ @home/.snapshots), zstd
scripts/install.sh        fresh install (erases the chosen disk)
scripts/migrate.sh        adopt an existing NixOS (keeps partitions and /home)
```

Personal values (user, macOS user, time zone, nvim repo, repo dir, SSH keys) are in `modules/flake.nix`; git identity is `~/.config/git/identity`, not in the repo.

## Add a feature or host
Feature: `modules/<name>.nix` adding `flake.modules.nixos.workstation = { pkgs, ... }: { ... };` (home-manager half inside as `home-manager.sharedModules = [ ({ pkgs, ... }: { ... }) ];`); Mac-only go to `flake.modules.darwin.macbook`, HM shared by both to `flake.modules.homeManager.cli` in `modules/home.nix`, or in its own `modules/<name>.nix` for a self-contained tool (see `crypt.nix`); several files may define `cli` and they merge. An MCP server or permission for opencode goes in `opencode.settings`, never in a second `opencode.json`.
Host: `modules/hosts/<host>/default.nix` setting `configurations.nixos.<host> = { pkgs, ... }: { imports = [ config.flake.modules.nixos.workstation ]; system.stateVersion = "26.11"; };` (never bump). Generated `_hardware-configuration.nix`, `_disko.nix` and `_carried-over.nix` are picked up by `modules/flake.nix`.

## State and launch sites
Where a program keeps its data is decided once, in the module, and passed at every place the program starts. Never in a
session environment: each channel below reaches a different set of processes, and none of them reaches all of them.

| channel | reaches | never reaches |
|---|---|---|
| `environment.variables` (NixOS) | login shells, via `/etc/profile` | units, GUI apps, MCP servers, a shell opened before the switch |
| `environment.sessionVariables` (NixOS) | PAM sessions started after it (graphical login, ssh), the systemd user manager at its next start | system units, anything a unit launches |
| `home.sessionVariables` | the user's login shells | the user manager, units, MCP servers |
| `systemd.user.sessionVariables` | the systemd user manager at its next start | shells, system units |
| launchd `EnvironmentVariables` (Mac) | that one agent | everything else on the Mac |

So bind the path once in the module, pass it at the launch site (a flag in the unit or MCP command, or a path compiled
into the package, like `services.dulynoted.finalPackage`), and leave it out of the session. Variables that are not state
locations (`SSH_AUTH_SOCK`, `EDITOR`, `PATH`) are fine. `modules/state-env.nix` fails the build if a state-shaped name
(`XDG_{DATA,CONFIG,STATE,CACHE}_HOME`, `*_DB`, `*_DATA_DIR`, `*_STATE_DIR`, `*_PROFILE`, `DULYNOTED_*`, `WHATSUP_*`, ...)
appears in one of those channels or in `hl.env`, and `nix build .#checks.x86_64-linux.dulynoted-one-database` reads the
generated `opencode.json` and `dulynoted.service` and fails if the MCP entry, the unit and the package's built-in path
disagree. To see what a program resolved: `dulynoted stats` (the `db=` line and where it came from), `opencode debug paths`.

## Fresh install (erases the chosen disk)
UEFI, Secure Boot **off**, back up first. Write the NixOS 26.11 minimal ISO (x86_64) to a USB stick (`dd` or balenaEtcher) and boot its **UEFI: ...** entry; network via Ethernet or `sudo nmtui`. `sudo -i`, then:

```sh
nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos /root/eric-nixos'
ls -l /dev/disk/by-id/ | grep -v -- -part
/root/eric-nixos/scripts/install.sh amd          # or nvidia; disk as optional 2nd argument
```

Type the host name to confirm. The script writes `_disko.nix` as `import ../../../templates/disko-btrfs.nix "<disk>"`, verifies the disk, partitions with disko, generates `_hardware-configuration.nix`, runs `nixos-install` (several GB, 15–45 min), asks for eric's password and copies the repo to `/home/eric/eric-nixos`. Root has no password; boot is systemd-boot → Plymouth → tuigreet → Hyprland.

### Bootstrap ISO for amd
`nix build .#amd-installer-iso -o iso` → `iso/iso/eric-nixos-amd-installer.iso`. Boot it (UEFI), get online, run `install-amd [disk]`: it copies the baked-in repo to `/root/eric-nixos` and runs `scripts/install.sh amd` (no clone or GitHub auth; no desktop closure in the ISO). The ISO is a snapshot; rebuild it after changes you want applied at install time. After first boot adopt the real history:

```sh
cd ~/eric-nixos && git remote add origin https://github.com/EBridgeford/eric-nixos.git
git fetch origin && git reset origin/main && git add modules/hosts/amd
git commit -m "amd: hardware + disko" && git push
```

## Migrate an existing NixOS (keeps partitions and /home)
Needs stock `/etc/nixos`, UEFI, a vfat ESP at `/boot`, login `eric`, single-line LUKS. As your normal user:

```sh
nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos ~/eric-nixos'
~/eric-nixos/scripts/migrate.sh amd              # or nvidia
```

It copies `hardware-configuration.nix` into the host dir, keeps the old `system.stateVersion`, copies single-line LUKS settings to `_carried-over.nix`, removes `_disko.nix`, lists settings it does not migrate (filesystems, swap, services, users — add what you need and re-run), and stages `nixos-rebuild boot --use-remote-sudo`. After reboot: `sudo nix-channel --remove nixos`, set the git identity (below), and `git add modules/hosts/<host> && git commit -m "<host>: migrate" && git push`. The hostname becomes `amd`/`nvidia`, `/etc/nixos` is left unused; if GRUB was installed pick "Linux Boot Manager" in firmware.

## Mac first activation
1. Determinate Nix stays installed (`nix.enable = false`); `gh repo clone <you>/eric-nixos ~/eric-nixos`.
2. `sudo nix run nix-darwin/nix-darwin-26.11#darwin-rebuild -- switch --flake ~/eric-nixos#macbook` (`nh` is not on PATH yet).
3. If activation refuses because `/etc/bashrc`, `/etc/zshrc`... exist, rename each file it names (`sudo mv /etc/bashrc /etc/bashrc.before-nix-darwin`) and rerun.
4. home-manager moves managed dotfiles to `*.hm-backup`; remove the stale `~/.tmux.conf` and `"$HOME/Library/Application Support/com.mitchellh.ghostty/config"`.
5. `chsh -s /run/current-system/sw/bin/bash`, then open a new Ghostty window.
6. Create `~/.config/git/identity`: `git config --file ~/.config/git/identity user.name "Your Name"`; repeat with `user.email you@example.com`.
7. OpenCode: before step 2, quit OpenCode clients and run `opencode service stop` (the old `~/.opencode` copy), so the new LaunchAgent `org.nix-community.home.opencode` can take over. It runs the Nix CLI's `opencode serve --service` at login, restarts it if it exits, and is reloaded on the new version after each switch. `~/.config/opencode/service.json` (port, password, remote) is kept; the LaunchAgent sets `OPENCODE_CLAUDE_PATH` to the Nix claude-code, so after the switch drop the old override with `opencode service unset env OPENCODE_CLAUDE_PATH` (it points at `~/.local/bin/claude` and would win), then `opencode service restart`. Check it with `launchctl print gui/$(id -u)/org.nix-community.home.opencode`, `opencode service status`, `~/Library/Logs/opencode.log`.
8. Optional: remove Homebrew/installer copies that shadow Nix (tmux, ty, gh, btop, just, jq, ghostty cask, bob-managed nvim, `~/.opencode`, `~/.atuin`, `~/.local/bin/claude`).

`-H macbook` selects the config, not the hostname: the machine keeps its name and the account is `meta.darwinUsername`; Homebrew is last on PATH.

## First login (NixOS)
- Wi-Fi: waybar network module (`nmtui`); `gh auth login` (gh is git's credential helper).
- Identity (never `--global`): `git config --file ~/.config/git/identity user.name "Your Name"` and the same with `user.email you@example.com`.
- Commit generated files (Nix sees only tracked files): `cd ~/eric-nixos && git add -A && git commit -m "amd: hardware + disko" && git push`.
- Neovim: home-manager clones `meta.nvimRepo` to `~/.config/nvim` once (offline: clone it yourself).
- OpenCode server: a systemd user unit runs the CLI's background service (`opencode serve --service`), lingering so it starts at boot; every `opencode` client connects to it and each switch restarts it on the CLI's version. The running server registers itself in `~/.local/state/opencode/service.json` (url, pid) and that is the file a client reads; its port and generated password live in `~/.config/opencode/service.json` (`opencode service set port 4096` for a fixed tunnel port); `systemctl --user status opencode`, `opencode service status`.
- Briefs: the `brief` and `weekly-review` agents and the `/brief` and `/weekly-review` commands come from `opencode/`; they read mail, calendar and notes through the crypt, whatsup and dulynoted MCP servers and write only date-named files in `~/briefs`. The two schedules are OpenCode automations, which live in its database and not in this repo; `opencode/automations.json` records them. To recreate them: `mkdir ~/briefs && cd ~/briefs`, then `opencode run --agent brief --title "Daily brief" "Write the daily brief."` and the same with `weekly-review` and "Weekly review", then ask a session there to create the automations in that file.
- Verify: `hyprctl configerrors`, `systemctl --failed`, `systemctl --user --failed` and `coredumpctl list` empty; `wpctl status` has devices; `nvidia-smi` on nvidia; `snapper -c home list` after an hour.

## Day to day
```sh
rebuild                          # NixOS: nh os switch
update                           # nh os switch --update
sudo nixos-agent-test            # passwordless nixos-rebuild test (for agents)
nh darwin switch -H macbook      # Mac (alias rebuild); add --update for update
nix flake update                 # all inputs
nix flake lock                   # OpenCode: after changing its tag in flake.nix, then rebuild
nix fmt; nix flake check; nix develop
```

Everything follows `nixos-26.11` except OpenCode and Neovim. OpenCode (CLI, server, Desktop and
opencode-native) is built from its own flake at a release tag, the `opencode` input; to upgrade,
change the tag in `flake.nix` and run `nix flake lock` (see `modules/opencode.nix`). Neovim comes
from `nixpkgs-master`.

### Updating flake.lock
Nothing bumps `flake.lock` automatically; update it by hand and commit the result:

```sh
cd ~/eric-nixos
nix flake update                  # every input (OpenCode stays on its tag in flake.nix)
nh os switch                      # build + activate; roll back if anything breaks
git add flake.lock && git commit -m "flake.lock: update" && git push
```

`update` (`nh os switch --update`) does the first two steps in one go; still commit `flake.lock` afterwards. On the Mac use `nh darwin switch -H macbook --update`.

## CI and local checks
`ci.yml` (ubuntu-latest): `nix flake check --all-systems --no-build --option allow-import-from-derivation false` and `nix build -L .#checks.x86_64-linux.treefmt`; the `darwin-macbook` check evaluates the Mac config on Linux.

The VM test and ISO are local only: `nix build .#checks.x86_64-linux.vm-desktop` (KVM; screenshot `result/desktop.png`) and `nix build .#amd-installer-iso -o iso`. The VM test boots Hyprland, asserts no `hyprctl configerrors`, a monitor, waybar/hypridle/polkit running, no failed units or coredumps.

## Rollback and troubleshooting
systemd-boot keeps generations (5 s menu, hold **Space**); boot counting (3 tries) falls back automatically. `sudo nixos-rebuild switch --rollback` reverts, or `sudo /nix/var/nix/profiles/system-<N>-link/bin/switch-to-configuration boot` picks one.

No desktop: **Ctrl+Alt+F2**, log in, check `journalctl -b -p err`, `journalctl --user -b`, `cat $XDG_RUNTIME_DIR/hypr/*/hyprland.log`, `systemctl --user status hyprland-session.target waybar wpaperd`; nvidia black screen: previous generation, then `journalctl -b -k | grep -i nvidia`.

"The 'fileSystems' option does not specify your root file system" means the generated host files are untracked: `git add modules/hosts/<host>`, then rebuild.

## Hyprland keys (SUPER = mod)
| Keys | Action |
|---|---|
| mod+Return / B / Space / E | Ghostty / Firefox / fuzzel / Nautilus |
| mod+W / F / Shift+F / P / T | close / fullscreen / float / pin / toggle split |
| mod+HJKL or arrows (+Shift) | focus (+move window) |
| mod+Ctrl+HJKL | resize |
| mod+1..9 (+Shift) | workspace (+send window) |
| mod+S / Shift+S | scratchpad / send window there |
| mod+Tab / mod+/ / mod+Ctrl+R | workspace overview / keybind cheatsheet / reload config |
| mod+Shift+V / mod+C / mod+V | clipboard history / copy / paste (any app) |
| mod+N / Shift+N | notification panel / do-not-disturb |
| mod+Shift+R / Shift+Alt+R / Shift+C / . | record screen / record region / color picker / emoji picker |
| mod+Esc / Shift+E / Shift+Ctrl+E | lock / power menu / exit Hyprland immediately |
| Print / Shift+Print / mod+Print | region→satty / region→clipboard / monitor→~/Pictures/Screenshots |
| Alt+Tab / Alt+Shift+Tab / Alt+` | cycle windows / last focused window |
| mod+scroll, mod+LMB / RMB | next/prev workspace, drag / resize window |

## Notes
- Hyprland 0.57 reads `modules/hyprland.lua`; hyprlang `bind = $mod, ...` does not work, use `hl.bind(...)`.
- Neovim is its own repo, cloned once by home-manager; not a flake input (the store is read-only and `vim.pack` writes a lockfile). This flake supplies its tools and LSPs.
- Snapshots (disko installs): hourly `/home` snapshots in `/home/.snapshots` (24h/7d/4w/6m) and a monthly btrfs scrub; `snapper -c home list`, `snapper -c home undochange <a>..<b> <file>`. Only when `/home` is btrfs; the scrub needs `/` on btrfs.
- SSH is key-only (`meta.sshKeys`): `ssh eric@amd.local`. Theming is `modules/stylix.nix` (base16 Kanagawa + fonts, shared with the Mac); waybar/hyprlock read its palette.
- Mac: `system.stateVersion = 7` is nix-darwin's integer (do not bump); the account is not in `users.knownUsers`. nvidia: HDR auto-switch off, driver in initrd. Safety: boot counting, boot editor off, sudo-rs, AppArmor, /tmp wiped, journal 500M, zram up to RAM. `, <cmd>` runs uninstalled programs; `docker` is podman.
