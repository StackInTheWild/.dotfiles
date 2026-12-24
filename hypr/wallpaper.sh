#!/bin/bash
# wallpaper.sh next    another random wallpaper
# wallpaper.sh reject  move the current one out of the rotation (never deletes), then next
dir=$HOME/Forks/wallpapers
rejected=$HOME/Forks/wallpapers-lowquality
say() { notify-send -a Wallpaper "$1" "$2"; }

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/wallpaper.lock"; flock -n 9 || exit 0  # ignore key repeats

next() {
    systemctl --user reset-failed hyprpaper.service  # don't let systemd block quick repeats
    systemctl --user restart hyprpaper.service
}

case "$1" in
    next) next ;;
    reject)
        file=$(timeout 3 hyprctl hyprpaper listactive | sed -n 's/^[^:]*: //p' | head -1)
        # only ever touch an existing file directly inside the wallpaper folder
        if [[ ! -f $file || $(dirname -- "$file") != "$dir" ]]; then
            say "Wallpaper not moved" "Couldn't tell which one is showing"; exit 1
        fi
        mkdir -p "$rejected"; name=$(basename -- "$file")
        if [[ -e $rejected/$name ]] || ! mv -n -- "$file" "$rejected/"; then
            say "Wallpaper not moved" "$name is already in $(basename "$rejected")"; exit 1
        fi
        say "Wallpaper removed" "$name moved to $(basename "$rejected")"
        next ;;
    *) echo "usage: $0 next|reject" >&2; exit 2 ;;
esac
