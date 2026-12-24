# Rebuild any of my Arch machines from the dotfiles

**Why:** reinstall this setup quickly, on the MacBook and on two other Arch PCs with NVIDIA cards.

**Goals:** one command on a basic Arch install; the same playbook updates existing machines; a second run changes nothing.
**Not goals:** a distribution with its own package repository; backing up documents or secrets.
**Must not happen:** Mac fixes on other hardware; lost config files; packages removed; secrets in this public repo.

**Approaches:** Ansible (chosen: re-runnable, preview mode, one file per machine); Bash only (simple, but every
"already done?" check is by hand); full custom distro (too much upkeep). Bash is still used for `bootstrap.sh` and the installer.

**Design:** `ansible/hosts/<machine>.yml` lists the pieces (roles) a machine gets: base, desktop, laptop, gnome, dev, latex,
gaming, apps, and later macbook and nvidia. `hypr/machines/<name>.lua` holds screen scale and similar values.
The macbook role refuses to run on other hardware. The nvidia role picks the driver by card generation
(`nvidia-open-dkms`, or `nvidia-580xx-dkms` from the AUR for GTX 900/10) and leaves a correct driver alone.

**Order:** 1. shared roles, tested on a clean system. 2. macbook role, previewed on the laptop. 3. nvidia role, once the cards are known.
4. installer USB (archiso) with disk encryption, asking for the machine and confirming the disk before erasing.

**Left out on purpose:** ufw, wine, PlayOnLinux, dunst, wofi, and the udev rule that let every program read all input devices.
