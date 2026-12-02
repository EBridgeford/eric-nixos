#!/usr/bin/env bash
# Turnkey install of one host from the NixOS minimal ISO (UEFI, wired network).
#
#   sudo -i
#   nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos /root/eric-nixos'
#   /root/eric-nixos/scripts/install.sh <host> [/dev/disk/by-id/<disk>]
#
# Steps: pick + wipe disk (disko: GPT, 1G ESP, btrfs @root/@home/@nix), render
# modules/hosts/<host>/_disko.nix, generate _hardware-configuration.nix,
# nixos-install --flake, set the user's password, copy the repo to its nh flake
# path on the new system.
set -euo pipefail

die() {
	echo "error: $*" >&2
	exit 1
}
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NIX=(nix --extra-experimental-features "nix-command flakes")
HOST="${1:-}"
DISK="${2:-}"

[[ $EUID -eq 0 ]] || die "run as root (sudo -i first)"
[[ -d /sys/firmware/efi ]] || die "not booted in UEFI mode; this config uses systemd-boot"
[[ -n "$HOST" && -f "$REPO/modules/hosts/$HOST/default.nix" ]] ||
	die "usage: $0 <host> [disk]  (hosts: $(cd "$REPO/modules/hosts" && echo *))"

# git may not be on the ISO's PATH; borrow the flake's pinned one.
if ! command -v git >/dev/null; then
	exec "${NIX[@]}" shell --inputs-from "$REPO" nixpkgs#git -c "$0" "$@"
fi
git() { command git -c safe.directory="$REPO" -C "$REPO" "$@"; }

# 1. Disk selection + confirmation
if [[ -z "$DISK" ]]; then
	echo "Disks:"
	lsblk -dno NAME,SIZE,MODEL,TRAN | grep -v '^loop' || true
	echo
	echo "Stable names:"
	find /dev/disk/by-id -name 'nvme-*' -o -name 'ata-*' | grep -v -- '-part' | sort
	read -rp "Disk to ERASE (full /dev/disk/by-id/... path): " DISK
fi
[[ -b "$DISK" ]] || die "$DISK is not a block device"
echo "About to ERASE $DISK: $(lsblk -dno SIZE,MODEL "$(readlink -f "$DISK")")"
read -rp "Type the host name '$HOST' to continue: " ok
[[ "$ok" == "$HOST" ]] || die "aborted"

# 2. Partition, format, mount at /mnt
sed "s|@DISK@|$DISK|" "$REPO/templates/disko-btrfs.nix" >"$REPO/modules/hosts/$HOST/_disko.nix"
# Preflight the rendered template before disko touches the disk: it is a plain
# attrset (not a function), so import it directly.
RENDERED_DISK="$("${NIX[@]}" eval --raw --impure --expr "(import $REPO/modules/hosts/$HOST/_disko.nix).disko.devices.disk.main.device")"
[[ "$RENDERED_DISK" == "$DISK" ]] ||
	die "rendered _disko.nix targets $RENDERED_DISK, not $DISK"
"${NIX[@]}" run --inputs-from "$REPO" disko -- \
	--mode destroy,format,mount --yes-wipe-all-disks "$REPO/modules/hosts/$HOST/_disko.nix"

# 3. Hardware config (filesystems come from _disko.nix, so leave them out)
nixos-generate-config --no-filesystems --root /mnt --show-hardware-config \
	>"$REPO/modules/hosts/$HOST/_hardware-configuration.nix"
git add "modules/hosts/$HOST" # flakes only see files git knows about

# 4. Install
USER_NAME="$("${NIX[@]}" eval --raw "$REPO#nixosConfigurations.$HOST.config.home-manager.users" \
	--apply 'u: builtins.head (builtins.attrNames u)')"
[[ -n "$USER_NAME" ]] || die "no home-manager user defined for $HOST"
nixos-install --flake "$REPO#$HOST" --no-root-passwd

# 5. Password + repo hand-off
echo "Set the login password for $USER_NAME:"
until nixos-enter --root /mnt -c "passwd $USER_NAME"; do echo "try again"; done
FLAKE_DIR="$("${NIX[@]}" eval --raw "$REPO#nixosConfigurations.$HOST.config.programs.nh.flake")"
[[ -n "$FLAKE_DIR" ]] || die "could not read programs.nh.flake for $HOST"
cp -a "$REPO" "/mnt$FLAKE_DIR"
nixos-enter --root /mnt -c "chown -R $USER_NAME:users $FLAKE_DIR"

cat <<EOF

Done. Remove the USB stick and reboot. After logging in:
  cd $FLAKE_DIR
  git add -A && git commit -m "$HOST: hardware + disko" && git push
Root has no password; use sudo as $USER_NAME.
EOF
