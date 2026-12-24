#!/bin/bash
# The MacBook's speakers need the snd_hda_macbookpro driver. DKMS rebuilds it for each new kernel.
#   sound-driver.sh status    succeeds if it is installed for every installed kernel
#   sound-driver.sh install <commit> <patch>    run as root
set -euo pipefail
name=snd_hda_macbookpro ver=0.1 src=/usr/src/snd_hda_macbookpro-0.1

missing() {
    local k; for k in /usr/lib/modules/*/pkgbase; do
        k=$(basename "$(dirname "$k")")
        dkms status "$name/$ver" -k "$k" | grep -q ': installed' || echo "$k"
    done
}
case $1 in
status) m=$(missing); [ -z "$m" ] || { echo "not installed for: "$m; exit 1; } ;;
install)
    if [ ! -d "$src" ]; then
        tmp=$(mktemp -d /usr/src/.sound-XXXXXX); trap 'rm -rf -- "$tmp"' EXIT
        git -C "$tmp" init -q
        git -C "$tmp" fetch -q --depth 1 https://github.com/davidjo/snd_hda_macbookpro.git "$2"
        git -C "$tmp" checkout -q FETCH_HEAD
        git -C "$tmp" apply "$3"
        rm -rf -- "$tmp/.git"; chmod 755 "$tmp"; mv -T "$tmp" "$src"
    fi
    dkms status "$name/$ver" | grep -q . || dkms add "$name/$ver"
    for k in $(missing); do dkms install "$name/$ver" -k "$k" --force; done
    m=$(missing); [ -z "$m" ] || { echo "still not installed for: "$m; exit 1; } ;;
esac
