# eric-nixos

One flake, two AMD desktops, NixOS **26.11** + home-manager **26.11**, Hyprland **0.57** (Lua config).

| Host | GPU | Kernel | Setup path |
|---|---|---|---|
| `amd` | AMD iGPU | `linuxPackages_latest` | install.sh *or* migrate.sh |
| `nvidia` | Nvidia dGPU (open modules) | default (6.18 LTS) | install.sh *or* migrate.sh |

## Layout

This is a dendritic flake: `flake.nix` is just `flake-parts` + `import-tree ./modules`, so **every
file under `modules/` is a flake-parts module and is imported automatically** — there are no import
lists to maintain. A feature file defines `flake.modules.nixos.<x>` (system side) and/or
`flake.modules.homeManager.<x>` (home side). Hosts are plain aspect lists composed by
`configurations.nixos.<host>.module`. Files whose name starts with `_` are generated plain NixOS
modules (hardware, disko, carried-over settings), imported explicitly by their host. Personal values
(name, email, time zone) live in `modules/flake/meta.nix`.

```
flake.nix                 mkFlake + import-tree ./modules
modules/flake/            systems, meta (personal values), configurations, formatter, devshell
modules/checks/           vm-desktop: NixOS VM test that boots the desktop (x86_64-linux, CI)
modules/system/           nix, boot, networking, hardware, disko, snapshots, hardening, home-manager
modules/users/user.nix    the eric user; pulls in the CLI aspects
modules/profiles/         workstation: the full desktop aspect list
modules/hosts/<host>/     default.nix + _hardware-configuration.nix (generated),
                          _disko.nix (install.sh), _carried-over.nix (migrate.sh)
modules/desktop/          hyprland (+ hyprland.lua), greetd, waybar, launcher, notifications,
                          lock, wallpaper, theme, stylix (palette/fonts/cursor/icons), plymouth,
                          session-utils (night light, OSD, recording/picker tools)
modules/services/         audio, bluetooth, printing, keyring, fonts
modules/hardware/         graphics, gpu-amd, gpu-nvidia
modules/apps/             firefox, files, media
modules/programs/         shell, git, terminal, neovim, ai (home-manager aspects); dev-tools
                          (comma + nix-index-database, podman with docker compat)
templates/disko-btrfs.nix GPT + 1G ESP + btrfs @root/@home/@nix (+ @home/.snapshots)
scripts/                  install.sh (fresh machine), migrate.sh (existing NixOS)
```

## Before first use

1. Personal values (name, email, time zone, nvim repo, repo directory) are in
   `modules/flake/meta.nix`; edit them there.
2. ~~Nvidia host: pick open vs proprietary modules~~ (done: Turing+, `open = true`).
3. Push the repo to GitHub (both scripts clone it).

## Adding a feature

Create `modules/<area>/<x>.nix` exporting `flake.modules.nixos.<x>`. If it has a home-manager half,
also export `flake.modules.homeManager.<x>` and pull it in with
`home-manager.sharedModules = [ hm.<x> ];`. Then add `<x>` to the `imports` list of
`nixos.workstation` in `modules/profiles/workstation.nix`. import-tree picks the new file up
automatically; `flake.nix` never needs editing.

## Fresh machine (no NixOS): turnkey install

Boot the NixOS 26.11 **minimal ISO** in UEFI mode, with wired network (or `nmtui`), then:

```sh
sudo -i
nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos /root/eric-nixos'
/root/eric-nixos/scripts/install.sh amd          # or: nvidia
```

The script asks which disk to erase and confirms by host name. It then renders
`modules/hosts/<host>/_disko.nix`, runs disko, generates `_hardware-configuration.nix`, runs
`nixos-install --flake`, prompts for your password and copies the repo to `~/eric-nixos`. After
rebooting, commit and push the new `modules/hosts/<host>/_{disko,hardware-configuration}.nix`.

## Existing minimal NixOS: migrate

```sh
nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos ~/eric-nixos'
~/eric-nixos/scripts/migrate.sh nvidia           # or: amd
sudo reboot
```

The script:

- copies `/etc/nixos/hardware-configuration.nix` to `modules/hosts/<host>/_hardware-configuration.nix`
- keeps the machine's **original `system.stateVersion`** (never bump this) by rewriting
  `modules/hosts/<host>/default.nix`
- carries over any LUKS lines to `modules/hosts/<host>/_carried-over.nix`
- checks UEFI and systemd-boot (GRUB/BIOS needs manual edits to the host instead)
- runs `nixos-rebuild boot`, so the old generation stays in the boot menu as a fallback

Then run `sudo nix-channel --remove nixos`.

## Day to day

```sh
nh os switch            # rebuild (alias: rebuild)
nh os switch --update   # update flake.lock + rebuild (alias: update)
nix flake update        # just bump inputs
nix fmt                 # format (nixfmt via the flake formatter)
nix flake check         # evaluate every host (on Linux also builds the VM test)
nix develop             # dev shell with the tooling
```

CI lives in `.github/workflows/`: `ci.yml` runs `nix flake check` on pushes and pull requests,
which includes the `vm-desktop` NixOS VM test (boots the workstation profile, autologins into
Hyprland, asserts `hyprctl configerrors` is empty, a monitor exists, and waybar, hyprpaper,
hypridle and the polkit agent are running). The desktop screenshot is uploaded as an artifact.
The test needs KVM, so it only runs on Linux (`nix build .#checks.x86_64-linux.vm-desktop`).
`update-flake-lock.yml` bumps `flake.lock` weekly and opens a PR.

## Neovim

The config lives in its own repo (github:EBridgeford/nvim). It is **not** a submodule or flake input.
home-manager clones it to `~/.config/nvim` once, if that directory is missing; after that
it is a normal git checkout you pull and push, just like on macOS. This flake only supplies what the
config needs on PATH: neovim 0.12, tree-sitter CLI, gcc/make/curl/tar (parser builds),
ripgrep/fd (fzf-lua), and the LSPs it enables (ty, ruff, rust-analyzer, lua-language-server).

Why not a submodule or flake input? Both end up as a **read-only** copy in `/nix/store`.
`vim.pack` writes `nvim-pack-lock.json` next to `init.lua`, so plugin updates would fail.
`programs.neovim` is also not enabled, because since HM 26.05 it writes its own `init.lua`.

## Hyprland keys (SUPER = mod)

| Keys | Action |
|---|---|
| mod+Return | Ghostty |
| mod+B | Firefox |
| mod+Space | fuzzel |
| mod+E | Files |
| mod+Q | close |
| mod+F | fullscreen |
| mod+V | float |
| mod+P | pin |
| mod+H/J/K/L or arrows | focus (+Shift: move) |
| mod+1..9 | workspace (+Shift: send window) |
| mod+T | toggle split direction |
| mod+S | scratchpad (+Shift: send window there) |
| mod+Ctrl+H/J/K/L | resize |
| mod+scroll | next/previous workspace |
| mod+N | notification panel (+Shift: do-not-disturb) |
| mod+Shift+R | start/stop screen recording (~/Videos/Recordings) |
| mod+Shift+C | color picker (hex to clipboard) |
| mod+. | emoji picker |
| mod+Esc | lock |
| mod+Shift+E | power menu (lock/logout/suspend/reboot/shutdown); also the ⏻ in waybar |
| mod+Shift+Ctrl+E | exit Hyprland immediately |
| mod+Shift+V | clipboard history |
| Print | region screenshot to clipboard |
| mod+Print | monitor screenshot to ~/Pictures/Screenshots |

## Notes

- Hyprland 0.57 uses `hyprland.lua` (`modules/desktop/hyprland.lua`), not `hyprland.conf`. Hyprland
  snippets on the internet written in hyprlang syntax (`bind = $mod, ...`) won't work; use
  `hl.bind(...)`.
- UWSM is not used. Hyprland runs `systemctl --user start hyprland-session.target` itself,
  but nixpkgs doesn't put that unit on the user unit path, so home-manager's
  `wayland.windowManager.hyprland.systemd.enable` stays on: it writes the unit (bound to
  `graphical-session.target`) and imports the session env. Every helper (waybar, hypridle,
  hyprpaper, polkit, cliphist, udiskie, swaync, swayosd, hyprsunset) runs as a systemd user service.
- If the bar or wallpaper is missing after login: `systemctl --user status hyprland-session.target
  waybar hyprpaper`, and `hyprctl configerrors` for Lua config errors.
- Desktop extras: default apps (Firefox, Nautilus, imv, mpv, Papers for PDF), CUPS printing +
  Avahi, Seahorse for the keyring, udiskie automount.
- Theming: [stylix](https://github.com/nix-community/stylix) owns the palette (base16 Kanagawa),
  fonts, cursor and icons in `modules/desktop/stylix.nix`; change the scheme there and GTK, Qt,
  ghostty, fuzzel, swaync, tmux, bat, btop, Plymouth and Hyprland's borders follow. waybar and hyprlock keep
  their own layout but read the palette (`@base0X` / `config.lib.stylix.colors`). stylix has no
  26.11 branch; its `master` targets 26.11.
- Snapshots: on hosts installed with the disko template, snapper takes hourly snapshots of
  `/home` (keeps 24 hourly, 7 daily, 4 weekly, 6 monthly) into `/home/.snapshots`, and btrfs is
  scrubbed monthly. Hosts whose `/home` isn't a btrfs mount (e.g. migrated ext4 installs) get
  neither. Browse/restore: `snapper -c home list`, `snapper -c home undochange <a>..<b> <file>`.
- Safety: systemd-boot boot counting (a generation that never reaches boot-complete is skipped
  in favour of the previous one), boot-menu editor disabled, sudo-rs instead of sudo, AppArmor
  framework (no profiles enforced), /tmp wiped at boot, journal capped at 500M, nix daemon limited
  to wheel, zram may use up to 100% of RAM.
- Window rules float pavucontrol/blueman/seahorse and file dialogs, inhibit idle while a window is
  fullscreen, and ignore maximize requests. Night light (hyprsunset) runs 21:00-07:00 at 4500K.
- nvidia host: Hyprland's automatic HDR switching is off (`render.cm_auto_hdr = 0`, black-screen
  reports with driver 620), and the driver loads in the initrd so Plymouth gets native resolution.
- `, <cmd>` (comma) runs any nixpkgs program without installing it; `docker` is podman.
- [tack](https://github.com/manic-systems/tack) (input pinning) was evaluated. Not adopted yet:
  it only replaces `flake.lock`/inputs, it is six months old, and v2.0.0 (with breaking
  changes) is a week old. Worth revisiting if the flake grows many inputs or patches.
- Gaming later: uncomment `programs.steam`/`gamemode` in `modules/hardware/gpu-nvidia.nix`.
