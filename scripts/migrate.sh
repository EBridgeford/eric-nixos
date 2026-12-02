#!/usr/bin/env bash
# Move an existing (channel-based, minimal) NixOS install onto this flake.
# Run as your normal user from a clone of this repo:
#
#   nix-shell -p git --run 'git clone https://github.com/<you>/eric-nixos ~/eric-nixos'
#   ~/eric-nixos/scripts/migrate.sh <host>
#
# It copies the machine's hardware config to modules/hosts/<host>/_hardware-configuration.nix,
# keeps its original system.stateVersion in modules/hosts/<host>/default.nix, carries over
# LUKS lines to modules/hosts/<host>/_carried-over.nix, then runs "nixos-rebuild boot"
# (activates on next reboot).
set -euo pipefail

die() {
	echo "error: $*" >&2
	exit 1
}
warn() { echo "WARNING: $*" >&2; }
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST="${1:-}"
OLD=/etc/nixos/configuration.nix
HOSTDIR="$REPO/modules/hosts/$HOST"
export NIX_CONFIG="experimental-features = nix-command flakes" # flakes may not be on yet

[[ -e /etc/NIXOS ]] || die "this machine is not NixOS; use scripts/install.sh from the ISO instead"
[[ $EUID -ne 0 ]] || die "run as your normal user; the script calls sudo itself"
[[ -n "$HOST" && -f "$HOSTDIR/default.nix" ]] ||
	die "usage: $0 <host>  (hosts: $(cd "$REPO/modules/hosts" && echo *))"
[[ -f "$OLD" && -f /etc/nixos/hardware-configuration.nix ]] || die "/etc/nixos is not the stock layout"
command -v git >/dev/null || exec nix-shell -p git --run "$0 $*"

# 1. Boot loader must match (this flake uses systemd-boot on UEFI)
[[ -d /sys/firmware/efi ]] || die "BIOS boot detected. Switch modules/hosts/$HOST to boot.loader.grub before migrating."
if ! sudo bootctl is-installed >/dev/null 2>&1; then
	warn "systemd-boot is not installed (probably GRUB). The rebuild will install systemd-boot"
	warn "into the ESP; check that /boot is the EFI partition: $(findmnt -no SOURCE,FSTYPE /boot || echo '/boot not mounted!')"
	read -rp "Continue? [y/N] " a
	[[ "$a" == y ]] || exit 1
fi

# 2. Hardware config + original stateVersion
cp /etc/nixos/hardware-configuration.nix "$HOSTDIR/_hardware-configuration.nix"
rm -f "$HOSTDIR/_disko.nix" # existing partitions: disko must not manage them
STATE="$(sed -nE 's/^[[:space:]]*system\.stateVersion[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$OLD" | head -1)"
[[ -n "$STATE" ]] || die "could not find system.stateVersion in $OLD"
sed -i -E "s|^([[:space:]]*system\.stateVersion = )\"[^\"]*\";|\1\"$STATE\";|" "$HOSTDIR/default.nix"
echo "Kept system.stateVersion = \"$STATE\""

# 3. Carry over settings the installer puts in configuration.nix that we must not lose
LUKS="$(grep -E '^[[:space:]]*boot\.initrd\.luks\.devices' "$OLD" || true)"
if [[ -n "$LUKS" ]]; then
	printf '# Carried over from %s by migrate.sh\n{\n%s\n}\n' "$OLD" "$LUKS" >"$HOSTDIR/_carried-over.nix"
	echo "Carried over LUKS settings into modules/hosts/$HOST/_carried-over.nix:"
	echo "$LUKS"
fi
echo
echo "Review anything else from the old config you still want (not migrated automatically):"
grep -nE 'boot\.loader|swapDevices|fileSystems|services\.|hardware\.|users\.users' "$OLD" | grep -v '^[0-9]*:[[:space:]]*#' || true

FLAKE_USER="$(nix eval --raw "$REPO#nixosConfigurations.$HOST.config.home-manager.users" --apply 'u: builtins.head (builtins.attrNames u)' 2>/dev/null || true)"
[[ "$FLAKE_USER" == "$USER" ]] || warn "flake user is '$FLAKE_USER' but you are '$USER': a new account will be created; set its password with 'sudo passwd $FLAKE_USER' before rebooting."

# 4. Build and stage for next boot
git -C "$REPO" add -A "modules/hosts/$HOST"
sudo --preserve-env=NIX_CONFIG nixos-rebuild boot --flake "$REPO#$HOST"

cat <<EOF

Staged. Reboot to start Hyprland via greetd; the old generation stays in the boot menu.
After a good boot:
  sudo nix-channel --remove nixos        # channels are unused now
  cd $REPO && git commit -am "$HOST: migrate" && git push
  nh os switch                           # future rebuilds
EOF
