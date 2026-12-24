# QEMU in a container, so nothing has to be installed on the laptop
FROM archlinux:base-devel
RUN pacman -Syu --noconfirm --needed qemu-system-x86 qemu-img qemu-ui-egl-headless qemu-hw-display-virtio-vga qemu-hw-display-virtio-vga-gl qemu-hw-display-virtio-gpu qemu-hw-display-virtio-gpu-gl qemu-hw-display-virtio-gpu-pci qemu-hw-display-virtio-gpu-pci-gl openssh socat mesa && pacman -Scc --noconfirm
