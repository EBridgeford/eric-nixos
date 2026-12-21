# shellcheck shell=bash
set -euo pipefail

cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/cliphist/thumbs"
mkdir -p "$cache_dir"

entries="$(cliphist list)"
if [ -z "$entries" ]; then
	fuzzel --dmenu --prompt "clipboard> " --placeholder "clipboard is empty" </dev/null >/dev/null || true
	exit 0
fi

# cliphist's preview is "<id>\t<text>" or, for images, "<id>\t[[ binary data <size> <format> <w>x<h> ]]".
# Fuzzel reads Rofi's extended dmenu protocol ("\0icon\x1f<path>") and only loads PNG/SVG icons, so
# image entries are decoded to PNG thumbnails. The menu goes through a file because bash variables
# cannot hold the NUL.
menu="$(mktemp)"
trap 'rm -f "$menu"' EXIT
declare -A known=()
ids=()
while IFS=$'\t' read -r id preview; do
	[ -n "$id" ] || continue
	known["$id"]=1
	thumb=""
	case "$preview" in
	"[[ binary data"*"png "* | "[[ binary data"*"jpeg "* | "[[ binary data"*"bmp "* | "[[ binary data"*"gif "* | "[[ binary data"*"tiff "*)
		thumb="$cache_dir/$id.png"
		if [ ! -s "$thumb" ]; then
			tmp="$(mktemp)"
			if printf '%s\t' "$id" | cliphist decode >"$tmp"; then
				magick "${tmp}[0]" -thumbnail 64x64 "$thumb" 2>/dev/null || rm -f "$thumb"
			fi
			rm -f "$tmp"
		fi
		[ -s "$thumb" ] || thumb=""
		;;
	esac
	ids+=("$id")
	if [ -n "$thumb" ]; then
		printf '%s\0icon\x1f%s\n' "$preview" "$thumb" >>"$menu"
	else
		printf '%s\n' "$preview" >>"$menu"
	fi
done <<<"$entries"

# --index keeps the numeric id out of the menu; --no-sort keeps cliphist's order so the index maps onto $ids.
choice="$(fuzzel --dmenu --index --no-sort --prompt "clipboard> " <"$menu")" || exit 0
[[ "$choice" =~ ^[0-9]+$ ]] || exit 0
printf '%s\t' "${ids[$choice]}" | cliphist decode | wl-copy

# Drop thumbnails whose entry left the history.
for thumb in "$cache_dir"/*.png; do
	[ -e "$thumb" ] || continue
	name="${thumb##*/}"
	[ -n "${known[${name%.png}]:-}" ] || rm -f "$thumb"
done
