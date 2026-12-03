# Installing eric-nixos

Two ways to get this flake onto a NixOS machine, plus a first-run path for the Mac. The NixOS
setups end with the repo at `/home/eric/eric-nixos` and Hyprland starting from greetd on tty1; the
Mac ends with the repo at `~/eric-nixos` and a bash login shell.

| Host | Hardware | Kernel |
|---|---|---|
| `amd` | AMD CPU + AMD iGPU | `linuxPackages_latest` |
| `nvidia` | AMD CPU + Nvidia Turing-or-newer dGPU | default (6.18 LTS), open kernel modules |
| `macbook` | Apple Silicon Mac (aarch64-darwin) | macOS kernel |

The NixOS login user is `eric` (from `modules/flake/meta.nix`); the Mac keeps its existing
account and uses `meta.darwinUsername`. Root has no password on the installed NixOS system; use
`sudo` as `eric`.

## Before you start (NixOS setups)

1. **Push this repo to GitHub.** Local commits may exist that a clone would not see. Ideally wait
   for CI to be green (flake evaluation plus formatting), and optionally run the VM boot test
   locally first (`nix build .#checks.x86_64-linux.vm-desktop`).
2. **Have GitHub access on the target if the repo is private:**
   ```sh
   nix-shell -p gh --run 'gh auth login'
   nix-shell -p gh --run 'gh repo clone <you>/eric-nixos <dest>'
   ```
   Or carry a copy of the repo on a USB stick.
3. **Firmware:** boot in UEFI mode and turn **Secure Boot OFF**. systemd-boot and the Nvidia kernel
   modules are unsigned, so Secure Boot will refuse to boot the result.
4. **Back up anything you care about.** Setup 1 erases the whole chosen disk.
5. **Network:** Ethernet is easiest. On the minimal ISO, Wi-Fi is `sudo nmtui` (NetworkManager is
   included). Wi-Fi credentials entered on the ISO are **not** carried to the installed system.

## Setup 1 — fresh install (ERASES the chosen disk)

> **WARNING — DESTRUCTIVE:** every partition, every previous OS and all data on the disk you pick
> are destroyed. Double-check the disk name before typing the host name to confirm.

1. Download the **NixOS 26.11 minimal ISO (x86_64)** from <https://nixos.org/download>.

2. Write it to a USB stick. On macOS:
   ```sh
   diskutil list                        # find the USB stick, e.g. /dev/disk4
   diskutil unmountDisk /dev/disk4
   sudo dd if=nixos-minimal-26.11-x86_64-linux.iso of=/dev/rdisk4 bs=4m status=progress
   ```
   Any other USB writer (e.g. balenaEtcher) works too.

3. Boot the stick from the firmware boot menu, choosing the **"UEFI: ..."** entry for the stick
   (not the legacy/BIOS entry).

4. Get on the network, then become root:
   ```sh
   sudo nmtui        # only if you need Wi-Fi
   sudo -i
   ```

5. Clone the repo:
   ```sh
   nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos /root/eric-nixos'
   ```

6. Find the target disk:
   ```sh
   lsblk -o NAME,SIZE,MODEL,TRAN
   ls -l /dev/disk/by-id/ | grep -v -- -part
   ```

7. Run the installer. The optional second argument is a `/dev/disk/by-id/...` path:
   ```sh
   /root/eric-nixos/scripts/install.sh amd      # or: nvidia
   # /root/eric-nixos/scripts/install.sh nvidia /dev/disk/by-id/nvme-...
   ```

### What the script does, in order

1. If you did not pass a disk, lists the disks and asks for a full `/dev/disk/by-id/...` path.
   It then makes you **type the host name** to confirm the erase.
2. Renders `modules/hosts/<host>/_disko.nix` from `templates/disko-btrfs.nix`: GPT, a 1 GiB ESP at
   `/boot`, and btrfs with `@root`, `@home`, `@home/.snapshots` and `@nix`, zstd compression.
   Swap is zram. It evaluates the rendered file and refuses to continue unless it targets the disk
   you named.
3. Wipes, partitions and mounts the disk with disko.
4. Generates `_hardware-configuration.nix`.
5. Runs `nixos-install`. This downloads several GB; expect 15–45 minutes.
6. Asks for `eric`'s login password.
7. Copies the repo to `/home/eric/eric-nixos`.

8. `reboot` and remove the USB stick.

### First boot

systemd-boot menu (5 s) → Plymouth splash → tuigreet login (`eric`) → Hyprland.

### First-login checklist

1. Connect Wi-Fi if needed: click the network module in waybar, which opens `nmtui`.
2. Authenticate `gh` (`gh` is configured as git's credential helper):
   ```sh
   gh auth login
   ```
3. Set your git identity. It is deliberately kept out of this repo, so create the untracked file
   home-manager includes:
   ```sh
   git config --file ~/.config/git/identity user.name  "Your Name"
   git config --file ~/.config/git/identity user.email "you@example.com"
   ```
4. Commit and push the generated `_disko.nix` and `_hardware-configuration.nix`. The installer
   already `git add`ed them (the flake is `git+file`, so Nix only sees tracked files); committing
   saves them in GitHub so the next clone of this host still evaluates:
   ```sh
   cd ~/eric-nixos
   git add -A && git commit -m "amd: hardware + disko" && git push
   ```
5. If `~/.config/nvim` is missing (no network during the first activation), clone it:
   ```sh
   git clone https://github.com/EBridgeford/nvim ~/.config/nvim
   ```

## Setup 1b — bootstrap ISO for `amd`

Instead of the stock minimal ISO + clone, you can boot a purpose-built ISO that already contains a
snapshot of this repo and an `install-amd` command. It performs the same steps as Setup 1, online:
the ISO does **not** carry the desktop closure.

1. Build the ISO on any x86_64-linux machine:
   ```sh
   nix build .#amd-installer-iso -o iso
   ```
   giving `iso/iso/eric-nixos-amd-installer.iso`.

2. Write it to a USB stick exactly as in Setup 1 (step 2).

3. Boot the stick: choose the **"UEFI: ..."** entry, with **Secure Boot OFF**.

4. Get on the network (Ethernet, or `sudo nmtui` for Wi-Fi), then run one command:
   ```sh
   install-amd
   # or, to skip the interactive disk picker:
   # install-amd /dev/disk/by-id/nvme-...
   ```
   It copies the repo snapshot baked into the ISO to `/root/eric-nixos` and runs
   `scripts/install.sh amd`. No clone and no GitHub authentication are needed.

5. After the first boot, complete the [first-login checklist](#first-login-checklist) (notably
   `gh auth login` and the git identity file). The snapshot has no git history, so connect the
   installed checkout to GitHub **before** committing the generated files:
   ```sh
   cd ~/eric-nixos
   git remote add origin https://github.com/EBridgeford/eric-nixos.git   # your repo URL
   git fetch origin
   git reset origin/main          # adopt the real history; keeps your working files
   git add modules/hosts/amd      # reset unstaged the generated files; Nix only sees tracked files
   git commit -m "amd: hardware + disko" && git push
   ```
   Use the same `git config --file ~/.config/git/identity ...` identity step from the checklist.

The ISO is a snapshot of the commit it was built from. Rebuild it after config changes you want
applied at install time; anything else is picked up later by `nh os switch`.

## Setup 2 — existing NixOS install (keeps partitions, data and /home)

Requirements:

- It is NixOS with the stock `/etc/nixos` (`configuration.nix` + `hardware-configuration.nix`).
- It boots via UEFI and `findmnt /boot` shows a **vfat ESP mounted at `/boot`**. If not, the script
  stops; adapt `modules/system/base.nix` for that machine first.
- Ideally the existing login is `eric`. Otherwise a new `eric` account is created; set its password
  with `sudo passwd eric` before rebooting.
- LUKS lines are carried over only if each is a single line.

Run this as your **normal user**, not root:

1. Clone the repo:
   ```sh
   nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos ~/eric-nixos'
   ```

2. Migrate:
   ```sh
   ~/eric-nixos/scripts/migrate.sh amd      # or: nvidia
   ```

What it does:

- Checks UEFI and the `/boot` ESP. If systemd-boot is not installed (i.e. GRUB is), it warns and
  asks before replacing GRUB with systemd-boot.
- Copies `/etc/nixos/hardware-configuration.nix` to
  `modules/hosts/<host>/_hardware-configuration.nix`.
- Keeps the machine's **original `system.stateVersion`** in the host's `default.nix`. Never bump it.
- Copies single-line LUKS settings to `modules/hosts/<host>/_carried-over.nix`.
- Prints the lines from the old `configuration.nix` that are **not** migrated (other filesystems,
  swap, services, users). Review them: add anything you still need to
  `modules/hosts/<host>/_carried-over.nix`, then re-run the script.
- Builds with `nixos-rebuild boot --use-remote-sudo` (asks for your sudo password). The running
  system is untouched; the new generation becomes the boot default.

3. Reboot:
   ```sh
   sudo reboot
   ```

After a good boot, set your git identity first: it lives in `~/.config/git/identity`, outside
this repo (home-manager includes it), so `git config --global` is not used.

```sh
sudo nix-channel --remove nixos        # channels are unused from now on
git config --file ~/.config/git/identity user.name  "Your Name"
git config --file ~/.config/git/identity user.email "you@example.com"
cd ~/eric-nixos
git add modules/hosts/<host> && git commit -m "<host>: migrate" && git push
nh os switch                           # future rebuilds
```

Notes:

- The hostname becomes `amd`/`nvidia`.
- `/etc/nixos` is left in place (unused).
- If GRUB was the boot manager, the firmware may still list it. Choose **"Linux Boot Manager"**
  (systemd-boot) or fix the boot order in the firmware setup.
- Snapper snapshots only activate when `/home` is a btrfs mount; the monthly scrub activates when
  `/` is btrfs.

## Setup 3 — Mac (nix-darwin)

For an existing Apple Silicon macOS install. Nothing is erased: nix-darwin adds its files next to
the system. The config is selected with `-H macbook`; the machine keeps its existing hostname.

1. **Determinate Nix is already installed and keeps managing Nix** (`nix.enable = false`, so
   nix-darwin never rewrites `nix.conf`). Clone the repo to `~/eric-nixos`, the Mac's
   `meta.repoDir`:
   ```sh
   gh repo clone <you>/eric-nixos ~/eric-nixos
   ```

2. **First activation.** `nh` is not on `PATH` yet, so use nix-darwin's own `darwin-rebuild`:
   ```sh
   sudo nix run nix-darwin/nix-darwin-26.11#darwin-rebuild -- switch --flake ~/eric-nixos#macbook
   ```

3. If activation refuses because files such as `/etc/bashrc`, `/etc/zshrc` or `/etc/zshenv`
   already exist, rename each file it names and rerun:
   ```sh
   sudo mv /etc/bashrc /etc/bashrc.before-nix-darwin
   # ...same for every file it lists...
   ```

4. Home-manager moves the dotfiles it manages to `*.hm-backup` (`~/.bashrc`,
   `~/.bash_profile`, `~/.profile`, `~/.config/gh/config.yml`, `~/.config/btop/btop.conf`,
   and so on). `~/.zshrc`, `~/.zshenv`, `~/.zprofile` and `~/.tmux.conf` are no longer used.
   Remove `~/.tmux.conf` (tmux reads it before the XDG config) and the Ghostty Application
   Support config (it overrides the XDG one):
   ```sh
   rm ~/.tmux.conf
   rm "$HOME/Library/Application Support/com.mitchellh.ghostty/config"
   ```

5. Make the nix bash the login shell (nix-darwin only registers it in `/etc/shells`), then open a
   new Ghostty window:
   ```sh
   chsh -s /run/current-system/sw/bin/bash
   ```

6. Create your git identity, which is deliberately kept out of the repo (see the comment in
   `modules/programs/git.nix`):
   ```sh
   git config --file ~/.config/git/identity user.name  "Your Name"
   git config --file ~/.config/git/identity user.email "you@example.com"
   ```

7. Optional: uninstall Homebrew duplicates now provided by Nix (tmux, ty, gh, btop, just, jq, the
   ghostty cask) and installer copies that would shadow or self-update (bob-managed nvim,
   `~/.opencode`, `~/.atuin`, `~/.local/bin/claude`).

Day to day, `rebuild` is `nh darwin switch -H macbook`; `update` adds `--update`. `-H macbook`
selects the config; it is not the hostname.

## After installing (NixOS setups)

- SSH from the Mac: `ssh eric@amd.local` (or the IP from `ip -br addr`) works once the machine is up.
- The bar and the nineish wallpaper are visible. (The VM test cannot render the wallpaper because it
  has no GPU acceleration, so this is the only place it gets checked.)
- Super+Return opens a terminal.
- `hyprctl configerrors` prints nothing.
- `systemctl --user --failed` and `systemctl --failed` list nothing.
- `coredumpctl list` shows nothing.
- Sound works: `wpctl status` shows the devices, and the volume keys show an on-screen display.
- On `nvidia`: `nvidia-smi` reports the GPU.
- On a fresh install: `snapper -c home list` shows timeline snapshots after about an hour.

## Rollback and troubleshooting

Every rebuild adds a boot entry. Pick an older generation directly in the systemd-boot menu (shown
for 5 s; hold **Space** if it is skipped). Boot counting (3 tries) automatically falls back to the
previous generation if a new one never finishes booting.

```sh
# make an older generation the default again
sudo nixos-rebuild switch --rollback
# or point the boot loader at a specific generation
sudo /nix/var/nix/profiles/system-<N>-link/bin/switch-to-configuration boot
```

If the desktop does not come up, switch to a text console with **Ctrl+Alt+F2**, log in, and check:

```sh
journalctl -b -p err
journalctl --user -b
cat $XDG_RUNTIME_DIR/hypr/*/hyprland.log
```

Nvidia black screen: boot the previous generation, then inspect the kernel log:

```sh
journalctl -b -k | grep -i nvidia
```

A rebuild that fails with **"The '`fileSystems`' option does not specify your root file
system"** usually means the generated host files are untracked (Nix only sees tracked files):

```sh
cd ~/eric-nixos
git status                     # "?? modules/hosts/<host>/_disko.nix" means it is untracked
git add modules/hosts/<host>   # stage it, then rebuild
```

## Day to day

```sh
nh os switch            # NixOS rebuild (alias: rebuild)
nh os switch --update   # update flake.lock + rebuild (alias: update)
nh darwin switch -H macbook   # Mac rebuild (alias: rebuild; add --update for the update alias)
nix fmt                 # format the repo
nix flake check         # evaluate every host and check
```
