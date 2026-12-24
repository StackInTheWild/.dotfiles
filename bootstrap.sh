#!/bin/bash
# Sets up an Arch Linux machine from these dotfiles.
#   ./bootstrap.sh                    asks which machine this is, then sets it up
#   ./bootstrap.sh macbook            names the machine
#   ./bootstrap.sh macbook --check --diff    preview only; more options go to ansible-playbook
set -euo pipefail

repo=${DOTFILES_REPO:-https://github.com/davidlacasse/.dotfiles.git}
branch=${DOTFILES_BRANCH:-main}
dir=$HOME/Repositories/.dotfiles

die() { echo "bootstrap: $*" >&2; exit 1; }
[ "$(id -u)" != 0 ] || die "run this as your normal user, not root"
command -v pacman >/dev/null || die "this only works on Arch Linux"
command -v sudo >/dev/null || die "install sudo and give your user access first"

if ! command -v git >/dev/null || ! command -v ansible-playbook >/dev/null; then
    echo "Installing git and ansible (this also updates the system)..."
    sudo pacman -Syu --needed git ansible
    sudo -k   # forget the password again before anything gets built
fi

# Run from a checkout: use it. Otherwise download the dotfiles.
here=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)
if [ -f "$here/ansible/site.yml" ]; then
    dir=$here
elif [ ! -e "$dir" ]; then
    git clone --branch "$branch" "$repo" "$dir"
fi
[ -f "$dir/ansible/site.yml" ] || die "$dir exists but has no playbook; update it first"
cd "$dir/ansible"

machine=
if [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; then machine=$1; shift; fi
if [ -z "$machine" ]; then
    mapfile -t names < <(basename -s .yml -a hosts/*.yml)
    PS3="Which machine is this? "
    select machine in "${names[@]}"; do [ -n "$machine" ] && break; done </dev/tty
fi
[ -f "hosts/$machine.yml" ] || die "no hosts/$machine.yml"

exec ansible-playbook site.yml -e "machine=$machine" "$@"
