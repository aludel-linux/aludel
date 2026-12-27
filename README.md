# Aludel

Aludel is an experimental Linux with `alm` as its only package manager: glibc, testing versions of everything, OpenRC for the
services, s6 as process 1. One file describes it: `system.conf`; `desktops/` has a desktop in each file, ZORIA on Wayfire first, and
`disc.conf` what the installation disc needs.

**The disc is a place to build in, not a finished system.** It has a compiler, `alm`, the descriptions and the installer, and
starts to a shell. From there either `aludel-install`, a menu in the way of FreeBSD's, or by hand with `less install.txt`.

- **Where to**: a whole disk, two partitions, what is mounted already, or beside other systems: when their btrfs is found, Aludel
  gets subvolumes of its own there (`@NAME`, `@NAME-home`, `@NAME-snapshots`) and an entry of its own in the firmware. Nothing of theirs is changed;
  a hibernated system stops it
- **Recommended**: btrfs, DYBBUK as the boot menu, s6 with OpenRC, the repository of Gentoo. DYBBUK needs btrfs; with ext4 or
  xfs there are Limine and GRUB, and no snapshots
- **Limine** reads no btrfs, so `limine-menu` copies the two newest kernels to the EFI partition whenever one is installed
- **Desktops**: ZORIA, KDE Plasma, GNOME, Cinnamon, Budgie, XFCE, MATE, LXQt, or none. Each is a file in
  `/etc/alembique/desktops`, so it can be changed later with one line and `alm system apply`
- **The base** has the clock (chrony), the log (sysklogd, logrotate), cronie, sudo, and nftables without rules and not started, as
  in Gentoo. Once a week the recipes in `/var/db/repos` are refreshed; nothing is installed by that

Then `alm` makes the system from nothing: packages from the network where they fit, the rest compiled. Nothing of the disc is
copied. The answers end up in `/etc/alembique/system.conf` of the new system, which describes it from then on. Without the
menu: `aludel-install.sh ANSWERS`; its first lines say what can be answered.

![A pelican feeding its young with its own blood, as pixel art after an old woodcut](woodcut.png)

The sign is the pelican of the old books, which feeds its young with its own blood, as one system here builds the next.
`fastfetch` shows the bird alone.

## Making the disc

The parts lie inside of each other, and the scripts are called from the outermost, `alembique`:

    git clone https://github.com/aludel-linux/alembique.git && git clone https://github.com/aludel-linux/dybbuk.git && cd alembique
    git clone https://github.com/aludel-linux/aludel.git distro
    git clone https://github.com/aludel-linux/overlay.git distro/overlay
    git clone https://github.com/aludel-linux/musl-patches.git patches/musl

    ALM_NET=1 container/run.sh -w DIR /src/distro/bootstrap.sh disc      # the first root, with the lender's compiler
    ALM_SHARE=$PWD/distro distro/enter.sh DIR bash /share/finish.sh      # the rest, done by the new system itself
    distro/iso.sh DIR                                                    # DIR/aludel.iso
    distro/boot-iso.sh DIR                                               # try it in a virtual machine

- `distro/ci.sh LENDER DIR` does all of that, the unit tests included, on a computer without a Gentoo: any root with a compiler
  can be the lender, an unpacked stage3 or an earlier Aludel. Finished packages stay in `DIR/pkg` for the next run
  (2026-12-25: an earlier Aludel as the lender made the next one and its disc, with nothing of Gentoo's installation at hand)
- From the small system to the desktop: take the `#` away before `include desktops/zoria.conf` in `/etc/alembique/system.conf`, look at
  `alm system diff`, then `alm system apply`
- `new-root.sh` is what the container and the installer have in common: a description and an empty directory become a system
- `bootstrap.sh desktop`, `image.sh` and `boot.sh` make a disk image with ZORIA without the installer, for trying things out
- [overlay](https://github.com/aludel-linux/overlay) has what makes it possible: `alembique`, `virtual/package-manager` that asks
  for it, `s6-openrc-init` (s6 as process 1, OpenRC behind it, one getty for each screen), `aludel-release`
  (`/etc/os-release`), ZORIA and its login
- **The system comes from our repositories.** The installer clones `overlay` from `github.com/aludel-linux`, and the recipes there
  fetch the releases of `alembique`, `dybbuk` and `musl-patches`, with their checksums. It writes the address into `system.conf`, so
  `alm --sync` brings later recipes. When GitHub does not give them all, the disc's own copies are taken, and the description
  names the directory. Such a system changes over like this: remove `/var/db/repos/alembique`, write
  `repo alembique https://github.com/aludel-linux/overlay.git priority=10`, then `alm --sync alembique`
- **Other coreutils than GNU's**: `sys-apps/other-coreutils` with one of the flags `bsd` (FreeBSD's, from Chimera Linux),
  `uutils` (Rust), `busybox`, `toybox`. In the description: `sys-apps/other-coreutils bsd`. It puts them in front for users, in
  sh, bash and fish. Root and everything that builds packages keep GNU's, which stay installed: ebuilds are written for them,
  as they are for bash. What the other set does not have stays GNU's, too. BSD's differ in more than the name: no
  `stat -c`, `date -d` or `cp --reflink`, so scripts of your own that use those need `/usr/bin/stat` and so on
- `emerge`, `ebuild`, `portageq`, `dispatch-conf` and the like are links to `alembique` there. Tools that import Portage's
  Python modules (`gentoolkit`) cannot be used
- UEFI only. The installer was tried in virtual machines; the system itself has run on one laptop since 2026-12-26 (NVIDIA and AMD
  graphics, KDE Plasma, 1211 packages), moved there from a Gentoo as the manual describes

The manual is [docs/manual.pdf](https://github.com/aludel-linux/alembique/blob/main/docs/manual.pdf) of alembique.

## Licence

GNU General Public License, version 2 only (`LICENSE`, `GPL-2.0-only`). ALEMBIQUE and DYBBUK are under the same, ZORIA under
MPL-2.0, and every package keeps the licence of its authors. The recipes of the AUR are translated on the user's computer; none
is shipped here.
