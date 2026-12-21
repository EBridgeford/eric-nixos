# shellcheck shell=bash
set -euo pipefail

# hyprctl comes from the system Hyprland.
hyprctl binds -j |
	jq -r '
    def bit($b): ((.modmask / $b) | floor) % 2 == 1;
    def combo:
      ([ (if bit(64) then "SUPER" else empty end),
         (if bit(4) then "CTRL" else empty end),
         (if bit(1) then "SHIFT" else empty end),
         (if bit(8) then "ALT" else empty end) ]
       + [ (if .key != "" then .key
            elif .keycode != 0 then "code:" + (.keycode | tostring)
            else "?" end) ]
       | join(" + "));
    def action:
      if (.description // "") != "" then .description
      elif (.dispatcher | test("^HL\\.Dispatcher\\("))
        then (.dispatcher | capture("^HL\\.Dispatcher\\((?<name>.*)\\)$") | .name)
      elif (.arg // "") != "" then .dispatcher + " " + .arg
      else .dispatcher end;
    [ .[] | combo + "   " + action ] | sort | .[]' |
	fuzzel --dmenu --prompt "keybinds> " --placeholder "filter keybinds..." >/dev/null || true
