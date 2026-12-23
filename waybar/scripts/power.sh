#!/bin/bash
# Power menu. Everything except Lock asks for confirmation.
theme="$(dirname "$(readlink -f "$0")")/menu.rasi"
# Single click selects; Escape or a click outside closes. An optional argument is the heading.
menu() { rofi -dmenu -i -no-custom -theme "$theme" -hover-select -me-select-entry "" -me-accept-entry MousePrimary ${1:+-mesg "$1"}; }
choice=$(printf 'Lock\nLog out\nRestart\nShut down\n' | menu) || exit 0
[[ $choice == Lock ]] && exec loginctl lock-session
[[ $(printf 'Cancel\n%s\n' "$choice" | menu "$choice?") == "$choice" ]] || exit 0
case "$choice" in
    "Log out") hyprctl dispatch 'hl.dsp.exit()' ;;
    Restart) systemctl reboot ;;
    "Shut down") systemctl poweroff ;;
esac
