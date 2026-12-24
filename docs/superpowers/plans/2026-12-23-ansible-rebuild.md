# Ansible rebuild: plan

Spec: `../specs/2026-12-23-ansible-rebuild-design.md`. Each step ends with `ansible/tests/container.sh` passing.

- [ ] **1. Shared roles:** `site.yml`, `hosts/`, roles base/desktop/laptop/gnome/dev/latex/gaming/apps, `bootstrap.sh`.
      Done when the container test passes and every package name resolves with `pacman -Si`.
- [ ] **2. Virtual machine:** basic Arch install, run bootstrap, log in to Hyprland.
- [ ] **3. macbook role:** assert `product_name == MacBookPro14,1`; sound driver (DKMS, PR #242), `wifi-recover`, GRUB options, masked suspend.
      Done when `--check --diff` on the laptop shows no unexpected change.
- [ ] **4. nvidia role:** driver by card generation, 32-bit libraries, headers, DRM modeset, Hyprland variables. Needs each machine's `lspci`.
- [ ] **5. Switch the laptop over:** merge, preview, run, remove `install.sh` and `install-hyprland-arch.sh`.
- [ ] **6. Installer USB:** archiso profile, encrypted btrfs, machine picker, disk confirmation. Own design first.
