#!/bin/bash
# Tests the playbook in a virtual machine that starts as a basic Arch install. Needs Docker and /dev/kvm.
#   vm.sh build      make the images and the clean disk (once, or to refresh it)
#   vm.sh test       clean disk, preview, run twice, check the result, then the firewall failure case
#   vm.sh test-macbook   the macbook piece, in a VM that says it is that Mac
#   vm.sh start|stop|ssh [command]|shot file.png
# Everything lives in ~/.cache/dotfiles-vm; delete that folder and the two dotfiles-vm images to clean up.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); repo=$(cd "$here/../.." && pwd); vm=$HOME/.cache/dotfiles-vm; name=dotfiles-vm-run
mkdir -p "$vm"; cd "$vm" || exit 1

vssh() { ssh -i key -p 2222 -o BatchMode=yes -o ConnectTimeout=3 -o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null arch@127.0.0.1 "$@"; }
root() { vssh "echo arch | sudo -S -k -p '' bash -c $(printf %q "$1")"; }
stop() {   # shut down properly, or the VM loses its latest writes
    if docker ps -q -f "name=$name" | grep -q .; then
        echo '{"execute":"system_powerdown"}' | qmp >/dev/null 2>&1; root 'systemctl poweroff -i' >/dev/null 2>&1
        timeout 20 docker wait "$name" >/dev/null 2>&1
    fi
    docker rm -f "$name" >/dev/null 2>&1
}
start() {
    stop
    [ "$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)" -ge 2600 ] || { echo "less than 2.6 GB of memory free; close something first"; return 1; }
    docker run -d --name "$name" --device /dev/kvm --user "$(id -u):$(id -g)" --group-add "$(stat -c %g /dev/kvm)" -e HOME=/tmp \
        -v "$vm:/vm" -v /var/cache/pacman/pkg:/hostcache:ro -p 127.0.0.1:2222:2222 -w /vm dotfiles-vm-qemu \
        qemu-system-x86_64 -enable-kvm -cpu host -smp 3 -m 2048 -kernel vmlinuz -initrd initrd -append "root=/dev/vda rw quiet" \
        -drive file=disk.raw,format=raw,if=virtio,discard=unmap \
        -virtfs local,path=/hostcache,mount_tag=cache,security_model=none,readonly=on \
        -nic user,model=virtio-net-pci,hostfwd=tcp::2222-:22 -device virtio-vga,xres=1920,yres=1080 \
        -device virtio-tablet-pci -device virtio-keyboard-pci -audiodev none,id=a -device intel-hda -device hda-duplex,audiodev=a \
        ${VM_MODEL:+-smbios "type=1,product=${VM_MODEL/,/,,}"} -display none -qmp unix:/vm/qmp,server,nowait >/dev/null || return 1
    for _ in $(seq 40); do timeout 4 bash -c "$(declare -f vssh); vssh true" 2>/dev/null && return 0; sleep 1; done
    echo "the VM did not come up"; docker logs "$name" 2>&1 | tail -5; return 1
}
qmp() { docker exec -i "$name" bash -c '(echo "{\"execute\":\"qmp_capabilities\"}"; cat; sleep 1) | socat - unix:/vm/qmp'; }
shot() { echo '{"execute":"screendump","arguments":{"filename":"/vm/s.ppm"}}' | qmp >/dev/null; magick s.ppm "$1"; rm -f s.ppm; }

build() {
    set -e; stop || true
    [ -f key ] || ssh-keygen -q -t ed25519 -N '' -f key
    docker build -q -t dotfiles-vm-qemu - < "$here/vm/qemu.Dockerfile"
    mkdir -p base; cp key.pub "$here/vm/base.Dockerfile" base/
    docker build -q -t dotfiles-vm-base -f base/base.Dockerfile base
    c=$(docker create dotfiles-vm-base); trap 'docker rm "$c" >/dev/null' EXIT
    docker export "$c" | docker run --rm -i -v "$vm:/vm" archlinux:base-devel bash -ec "
        mkdir /r; tar -C /r -xp; rm -f /r/.dockerenv; : > /r/etc/machine-id; echo dotfiles-vm > /r/etc/hostname
        echo 'nameserver 10.0.2.3' > /r/etc/resolv.conf; echo '/dev/vda / ext4 rw 0 1' > /r/etc/fstab
        cp /r/usr/lib/modules/*/vmlinuz /vm/vmlinuz; cp /r/boot/initramfs-linux.img /vm/initrd
        rm -f /vm/clean.raw; mkfs.ext4 -q -d /r /vm/clean.raw 30G
        chown $(id -u):$(id -g) /vm/clean.raw /vm/vmlinuz /vm/initrd; chmod 644 /vm/initrd"
}
prepare() {   # clean disk, booted, with the dotfiles copied in
    stop; cp --reflink=auto --sparse=always clean.raw disk.raw && start || return 1
    root "mkdir -p /hostcache; mount -t 9p -o ro,trans=virtio cache /hostcache
          sed -i '/^\[options\]/a CacheDir = /var/cache/pacman/pkg/\nCacheDir = /hostcache/' /etc/pacman.conf" 2>/dev/null
    copy; vssh "echo '# old file' > ~/.zshrc"
}
copy() { vssh 'rm -rf ~/Repositories/.dotfiles; mkdir -p ~/Repositories/.dotfiles'; tar -C "$repo" --exclude=./.git --exclude=./hypr/machine.lua -c . | vssh 'tar -C ~/Repositories/.dotfiles -x'; }
# Runs in the background inside the VM, so a dropped connection does not stop it
machine=generic
play() { vssh "cd ~ && setsid -w ~/Repositories/.dotfiles/bootstrap.sh $machine -e ansible_become_password=arch -e '{\"desktop_wallpapers\":false}' $(printf '%q ' "$@")" 2>&1; }

fail=0; log=$vm/log; mkdir -p "$log"
check() { if "${@:2}" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }

test_macbook() {
    only='{"pieces":["macbook"]}'; machine=macbook
    root 'pacman -Syu --noconfirm --needed git ansible grub; mkdir -p /boot/grub; cp /etc/default/grub /root/grub.before' > "$log/m0" 2>&1
    play -e "$only" > "$log/m1"; check "refuses on other hardware" grep -q 'only for MacBookPro14,1' "$log/m1"
    check "refusing changed nothing" grep -q 'changed=0' "$log/m1"
    stop; VM_MODEL=MacBookPro14,1 start || return 1
    play -e "$only" --check > "$log/m2"; check "preview reaches the end" grep -q failed=0 "$log/m2"
    play -e "$only" > "$log/m3"; check "first run" grep -q failed=0 "$log/m3"; grep -A14 '^fatal' "$log/m3"
    play -e "$only" > "$log/m4"; check "second run changes nothing" grep -qE 'changed=0 .*failed=0' "$log/m4"
    check "sound driver built for both kernels" vssh '[ "$(dkms status snd_hda_macbookpro | grep -c ": installed")" = 2 ]'
    check "it replaces the standard driver" vssh 'modinfo -k "$(ls /usr/lib/modules | grep lts)" -n snd-hda-codec-cs8409 | grep -q updates'
    check "each boot option is there once" vssh 'for o in mem_sleep_default=s2idle nvme_core.default_ps_max_latency_us=0 i915.enable_psr=0; do [ "$(grep ^GRUB_CMDLINE_LINUX_DEFAULT /etc/default/grub | grep -o -- "$o" | wc -l)" = 1 ] || exit 1; done'
    check "other boot settings kept" root 'diff <(grep -v ^GRUB_CMDLINE_LINUX_DEFAULT /root/grub.before) <(grep -v ^GRUB_CMDLINE_LINUX_DEFAULT /etc/default/grub) && grep -q "loglevel=3 quiet" /etc/default/grub'
    check "boot menu has them" root 'grep -q "i915.enable_psr=0" /boot/grub/grub.cfg'
    root 'sed -i s/i915.enable_psr=0// /boot/grub/grub.cfg'; play -e "$only" > "$log/m5"
    check "an outdated boot menu is written again" root 'grep -q "i915.enable_psr=0" /boot/grub/grub.cfg'
    check "Wi-Fi fix is on" vssh 'systemctl is-enabled wifi-recover && [ -x /usr/local/bin/wifi-recover ]'
    check "sleeping is off" vssh '! systemctl suspend 2>/dev/null && [ "$(systemctl is-enabled sleep.target)" = masked ]'
    check "LTS kernel is kept" vssh 'pacman -Qqe linux-lts'
    echo "logs: $log"; return $fail
}
run_tests() {
    pieces='{"pieces":["base","desktop","laptop","gaming","apps"],"apps_packages":["cups"],"apps_aur_packages":["python-screeninfo"]}'
    root 'mkdir -p /etc/sudoers.d; echo "Defaults lecture=never" > /etc/sudoers.d/lecture; pacman -Syu --noconfirm --needed git ansible' > "$log/0" 2>&1
    play -e "$pieces" --check > "$log/check"; check "preview reaches the end" grep -q failed=0 "$log/check"
    check "preview leaves the old .zshrc" vssh 'grep -q "old file" ~/.zshrc && [ ! -L ~/.zshrc ]'
    play -e "$pieces" > "$log/1"; check "first run" grep -q failed=0 "$log/1"; grep -A12 '^fatal' "$log/1"
    play -e "$pieces" > "$log/2"; check "second run changes nothing" grep -qE 'changed=0 .*failed=0' "$log/2"; grep -B9 '^changed' "$log/2" | grep -E '^(TASK|changed)'
    check "old .zshrc was backed up" vssh 'grep -q "old file" ~/.zshrc.bak-*'
    check "links work" vssh 'for f in .zshrc .tmux.conf .config/hypr/hyprland.lua .config/hypr/machine.lua .config/waybar/config.jsonc .config/ghostty/config.ghostty .config/nvim/init.lua; do [ -e ~/$f ] || exit 1; done'
    check "AUR package installed" vssh 'pacman -Q python-screeninfo yay-bin'
    check "build left no cached sudo login" vssh '! sudo -n true'
    check "services enabled" vssh 'systemctl is-enabled gdm NetworkManager firewalld bluetooth'
    check "firewall is running" root 'firewall-cmd --state'
    check "SSH stays open where an SSH server is used" root 'firewall-cmd --zone=public --query-service=ssh'
    check "login shell is zsh" vssh 'getent passwd arch | grep -q zsh$'
    check "no failed services" vssh '[ -z "$(systemctl --failed --no-legend)" ]'
    # Automatic login only skips the password; which session starts is up to the playbook
    root 'printf "[daemon]\nAutomaticLoginEnable=True\nAutomaticLogin=arch\n" > /etc/gdm/custom.conf'
    stop; start || return 1; sleep 25; shot "$log/desktop.png"
    check "boots into Hyprland" vssh 'pgrep -x Hyprland && systemctl --user is-active waybar hypridle hyprpaper volume-osd'
    check "Hyprland reports no config errors" vssh 'export HYPRLAND_INSTANCE_SIGNATURE=$(ls -t /run/user/1000/hypr | head -1); [ -z "$(hyprctl configerrors | tr -d "[:space:]")" ]'
    check "firewall still running after a restart" root 'firewall-cmd --state'
    root 'systemctl stop gdm'
    root 'systemctl disable --now firewalld; systemctl mask firewalld; pacman -S --noconfirm ufw; ufw allow ssh; ufw --force enable; systemctl enable --now ufw' > "$log/ufw" 2>&1
    play -e '{"pieces":["base"],"base_upgrade":false}' > "$log/3"
    check "broken firewalld: stops and says why" grep -q 'ufw is on again' "$log/3"
    check "broken firewalld: ufw is on again" root 'systemctl is-enabled ufw && ufw status | grep -q "Status: active"'
    root 'systemctl disable --now ufw; ufw --force disable; systemctl unmask firewalld; systemctl enable --now firewalld' >/dev/null 2>&1
    echo "logs: $log"; return $fail
}
case ${1:-} in
    build) build ;; test) prepare && run_tests ;; test-macbook) prepare && test_macbook ;; start) start ;; stop) stop ;; copy) copy ;;
    prepare) prepare ;; ssh) shift; vssh "$@" ;; shot) shot "$2" ;; qmp) qmp ;;
    *) sed -n '2,7s/^# \?//p' "$0"; exit 2 ;;
esac
