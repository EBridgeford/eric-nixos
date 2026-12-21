# shellcheck shell=bash
if ! btrfs balance status / | grep -q 'No balance found'; then
	echo "a balance is already running; skipping"
	exit 0
fi
btrfs balance start -dusage=5 /
btrfs balance start -dusage=30 -musage=30 /
btrfs filesystem usage / | grep -E 'unallocated|^Metadata'
