# A basic Arch install: kernel, sudo user, network, SSH. Nothing from the dotfiles.
FROM archlinux:base-devel
RUN sed -i '/^NoExtract/d' /etc/pacman.conf && pacman -Syu --noconfirm --needed base linux mkinitcpio sudo networkmanager openssh nano \
 && sed -i 's/ autodetect//' /etc/mkinitcpio.conf && mkinitcpio -P \
 && useradd -m -G wheel arch && echo arch:arch | chpasswd && echo '%wheel ALL=(ALL) ALL' > /etc/sudoers.d/wheel \
 && systemctl enable NetworkManager sshd && ln -sf /usr/share/zoneinfo/UTC /etc/localtime && echo 'LANG=C.UTF-8' > /etc/locale.conf \
 && pacman -Scc --noconfirm
COPY key.pub /home/arch/.ssh/authorized_keys
RUN chown -R arch: /home/arch/.ssh && chmod 700 /home/arch/.ssh && chmod 600 /home/arch/.ssh/authorized_keys
