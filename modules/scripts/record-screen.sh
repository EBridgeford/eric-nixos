# shellcheck shell=bash
state="${XDG_RUNTIME_DIR:-/tmp}/record-screen.state"
log="${XDG_RUNTIME_DIR:-/tmp}/record-screen.log"

rec_pid=""
rec_file=""
if [ -r "$state" ]; then
	rec_pid=$(sed -n 's/^pid=//p' "$state")
	rec_file=$(sed -n 's/^file=//p' "$state")
fi

# Toggle: any invocation while a recording runs stops it.
if [ -n "$rec_pid" ] && kill -0 "$rec_pid" 2>/dev/null; then
	kill -INT "$rec_pid" || true # wf-recorder finalises the file on SIGINT
	rm -f "$state"
	notify-send "Recording stopped" "${rec_file:-$HOME/Videos/Recordings}"
	exit 0
fi
rm -f "$state"

# "region" records a slurp selection; otherwise the focused output is recorded.
geometry=""
if [ "${1:-}" = region ]; then
	geometry=$(slurp) || exit 0 # selection cancelled
	[ -n "$geometry" ] || exit 0
fi

# Desktop audio: the monitor of the default sink.
sink=$(pactl get-default-sink 2>/dev/null) || sink=""
audio=()
if [ -n "$sink" ]; then
	audio=(-a "$sink.monitor")
fi

region_args=()
if [ -n "$geometry" ]; then
	region_args=(-g "$geometry")
fi

# Without a region, wf-recorder asks on stdin when several outputs exist, so name the focused one.
output_args=()
if [ -z "$geometry" ]; then
	output=$(niri msg --json focused-output | jq -r '.name // empty') || output=""
	if [ -n "$output" ]; then
		output_args=(-o "$output")
	fi
fi

mkdir -p "$HOME/Videos/Recordings"
file="$HOME/Videos/Recordings/$(date +%Y%m%d-%H%M%S).mp4"

# setsid keeps the recorder alive after the keybind's shell exits.
setsid wf-recorder "${audio[@]}" "${region_args[@]}" "${output_args[@]}" -f "$file" >"$log" 2>&1 &
rec_pid=$!
printf 'pid=%s\nfile=%s\n' "$rec_pid" "$file" >"$state"

# Catch an immediate failure (bad audio device, no output) rather than leave a state file a toggle cannot use.
sleep 1
if ! kill -0 "$rec_pid" 2>/dev/null; then
	rm -f "$state"
	notify-send "Recording failed" "wf-recorder exited, see $log"
	exit 1
fi
notify-send "Recording started" "$file"
