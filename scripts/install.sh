#!/usr/bin/env bash
# Install one host from the NixOS minimal ISO (UEFI, wired): sudo -i, clone the repo, run scripts/install.sh <host> [disk].
set -euo pipefail

die() {
	echo "error: $*" >&2
	exit 1
}
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export NIX_CONFIG="experimental-features = nix-command flakes" # flakes may not be on yet
HOST="${1:-}" DISK="${2:-}"

[[ $EUID -eq 0 ]] || die "run as root (sudo -i first)"
[[ -d /sys/firmware/efi ]] || die "not booted in UEFI mode; this config uses systemd-boot"
[[ -n "$HOST" && -f "$REPO/modules/hosts/$HOST/default.nix" ]] ||
	die "usage: $0 <host> [disk]  (hosts: $(cd "$REPO/modules/hosts" && echo *))"

# git may not be on the ISO's PATH; borrow the flake's pinned one.
if ! command -v git >/dev/null; then
	exec nix shell --inputs-from "$REPO" nixpkgs#git -c "$0" "$@"
fi
git() { command git -c safe.directory="$REPO" -C "$REPO" "$@"; }

if [[ -z "$DISK" ]]; then
	echo "Disks (stable names live in /dev/disk/by-id):"
	lsblk -dno NAME,SIZE,MODEL,TRAN | grep -v '^loop' || true
	find /dev/disk/by-id -name 'nvme-*' -o -name 'ata-*' | grep -v -- '-part' | sort
	read -rp "Disk to ERASE (full /dev/disk/by-id/... path): " DISK
fi
[[ -b "$DISK" ]] || die "$DISK is not a block device"
echo "About to ERASE $DISK: $(lsblk -dno SIZE,MODEL "$(readlink -f "$DISK")")"
read -rp "Type the host name '$HOST' to continue: " ok
[[ "$ok" == "$HOST" ]] || die "aborted"

echo "import ../../../templates/disko-btrfs.nix \"$DISK\"" >"$REPO/modules/hosts/$HOST/_disko.nix"
# Preflight: the file applies the template to $DISK, so import yields the attrset.
RENDERED_DISK="$(nix eval --raw --impure --expr "(import $REPO/modules/hosts/$HOST/_disko.nix).disko.devices.disk.main.device")"
[[ "$RENDERED_DISK" == "$DISK" ]] || die "rendered _disko.nix targets $RENDERED_DISK, not $DISK"
nix run --inputs-from "$REPO" disko -- \
	--mode destroy,format,mount --yes-wipe-all-disks "$REPO/modules/hosts/$HOST/_disko.nix"

# Hardware config: filesystems come from _disko.nix, so leave them out.
nixos-generate-config --no-filesystems --root /mnt --show-hardware-config \
	>"$REPO/modules/hosts/$HOST/_hardware-configuration.nix"
git add "modules/hosts/$HOST" # flakes only see files git knows about

USER_NAME="$(nix eval --raw "$REPO#nixosConfigurations.$HOST.config.home-manager.users" \
	--apply 'u: builtins.head (builtins.attrNames u)')"
[[ -n "$USER_NAME" ]] || die "no home-manager user defined for $HOST"
nixos-install --flake "$REPO#$HOST" --no-root-passwd

echo "Set the login password for $USER_NAME:"
until nixos-enter --root /mnt -c "passwd $USER_NAME"; do echo "try again"; done
FLAKE_DIR="$(nix eval --raw "$REPO#nixosConfigurations.$HOST.config.programs.nh.flake")"
[[ -n "$FLAKE_DIR" ]] || die "could not read programs.nh.flake for $HOST"
cp -a "$REPO" "/mnt$FLAKE_DIR"
nixos-enter --root /mnt -c "chown -R $USER_NAME:users $FLAKE_DIR"

cat <<EOF

Done. Remove the USB stick and reboot. After logging in:
  cd $FLAKE_DIR
  git add -A && git commit -m "$HOST: hardware + disko" && git push
Root has no password; use sudo as $USER_NAME.
EOF
