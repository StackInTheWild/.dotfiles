#!/bin/bash
# Runs the playbook twice on a clean Arch container; the second run must change nothing.
# Not covered: graphics, wallpapers, and the big package-only pieces (their names are checked separately).
set -uo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd); name=dotfiles-test-$$; pass=test-pw
trap 'docker rm -f "$name" >/dev/null' EXIT
docker run -d --name "$name" --cgroupns=private --security-opt writable-cgroups=true --tmpfs /run --tmpfs /tmp:exec \
    -v "$repo:/src:ro" -v /var/cache/pacman/pkg:/hostcache:ro archlinux:base-devel /usr/lib/systemd/systemd >/dev/null || exit 1
root() { docker exec "$name" bash -c "$1"; }
user() { docker exec -u tester -w /home/tester -e HOME=/home/tester -e USER=tester "$name" bash -c "$1"; }
root "set -e
  sed -i '/^\[options\]/a CacheDir = /var/cache/pacman/pkg/\nCacheDir = /hostcache/' /etc/pacman.conf
  sed -i '/^NoExtract/d' /etc/pacman.conf
  pacman -Syu --noconfirm --needed git ansible >/dev/null 2>&1
  useradd -m tester; echo 'tester:$pass' | chpasswd
  echo 'tester ALL=(ALL) ALL' > /etc/sudoers.d/tester
  install -d -o tester -g tester /home/tester/Repositories
  cp -r /src /home/tester/Repositories/.dotfiles; rm -f /home/tester/Repositories/.dotfiles/.git /home/tester/Repositories/.dotfiles/hypr/machine.lua
  chown -R tester: /home/tester/Repositories; echo '# old file' > /home/tester/.zshrc; chown tester: /home/tester/.zshrc" || exit 1
play() { user "~/Repositories/.dotfiles/bootstrap.sh generic -e ansible_become_password=$pass -e '{\"pieces\":[\"base\",\"desktop\",\"laptop\",\"gaming\",\"apps\"],\"gpu\":\"intel\",\"desktop_wallpapers\":false,\"apps_packages\":[\"cups\"],\"apps_aur_packages\":[\"python-screeninfo\"]}' $*" 2>&1; }
fail=0; check() { if "${@:2}" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
echo "== preview"; play --check > ${LOGS:-/tmp}/dt-check.$$; tail -2 ${LOGS:-/tmp}/dt-check.$$
check "preview reaches the end" grep -q "failed=0" ${LOGS:-/tmp}/dt-check.$$
check "preview leaves the old .zshrc" user 'grep -q "old file" ~/.zshrc && [ ! -L ~/.zshrc ]'
echo "== first run"; play | tee ${LOGS:-/tmp}/dt-1.$$ | grep -E '^(fatal|failed|PLAY RECAP|localhost)|"msg"|msg:' ; check "first run" grep -q 'failed=0' ${LOGS:-/tmp}/dt-1.$$
echo "== second run"; play > ${LOGS:-/tmp}/dt-2.$$; tail -2 ${LOGS:-/tmp}/dt-2.$$
check "second run changes nothing" grep -qE 'changed=0 .*failed=0' ${LOGS:-/tmp}/dt-2.$$
grep -B12 '^changed' ${LOGS:-/tmp}/dt-2.$$ | grep -E '^(TASK|changed)'
check "old .zshrc was backed up" user 'grep -q "old file" ~/.zshrc.bak-*'
check "links work" user 'for f in .zshrc .tmux.conf .config/{hypr/hyprland.lua,hypr/machine.lua,waybar/config.jsonc,ghostty/config.ghostty,nvim/init.lua}; do [ -e ~/$f ] || exit 1; done'
check "AUR package installed" root 'pacman -Q python-screeninfo yay-bin'
check "services enabled" root 'systemctl is-enabled gdm NetworkManager firewalld bluetooth'
check "SSH closed in firewall" root '! firewall-offline-cmd --zone=public --query-service=ssh'
check "login shell is zsh" root 'getent passwd tester | grep -q zsh$'
check "Hyprland accepts the config" user 'XDG_RUNTIME_DIR=/tmp Hyprland --verify-config -c ~/.config/hypr/hyprland.lua | grep -q "config ok"'
check "password is not in the output" bash -c "! grep -q '$pass' ${LOGS:-/tmp}/dt-*.$$"
echo "logs: ${LOGS:-/tmp}/dt-*.$$"; exit $fail
