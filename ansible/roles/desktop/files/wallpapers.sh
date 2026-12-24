#!/bin/bash
# Downloads the wallpaper collection and sets aside every picture that is not in the keep list.
set -euo pipefail
keep=$1 dir=$HOME/Forks/wallpapers other=$HOME/Forks/wallpapers-other
mkdir -p "$HOME/Forks" "$other"
tmp=$(mktemp -d "$HOME/Forks/.wallpapers-XXXXXX"); trap 'rm -rf -- "$tmp"' EXIT
git clone -q --depth 1 https://github.com/dwt1/wallpapers.git "$tmp/w"
cd "$tmp/w"
for f in *.jpg *.png; do
    [ -e "$f" ] || continue
    grep -qxF -- "$f" "$keep" || mv -n -- "$f" "$other/"
done
mv -T "$tmp/w" "$dir"
