# shellcheck shell=bash
# Fed to SUPER+SHIFT+E. Dismissing fuzzel does nothing.
if ! choice=$(printf '%s\n' "Lock" "Logout" "Suspend" "Reboot" "Shutdown" | fuzzel --dmenu --prompt "power> "); then
	exit 0
fi
case "$choice" in
Lock) loginctl lock-session ;;
# hyprshutdown closes open apps gracefully, then exits Hyprland (hl.dsp.exit alone just kills the session).
Logout) exec hyprshutdown --top-label "Logging out..." ;;
Suspend) systemctl suspend ;;
Reboot) systemctl reboot ;;
Shutdown) systemctl poweroff ;;
esac
