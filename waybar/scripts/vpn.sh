#!/bin/bash
# Shows a shield while a WireGuard or OpenVPN (tun) interface is up.
exec 3< <(exec ip monitor link)
mon=$!
trap 'kill "$mon" 2>/dev/null' EXIT
trap 'exit 0' TERM INT HUP PIPE
last=unset
while :; do
    ifs=$( { ip -o link show up type wireguard; ip -o link show up type tun; } 2>/dev/null | awk -F': ' '{print $2}' | paste -sd' ')
    if [[ $ifs != "$last" ]]; then
        if [[ -n $ifs ]]; then printf '{"text":"%s","tooltip":"VPN connected (%s)"}\n' $'\U000f099d' "$ifs"
        else printf '{"text":""}\n'; fi || exit
        last=$ifs
    fi
    read -r -t 30 -u 3 _; rc=$?
    (( rc > 0 && rc <= 128 )) && exit 1
done
