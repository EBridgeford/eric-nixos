#!/usr/bin/env bash
# Install one host on one drive (UEFI). From this repo's installer image it starts by itself and needs no network; from
# the stock NixOS minimal ISO: sudo -i, clone the repo, run scripts/install.sh <host> [disk].
#
# The image (modules/installer.nix) sets these; without them the system is built from the flake:
#   PREBUILT_SYSTEM  the host's finished system
#   PREBUILT_DISKO   its disko script, written for PREBUILT_DEVICE
#   REPO_URL         where ~/eric-nixos pulls from; REPO_REV is the commit the image was built from, if it had one
set -euo pipefail

die() {
	echo "error: $*" >&2
	exit 1
}
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export NIX_CONFIG="experimental-features = nix-command flakes" # flakes may not be on yet
HOST="${1:-}" DISK="${2:-}"
HOSTDIR="$REPO/modules/hosts/$HOST"

[[ $EUID -eq 0 ]] || die "run as root (sudo -i first)"
[[ -d /sys/firmware/efi ]] || die "not booted in UEFI mode; this config uses systemd-boot"
[[ -n "$HOST" && -f "$HOSTDIR/default.nix" ]] ||
	die "usage: $0 <host> [disk]  (hosts: $(cd "$REPO/modules/hosts" && echo *))"

# git may not be on the ISO's PATH; borrow the flake's pinned one.
if ! command -v git >/dev/null; then
	exec nix shell "$REPO#git" -c "$0" "$@"
fi
git() { command git -c safe.directory="$REPO" -C "$REPO" "$@"; }

# Drives that can be installed to: not the installer's own, not memory-backed.
installer="$(readlink -f "$(findmnt -no SOURCE /iso 2>/dev/null || echo /none)")"
if [[ -b "$installer" ]]; then
	parent="$(lsblk -dnpo PKNAME "$installer")"
	installer="${parent:-$installer}"
fi
drives=()
while read -r name type size; do
	[[ "$type" == disk && "$size" != 0 && "$name" != "$installer" && "$name" != /dev/zram* ]] && drives+=("$name")
done < <(lsblk -dbnpo NAME,TYPE,SIZE)

if [[ -z "$DISK" ]]; then
	((${#drives[@]})) || die "no drive to install to"
	echo
	echo "Install '$HOST' on which drive? Everything on the drive you pick is erased; the others are not touched."
	for i in "${!drives[@]}"; do
		echo
		echo "  $((i + 1)))  $(lsblk -dno SIZE,MODEL,TRAN "${drives[i]}" | xargs)  (${drives[i]})"
		contents="$(lsblk -no TYPE,SIZE,FSTYPE,LABEL,PARTLABEL "${drives[i]}" | sed -n 's/^part */         /p')"
		echo "${contents:-         empty}"
	done
	echo
	until [[ "${n:-}" =~ ^[0-9]+$ ]] && ((n >= 1 && n <= ${#drives[@]})); do
		read -rp "Drive number (1-${#drives[@]}), or Ctrl+C to stop: " n
	done
	DISK="${drives[n - 1]}"
fi
[[ -b "$DISK" ]] || die "$DISK is not a block device"
disk_node="$(readlink -f "$DISK")"
[[ "$disk_node" != "$installer" ]] || die "$DISK is the installer itself"

# The new partitions are found by name, so the same names on another drive would be formatted or mounted instead.
while read -r name label; do
	[[ "$label" != disk-main-* || "$(lsblk -dnpo PKNAME "$name")" == "$disk_node" ]] ||
		die "$name is from an earlier install of this configuration on another drive. Unplug that drive, or erase it, first."
done < <(lsblk -nrpo NAME,PARTLABEL)

# A name for _disko.nix that stays the same across boots.
for link in /dev/disk/by-id/{nvme,ata,scsi,usb,wwn}-*; do
	[[ "$(readlink -f "$link")" == "$disk_node" ]] && DISK="$link" && break
done

USER_NAME="${PREBUILT_USER:-$(nix eval --raw "$REPO#nixosConfigurations.$HOST.config.home-manager.users" \
	--apply 'u: builtins.head (builtins.attrNames u)')}"
FLAKE_DIR="${PREBUILT_FLAKE_DIR:-$(nix eval --raw "$REPO#nixosConfigurations.$HOST.config.programs.nh.flake")}"
[[ -n "$USER_NAME" && -n "$FLAKE_DIR" ]] || die "could not read the user or programs.nh.flake for $HOST"
until [[ -n "${password:-}" && "$password" == "${again:-}" ]]; do
	read -rsp "Login password for $USER_NAME: " password && echo
	read -rsp "The same again: " again && echo
done

echo "Installing $HOST on $DISK. Nothing more to type until it is done."
echo "import ../../../templates/disko-btrfs.nix \"$DISK\"" >"$HOSTDIR/_disko.nix"
if [[ -n "${PREBUILT_SYSTEM:-}" ]]; then
	disko="$(mktemp)"
	sed "s|$PREBUILT_DEVICE|$DISK|g" "$PREBUILT_DISKO" >"$disko"
	bash "$disko" --yes-wipe-all-disks
	nixos-install --system "$PREBUILT_SYSTEM" --no-root-passwd --no-channel-copy
else
	# Preflight: the file applies the template to $DISK, so import yields the attrset.
	RENDERED_DISK="$(nix eval --raw --impure --expr "(import $HOSTDIR/_disko.nix).disko.devices.disk.main.device")"
	[[ "$RENDERED_DISK" == "$DISK" ]] || die "rendered _disko.nix targets $RENDERED_DISK, not $DISK"
	nix run "$REPO#disko" -- --mode destroy,format,mount --yes-wipe-all-disks "$HOSTDIR/_disko.nix"
	# Hardware config: filesystems come from _disko.nix, so leave them out.
	nixos-generate-config --no-filesystems --root /mnt --show-hardware-config >"$HOSTDIR/_hardware-configuration.nix"
	git add "modules/hosts/$HOST" # flakes only see files git knows about
	nixos-install --flake "$REPO#$HOST" --no-root-passwd
fi
nixos-enter --root /mnt -c chpasswd <<<"$USER_NAME:$password"

# The image carries the files without their history: fetch it when there is a network, or leave that for later.
history="In $FLAKE_DIR, which has no history yet: git fetch origin && git reset ${REPO_REV:-origin/main} || git reset origin/main"
if [[ -n "${REPO_URL:-}" ]]; then
	git init -q -b main
	git remote add origin "$REPO_URL" 2>/dev/null || true
	if GIT_TERMINAL_PROMPT=0 timeout 120 git fetch -q origin 2>/dev/null; then
		git reset -q "${REPO_REV:-origin/main}" 2>/dev/null || git reset -q origin/main
		git branch -q --set-upstream-to=origin/main main
		history=""
	fi
fi
[[ -d "$REPO/.git" ]] && git add -A
cp -a "$REPO" "/mnt$FLAKE_DIR"

todo="/mnt$(dirname "$FLAKE_DIR")/after-install.txt"
{
	echo "Left to do by hand on $HOST (more in $FLAKE_DIR/README.md, \"First login\"):"
	echo "- Wi-Fi, without a cable: nmtui"
	[[ -z "$history" ]] || echo "- $history"
	cat <<-EOF
		- gh auth login, then in $FLAKE_DIR: git add -A && git commit -m "$HOST: disk" && git push
		- ~/.config/git/work-identity: your name and email for ~/work (README, Mac step 5)
		- Sign in: 1Password, Firefox, Claude Code and OpenCode, Discord, Steam
		- Steam and Discord settings, once: README, "Games" and "Voice chat"
		- Hex downloads its speech model by itself; hex status says when it is ready
		- Another system on another drive (Windows): pick it in the firmware's boot menu at power-on
	EOF
	[[ "$HOST" != nvidia ]] || echo '- Black screen: restart and pick "NixOS (safe-graphics)" in the boot menu (README, "Rollback and troubleshooting")'
} >"$todo"
nixos-enter --root /mnt -c "chown -R $USER_NAME:users $FLAKE_DIR $FLAKE_DIR/../after-install.txt"
sync

echo
cat "$todo"
echo
echo "Done. This list is also in ~/after-install.txt. Root has no password; use sudo as $USER_NAME."
