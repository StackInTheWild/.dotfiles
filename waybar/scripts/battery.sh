#!/bin/bash
# Prints battery JSON for Waybar whenever UPower reports a change.
# `battery.sh --parse` formats `upower -i` text from stdin (for testing).
export LC_ALL=C.UTF-8
DEV=/org/freedesktop/UPower/devices/DisplayDevice

# "3.2 hours" / "45.3 minutes" -> "3h12" / "45m"; anything else -> nothing
short() {
    awk -v v="$1" 'BEGIN {
        split(v, a, " "); if (a[1] !~ /^[0-9]+([.][0-9]+)?$/) exit
        if (a[2] ~ /^day/) m = a[1]*1440; else if (a[2] ~ /^hour/) m = a[1]*60
        else if (a[2] ~ /^minute/) m = a[1]; else exit
        m = int(m + 0.5); if (m < 1) exit
        if (m >= 60) printf "%dh%02d", int(m/60), m%60; else printf "%dm", m }'
}

parse() {
    local key val state="" pct="" left="" time="" icon class="" tip missing=""
    while IFS=: read -r key val; do
        key="${key#"${key%%[![:space:]]*}"}"; val="${val#"${val%%[![:space:]]*}"}"
        case "$key" in
            state) state=$val ;;
            percentage) pct=${val%%%*}; pct=${pct%%.*} ;;
            "time to empty") time=$(short "$val"); left=${time:+$time left} ;;
            icon-name) [[ $val == *battery-missing* ]] && missing=1 ;;
            "time to full") time=$(short "$val"); left=${time:+$time until full} ;;
        esac
    done
    if [[ $missing ]]; then printf '{"text":""}\n'; return; fi   # a PC without a battery: hide it
    if [[ ! $pct =~ ^[0-9]+$ ]]; then
        printf '{"text":"?","tooltip":"Battery unavailable","class":"critical"}\n'; return
    fi
    case "$state" in
        charging) icon=$'\U000f0084'; tip="Charging" ;;
        fully-charged) icon=$'\U000f06a5'; tip="Fully charged" ;;
        pending-charge) icon=$'\U000f06a5'; tip="Plugged in, not charging" ;;
        *)
            tip="On battery"
            if   (( pct >= 95 )); then icon=$'\U000f0079'
            elif (( pct < 10 ));  then icon=$'\U000f008e'
            else printf -v icon "\\U$(printf '%08x' $(( 0xf007a + pct / 10 - 1 )))"
            fi
            if (( pct <= 15 )); then class=critical; elif (( pct <= 30 )); then class=warning; fi ;;
    esac
    [[ $state == charging || $state == discharging ]] || { time=""; left=""; }
    printf '{"text":"%s\u2002%s%%%s","tooltip":"%s","class":"%s"}\n' "$icon" "$pct" "${time:+$'\u2002'$time}" "$tip${left:+, $left}" "$class"
}

if [[ $1 == --parse ]]; then parse; exit; fi

exec 3< <(exec upower --monitor)
mon=$!
trap 'kill "$mon" 2>/dev/null' EXIT
trap 'exit 0' TERM INT HUP PIPE
last=""
while :; do
    now=$(upower -i "$DEV" | parse)
    [[ $now != "$last" ]] && { echo "$now" || exit; last=$now; }
    read -r -t 30 -u 3 _; rc=$?          # wake on an event, or every 30s regardless
    (( rc > 0 && rc <= 128 )) && exit 1  # monitor died: Waybar restarts us
done
