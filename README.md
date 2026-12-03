# eric-nixos

One flake: two AMD desktops and a Mac. NixOS **26.11** + home-manager **26.11** + Hyprland **0.57**
(Lua config), and nix-darwin **26.11** (aarch64-darwin) with the same home-manager CLI bundle.

| Host | Platform | Kernel | Setup path |
|---|---|---|---|
| `amd` | AMD iGPU | `linuxPackages_latest` | install.sh *or* migrate.sh |
| `nvidia` | Nvidia dGPU (open modules) | default (6.18 LTS) | install.sh *or* migrate.sh |
| `macbook` | Apple Silicon, aarch64-darwin | macOS kernel | first activation with nix-darwin (INSTALL.md) |

## Layout

This is a dendritic flake: `flake.nix` is just `flake-parts` + `import-tree ./modules`, so **every
file under `modules/` is a flake-parts module and is imported automatically** — there are no import
lists to maintain. A feature file defines `flake.modules.nixos.<x>` (system side),
`flake.modules.darwin.<x>` (Mac system side) and/or `flake.modules.homeManager.<x>` (home side,
both platforms). Hosts are plain aspect lists composed by `configurations.nixos.<host>.module` or
`configurations.darwin.<host>.module`. Files whose name starts with `_` are generated plain NixOS
modules (hardware, disko, carried-over settings); `modules/flake/configurations.nix` imports those
that exist, so there is nothing to wire up by hand. Personal values (user name, macOS user name,
time zone, nvim repo, repo directory) live in `modules/flake/meta.nix`. Git's commit identity is not in this repo (see [INSTALL.md](INSTALL.md)).

```
flake.nix                 mkFlake + import-tree ./modules
modules/flake/            systems, meta (personal values), configurations, formatter, devshell
modules/checks/           vm-desktop: NixOS VM test that boots the desktop (x86_64-linux, run locally);
                          darwin-eval: forces the Mac config to evaluate (aarch64-darwin, CI)
modules/installer/        amd-installer: bootstrap ISO that runs install.sh from a baked-in snapshot
modules/system/           base (boot, networking, firmware/swap, disko module, home-manager),
                          nix, snapshots, hardening
modules/darwin/           base (Determinate Nix, bash, home-manager, CLI tools),
                          user (the existing Mac account + Homebrew-last PATH)
modules/users/user.nix    the eric user; imports the shared cli bundle
modules/profiles/         workstation: the full desktop aspect list;
                          cli: the home-manager aspects both platforms import
modules/hosts/<host>/     default.nix + generated _hardware-configuration.nix,
                          _disko.nix (install.sh), _carried-over.nix (migrate.sh)
modules/hosts/macbook/    default.nix only: darwin aspects base, user, stylix
modules/desktop/          hyprland (+ hyprland.lua), greetd, waybar, launcher, notifications,
                          lock, wallpaper, stylix (palette/fonts/cursor/icons), plymouth,
                          session-utils (night light, OSD, recording/picker tools)
modules/services/         audio, bluetooth, printing, keyring, ssh, fonts
modules/hardware/         graphics, gpu-amd, gpu-nvidia
modules/apps/             firefox, files, media, 1password
modules/programs/         shell, git, terminal, neovim, ai (home-manager aspects); dev-tools
                          (comma + nix-index-database, podman with docker compat)
templates/disko-btrfs.nix GPT + 1G ESP + btrfs @root/@home/@nix (+ @home/.snapshots)
scripts/                  install.sh (fresh machine), migrate.sh (existing NixOS)
```

## Installing

See [INSTALL.md](INSTALL.md): a turnkey fresh install (erases the chosen disk) via
`scripts/install.sh`, or an in-place migration of an existing minimal NixOS via
`scripts/migrate.sh` that keeps partitions and `/home`. Prefer one command? Boot the `amd`
bootstrap ISO and run `install-amd` (INSTALL.md, Setup 1b). For the Mac, Setup 3 walks through the
first nix-darwin activation.

## Before first use

1. Personal values (user name, macOS user name, time zone, nvim repo, repo directory) are in
   `modules/flake/meta.nix`; edit them there.
2. Push the repo to GitHub (both scripts clone it).

## Adding a feature

Create `modules/<area>/<x>.nix` exporting `flake.modules.nixos.<x>` for NixOS and/or
`flake.modules.darwin.<x>` for the Mac (share system settings with a small helper module imported by
both, like the stylix `theme`). If it has a home-manager half, also export
`flake.modules.homeManager.<x>`. On NixOS pull it in with
`home-manager.sharedModules = [ hm.<x> ];`; on the Mac add it to `homeManager.cli` in
`modules/profiles/cli.nix`, which both the NixOS user and the Mac user import, so the two stay in
sync. Then add `<x>` to the `imports` list of `nixos.workstation` in
`modules/profiles/workstation.nix` (desktop features) or of the host's `default.nix` (system
aspects). import-tree picks the new file up automatically; `flake.nix` never needs editing.

## Day to day

```sh
nh os switch                    # NixOS rebuild (alias: rebuild)
nh os switch --update           # update flake.lock + rebuild (alias: update)
nh darwin switch -H macbook     # Mac rebuild (alias: rebuild)
nh darwin switch -H macbook --update
nix flake update                # just bump inputs
nix fmt                         # format (nixfmt via the flake formatter)
nix flake check                 # evaluate every host and check
nix develop                     # dev shell with the tooling
```

`-H macbook` selects the Mac config; the machine keeps its existing hostname. Only NixOS hosts
auto-set `networking.hostName`.

Everything except OpenCode follows the `nixos-26.11` branch. OpenCode comes from a separate
`nixpkgs-unstable` input (which tracks nixpkgs `master` to get OpenCode bumps early), so `nix flake update nixpkgs-unstable` followed by a rebuild refreshes
just it, without moving the rest off 26.11.

CI lives in `.github/workflows/`: `ci.yml` runs
`nix flake check --all-systems --no-build`, so evaluation of every host and check fails fast
without building anything, plus the treefmt check (fails on unformatted files). The `darwin-macbook`
check (aarch64-darwin) forces the Mac config's full evaluation there, so a broken Mac host fails CI
on the Linux runners too; nothing darwin is built. The `vm-desktop` NixOS VM test is not run in CI;
run it locally with `nix build .#checks.x86_64-linux.vm-desktop` (defined only for `x86_64-linux`,
needs KVM). It boots the workstation profile, autologins into Hyprland, asserts
`hyprctl configerrors` is empty, a monitor exists, and waybar, hyprpaper, hypridle and the polkit
agent are running; the desktop screenshot lands at `result/desktop.png`. `update-flake-lock.yml`
bumps `flake.lock` daily and opens a PR.

## Neovim

The config lives in its own repo (github:EBridgeford/nvim). It is **not** a submodule or flake input.
home-manager clones it to `~/.config/nvim` once, if that directory is missing; after that
it is a normal git checkout you pull and push, just like on macOS. This flake only supplies what the
config needs on PATH: neovim 0.12, tree-sitter CLI, make/curl/tar and a C compiler (GNU gcc on
Linux, Xcode CLT `cc` on the Mac: parser builds), ripgrep/fd (fzf-lua), and the LSPs it enables
(ty, ruff, rust-analyzer, lua-language-server).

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
| mod+W | close |
| mod+F | fullscreen |
| mod+Shift+F | float |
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
| mod+C | copy (any app) |
| mod+V | paste (any app) |
| Alt+Tab / Alt+Shift+Tab | cycle windows forward/backward |
| Alt+` | last focused window |
| Print | region screenshot → annotate in satty (Enter copies) |
| Shift+Print | region screenshot straight to clipboard |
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
- SSH: key-only (keys in `modules/flake/meta.nix`), `ssh eric@amd.local` from the LAN.
- Desktop extras: default apps (Firefox, Nautilus, imv, mpv, Papers for PDF, 1Password), CUPS printing +
  Avahi, Seahorse for the keyring, udiskie automount.
- Theming: [stylix](https://github.com/nix-community/stylix) owns the palette (base16 Kanagawa)
  and fonts in `modules/desktop/stylix.nix`, shared by the NixOS desktops and the Mac; cursor,
  icons and the dconf block are NixOS-only. Change the scheme there and GTK, Qt, ghostty, fuzzel,
  swaync, tmux, bat, btop, Plymouth and Hyprland's borders follow. waybar and hyprlock keep
  their own layout but read the palette (`@base0X` / `config.lib.stylix.colors`). stylix has no
  26.11 branch; its `master` targets 26.11.
- The Mac is host `macbook` (aarch64-darwin). Determinate Nix keeps managing Nix, so
  `nix.enable = false`: nix-darwin never writes `nix.conf`. The login account is
  `meta.darwinUsername`, not `meta.username`, and is not in `users.knownUsers` (nix-darwin
  never creates, renames or deletes it). Run `chsh -s /run/current-system/sw/bin/bash` once;
  nix-darwin only registers bash in `/etc/shells`. `system.stateVersion = 7` is nix-darwin's
  integer version, not a release string — do not bump it to "upgrade".
- Both machines run the same `homeManager.cli` bundle (shell, git, terminal, tmux, neovim, ai).
  bash replaces zsh on both, atuin owns Ctrl-R, `y` opens yazi, tmux uses prefix `C-a` with the
  status bar on top (prefix `o`: sessionx; resurrect + continuum restore sessions), and
  Ghostty comes from nixpkgs (`ghostty-bin` on the Mac, copied to
  `~/Applications/Home Manager Apps`). `ty` is per-system; `gcc` is Linux-only (the Mac uses
  Xcode CLT `cc`).
- Homebrew is not managed by nix and is appended **last** on the Mac's `PATH`, after Nix and
  `~/.local/bin`/`~/.cargo`/Coursier, so Nix's tmux, ty, gh, btop, just and jq win. Minimise it.
- Snapshots: on hosts installed with the disko template, snapper takes hourly snapshots of
  `/home` (keeps 24 hourly, 7 daily, 4 weekly, 6 monthly) into `/home/.snapshots`, and btrfs is
  scrubbed monthly. snapper is enabled only when `/home` is a btrfs mount; the monthly scrub is
  gated separately on `/` being btrfs. A migrated install whose `/home` is not btrfs gets no
  snapshots, but still gets the scrub if `/` is btrfs. Browse/restore:
  `snapper -c home list`, `snapper -c home undochange <a>..<b> <file>`.
- Safety: systemd-boot boot counting (a generation that never reaches boot-complete is skipped
  in favour of the previous one), boot-menu editor disabled, sudo-rs instead of sudo, AppArmor
  framework (no profiles enforced), /tmp wiped at boot, journal capped at 500M, nix daemon limited
  to wheel, zram may use up to 100% of RAM.
- Window rules float pavucontrol/blueman/seahorse and file dialogs, inhibit idle while a window is
  fullscreen, and ignore maximize requests. Night light (hyprsunset) runs 21:00-07:00 at 4500K.
- nvidia host: Hyprland's automatic HDR switching is off (`render.cm_auto_hdr = 0`, black-screen
  reports with driver 620), and the driver loads in the initrd so Plymouth gets native resolution.
- `, <cmd>` (comma) runs any nixpkgs program without installing it; `docker` is podman.
- Gaming later: uncomment `programs.steam`/`gamemode` in `modules/hardware/gpu-nvidia.nix`.
