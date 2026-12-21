# shellcheck shell=bash
for d in /sys/fs/btrfs/*/allocation/data; do
	for knob in dynamic_reclaim periodic_reclaim; do
		if [ -w "$d/$knob" ]; then echo 1 >"$d/$knob"; fi
	done
done
