# shellcheck shell=bash
root="$HOME/.nosnap/cargo-build"
[ -d "$root" ] || exit 0
for d in "$root"/*/*/; do
	d=${d%/}
	[ -d "$d" ] || continue
	if [ -n "$(find "$d" -mtime -2 -print -quit)" ]; then continue; fi
	lock="$d/debug/.cargo-build-lock"
	if [ -e "$lock" ] && ! flock -n "$lock" true; then continue; fi
	echo "removing $d ($(du -sh "$d" | cut -f1))"
	rm -rf "$d"
done
