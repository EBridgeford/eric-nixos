# shellcheck shell=bash
state="${XDG_STATE_HOME:-$HOME/.local/state}/btrfs-space-warning"
usage=$(btrfs filesystem usage -b / 2>/dev/null)
unalloc=$(awk '/Device unallocated:/ {print $3}' <<<"$usage")
read -r msize mused < <(sed -n 's/^Metadata,[^:]*: *Size:\([0-9]*\), *Used:\([0-9]*\).*/\1 \2/p' <<<"$usage")
if [ -z "$unalloc" ] || [ -z "$msize" ]; then exit 0; fi
gib=$((unalloc / 1073741824))
pct=$((mused * 100 / msize))
if [ "$gib" -lt 20 ] && [ "$pct" -ge 85 ]; then
	msg="btrfs /: ${gib} GiB unallocated, metadata ${pct}% used; writes will soon fail with ENOSPC. Run: sudo systemctl start btrfs-balance"
	mkdir -p "$(dirname "$state")"
	echo "$msg" >"$state"
	logger -p user.warning -t btrfs-space-check "$msg"
	notify-send -u critical "Disk metadata low" "$msg" || true
else
	rm -f "$state"
fi
