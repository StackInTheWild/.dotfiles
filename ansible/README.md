# Rebuilding a machine

On a basic Arch install with a normal user that can use sudo:

    curl -fsSLO https://raw.githubusercontent.com/davidlacasse/.dotfiles/main/bootstrap.sh
    bash bootstrap.sh

It asks which machine this is and for your sudo password. Running it again is safe.

- **Preview:** `./bootstrap.sh macbook --check --diff`. On a new machine, steps that need a package that isn't there yet show ignored errors.
- **One piece only:** `./bootstrap.sh macbook -e '{"pieces":["desktop"]}'`
- **The `macbook` piece** (sound driver, Wi-Fi fix, boot options, no sleeping) refuses to run on any other model.
- **Add a machine:** copy `hosts/generic.yml`, and `../hypr/machines/generic.lua` if it needs its own screen scale.
- **Test:** `tests/vm.sh build`, then `tests/vm.sh test` and `tests/vm.sh test-macbook` (needs Docker).

Existing config files are renamed to `*.bak-<date>` before being linked. Packages are never removed.
The first step is a full system update; skip it with `-e '{"base_upgrade":false}'`.

Not restored: passwords, SSH keys, Wi-Fi networks, Git name and email, documents. Back those up yourself.
