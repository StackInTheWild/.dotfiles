#!/bin/bash
# Wi-Fi dropdown for Waybar, using NetworkManager.
# `wifi.sh --list` prints the parsed networks from nmcli-style stdin (for testing).
theme="$(dirname "$(readlink -f "$0")")/menu.rasi"
style='window { width: 300px; x-offset: -60px; } listview { lines: 9; }'
menu() { rofi -dmenu -i -no-custom -theme "$theme" -theme-str "$style" -hover-select -me-select-entry "" -me-accept-entry MousePrimary "$@"; }
say() { local b=${2//&/&amp;}; b=${b//</&lt;}; notify-send -a Wi-Fi -- "$1" "${b//>/&gt;}"; }

# Network names are untrusted: anyone nearby can broadcast any bytes. They are read as hex so
# they cannot forge rows, and names with control characters are skipped.
# in:  IN-USE:SIGNAL:SECURITY:SSID-HEX (nmcli -t)
# out: tab-separated active, signal, security, ssid. One row per name, current first, then strongest.
parse() {
    local line use sig sec hex ssid
    while IFS= read -r line; do
        use=${line%%:*}; line=${line#*:}; sig=${line%%:*}; line=${line#*:}; sec=${line%%:*}; hex=${line#*:}
        [[ $sig =~ ^[0-9]{1,3}$ && $hex =~ ^([0-9A-Fa-f]{2})+$ ]] || continue
        [[ $hex =~ ^(..)*([01].|7[Ff]) ]] && continue
        printf -v ssid '%b' "$(sed 's/../\\x&/g' <<<"$hex")"
        [[ $use == '*' ]] && use=1 || use=0
        printf '%s\t%s\t%s\t%s\n' "$use" "$sig" "${sec:-open}" "$ssid"
    done | sort -t$'\t' -k1,1nr -k2,2nr | awk -F'\t' '!seen[$4]++'
}
[[ $1 == --list ]] && { parse; exit; }

if [[ $(nmcli radio wifi) != enabled ]]; then
    [[ $(printf 'Turn Wi-Fi on\n' | menu -mesg "Wi-Fi is off") ]] && nmcli radio wifi on
    exit
fi

# Open at once with known networks, scan in the background, then reopen with fresh results
tmp=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/wifi-menu.XXXXXX")
bg=""
trap '[[ -n $bg ]] && kill "$bg" 2>/dev/null; rm -rf "$tmp"' EXIT
scan() {
    nmcli -t -f SSID dev wifi list --rescan "$1" >/dev/null 2>&1
    touch "$tmp/done"
    for _ in {1..40}; do [[ -s $tmp/pid ]] && break; sleep 0.05; done  # menu may still be opening
    [[ -s $tmp/pid ]] && kill "$(<"$tmp/pid")" 2>/dev/null
}
rm -f "$tmp/done"; scan auto & bg=$!
while :; do
    rm -f "$tmp/pid"; msg=(); [[ -n $bg ]] && msg=(-mesg "Scanning…")
    mapfile -t nets < <(nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID-HEX dev wifi list --rescan no | parse)
    rows=()
    for n in "${nets[@]}"; do
        IFS=$'\t' read -r use sig sec ssid <<<"$n"
        [[ $sig =~ ^[0-9]{1,3}$ ]] || sig=0
        if   (( sig >= 80 )); then i=$'\U000f0928'; elif (( sig >= 60 )); then i=$'\U000f0925'
        elif (( sig >= 40 )); then i=$'\U000f0922'; elif (( sig >= 20 )); then i=$'\U000f091f'
        else i=$'\U000f092f'; fi
        mark=""; (( use )) && mark=$'   \U000f012c'
        rows+=("$i"$'\u2002\u2002'"$ssid$mark")
    done
    n=${#rows[@]}
    pick=$(printf '%s\n' "${rows[@]}" "Scan again" "Turn Wi-Fi off" "Network settings" | menu -format i -pid "$tmp/pid" "${msg[@]}")
    if [[ ! $pick =~ ^[0-9]+$ ]]; then
        [[ -n $bg && -e $tmp/done ]] && { bg=""; continue; }  # closed by the finished scan
        exit 0
    fi
    case $(( pick - n )) in
        0) [[ -n $bg ]] && kill "$bg" 2>/dev/null; rm -f "$tmp/done"; scan yes & bg=$!; continue ;;
        1) nmcli radio wifi off; exit ;;
        2) exec nm-connection-editor ;;
    esac
    break
done

IFS=$'\t' read -r use sig sec ssid <<<"${nets[pick]}"
if (( use )); then
    [[ $(printf 'Cancel\nDisconnect\n' | menu -mesg "Connected") == Disconnect ]] &&
        nmcli dev disconnect "$(nmcli -t -f DEVICE,TYPE dev | awk -F: '$2=="wifi"{print $1; exit}')"
    exit
fi

# Saved network: reuse its profile
while read -r uuid; do
    if [[ $(nmcli -g 802-11-wireless.ssid con show "$uuid") == "$ssid" ]]; then
        err=$(nmcli -w 30 con up "$uuid" 2>&1) && say "Connected" "$ssid" || say "Couldn't connect to $ssid" "$err"
        exit
    fi
done < <(nmcli -t -f UUID,TYPE con show | awk -F: '$2=="802-11-wireless"{print $1}')

case "$sec" in
    *802.1X*) say "$ssid needs a work or school login" "Set it up in Network settings"; exec nm-connection-editor ;;
    open|OWE) pw="" ;;
    *) pw=$(rofi -dmenu -password -theme "$theme" -theme-str "$style"' mainbox { children: [ message, inputbar ]; } inputbar { children: [ entry ]; padding: 8px 10px; } entry { placeholder: "Password"; placeholder-color: #7f849c; }' -mesg "Password required" </dev/null) || exit 0
       [[ -n $pw ]] || exit 0 ;;
esac
# Password goes through stdin so it never appears in the process list
before=$(nmcli -t -f UUID con show)
if err=$(nmcli -w 30 --ask dev wifi connect "$ssid" <<<"$pw" 2>&1); then
    say "Connected" "$ssid"
else
    # don't keep a half-made profile with a wrong password
    nmcli -t -f UUID con show | grep -vxF "$before" | while read -r u; do nmcli con delete "$u" >/dev/null; done
    say "Couldn't connect to $ssid" "Check the password and try again"
fi
