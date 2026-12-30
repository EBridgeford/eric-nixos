# shellcheck shell=bash
# niri has no scratchpad, so "scratch" is a workspace that exists only while it holds windows.
# Usage: scratchpad send | toggle
name=scratch
# "window-id workspace-id" for each window sent away, so a send from scratch can take it back.
memory="${XDG_RUNTIME_DIR:-/tmp}/scratchpad.sent"

# The id of the scratch workspace in a workspaces listing; empty if there is none.
scratch_id() {
	jq -r --arg n "$name" '[.[] | select(.name == $n)][0].id // empty' <<<"$1"
}

# Number of windows on a workspace id, from a fresh windows listing.
window_count() {
	niri msg --json windows | jq --argjson w "$1" '[.[] | select(.workspace_id == $w)] | length'
}

# Unname scratch once it is empty, so niri drops it instead of keeping an empty named workspace.
cleanup() {
	local id
	id=$(scratch_id "$(niri msg --json workspaces)")
	[ -n "$id" ] || return 0
	if [ "$(window_count "$id")" -eq 0 ]; then
		niri msg action unset-workspace-name "$name"
	fi
}

# Name the workspace the window was just moved to. Read the state again first: the move can
# drop an empty workspace, which shifts the indexes.
name_new_workspace() {
	local ws idx
	ws=$(niri msg --json windows | jq -r --argjson w "$1" '[.[] | select(.id == $w)][0].workspace_id // empty')
	idx=$(niri msg --json workspaces | jq -r --argjson w "$ws" '[.[] | select(.id == $w)][0].idx // empty')
	if [ -z "$idx" ]; then
		echo "scratchpad: the window went missing" >&2
		exit 1
	fi
	niri msg action set-workspace-name --workspace "$idx" "$name"
}

# Send a window from scratch back to the workspace it was sent from.
take_out() {
	local wid=$1 cur=$2 workspaces=$3 from out target
	from=$(awk -v w="$wid" '$1 == w { print $2 }' "$memory" 2>/dev/null | tail -n 1) || true
	out=$(jq -r --argjson w "$cur" '[.[] | select(.id == $w)][0].output // empty' <<<"$workspaces")
	target=""
	if [ -n "$from" ]; then
		target=$(jq -r --argjson f "$from" --arg o "$out" \
			'[.[] | select(.id == $f and .output == $o)][0].idx // empty' <<<"$workspaces")
	fi
	if [ -n "$target" ]; then
		niri msg action move-window-to-workspace --window-id "$wid" --focus false "$target"
	else
		# The source workspace is gone: use the one above scratch.
		niri msg action move-window-to-workspace-up --focus false
	fi
	if [ -f "$memory" ]; then
		sed -i "/^$wid /d" "$memory"
	fi
}

send() {
	local window wid cur workspaces windows scratch out last
	window=$(niri msg --json focused-window)
	wid=$(jq -r '.id // empty' <<<"$window")
	cur=$(jq -r '.workspace_id // empty' <<<"$window")
	# Nothing focused, nothing to send.
	[ -n "$wid" ] && [ -n "$cur" ] || return 0

	workspaces=$(niri msg --json workspaces)
	windows=$(niri msg --json windows)
	scratch=$(scratch_id "$workspaces")

	if [ -n "$scratch" ] && [ "$cur" = "$scratch" ]; then
		take_out "$wid" "$cur" "$workspaces"
		return 0
	fi

	if [ -n "$scratch" ]; then
		niri msg action move-window-to-workspace --window-id "$wid" --focus false "$name"
	else
		# No scratch yet: a new workspace after the last one on this output that holds a window.
		out=$(jq -r --argjson w "$cur" '[.[] | select(.id == $w)][0].output // empty' <<<"$workspaces")
		last=$(jq -r --arg o "$out" --argjson ws "$windows" '
			[.[] | select(.output == $o) | .id as $i | select(any($ws[]; .workspace_id == $i)) | .idx]
			| max // 0' <<<"$workspaces")
		niri msg action move-window-to-workspace --window-id "$wid" --focus false "$((last + 1))"
		name_new_workspace "$wid"
	fi
	printf '%s %s\n' "$wid" "$cur" >>"$memory"
}

toggle() {
	local workspaces focused scratch
	workspaces=$(niri msg --json workspaces)
	focused=$(jq -r '[.[] | select(.is_focused)][0].name // empty' <<<"$workspaces")
	if [ "$focused" = "$name" ]; then
		niri msg action focus-workspace-previous
		return 0
	fi
	# Only a scratch that holds windows is shown; an empty one is cleaned up below.
	scratch=$(scratch_id "$workspaces")
	if [ -n "$scratch" ] && [ "$(window_count "$scratch")" -gt 0 ]; then
		niri msg action focus-workspace "$name"
	fi
}

case "${1:-}" in
send) send ;;
toggle) toggle ;;
*)
	echo "usage: scratchpad send | toggle" >&2
	exit 2
	;;
esac
cleanup
