# scripts/install.sh writes the drive you pick here; the system itself finds its partitions by name.
import ../../../templates/disko-btrfs.nix "/dev/disk/by-id/picked-at-install"
