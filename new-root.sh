#!/bin/bash
# Makes a new system in the empty directory ROOT, from a description and nothing else:
#   new-root.sh ROOT SYSTEM.CONF OVERLAY
# The system it runs in lends its compiler, alm and its settings (alm system apply --settings), nothing of it ends up in the
# new one. Then, inside the new system: finish.sh. The container of bootstrap.sh and the installation disc both use this.
set -eu
R=${1:?ROOT} conf=${2:?SYSTEM.CONF} overlay=${3:?OVERLAY} alm=${ALM:-alm}
profile=$(awk '$1 == "profile" { print $2 }' "$conf" | tail -1)
# merged-usr, made by baselayout in a stage1 as well; it has to be there before anything else
[[ -L $R/bin ]] || {
	mkdir -p "$R"/usr/{bin,lib,lib64} "$R"/{dev,proc,sys,run,tmp,var/tmp,root,etc,mnt}
	for l in bin lib lib64; do ln -s "usr/$l" "$R/$l"; done
	ln -s bin "$R/usr/sbin"; ln -s usr/bin "$R/sbin"; chmod 1777 "$R"/{tmp,var/tmp}
}
mkdir -p "$R"/etc/{portage,alembique,dracut.conf.d} "$R/var/db/repos/alembique"
install -m 644 "$conf" "$R/etc/alembique/system.conf"
# Before podman makes them on its own, for root alone: then no user could look up a name.
for f in resolv.conf hosts; do [[ -e $R/etc/$f ]] || install -m 644 /dev/null "$R/etc/$f"; done
[[ $overlay -ef $R/var/db/repos/alembique ]] || cp -rT "$overlay" "$R/var/db/repos/alembique"
# The first system has to start on any computer, not only on this one.
printf 'hostonly="no"\nhostonly_cmdline="no"\nadd_drivers+=" btrfs ext4 xfs virtio_blk virtio_pci virtio_net virtio_scsi ahci nvme "\n' > "$R/etc/dracut.conf.d/any-computer.conf"
ln -sfn "../../var/db/repos/gentoo/profiles/$profile" "$R/etc/portage/make.profile"
"$alm" --root "$R" --oneshot --nodeps --noreplace --usepkg sys-apps/baselayout
[[ ! ${PLAN-} ]] || { "$alm" --root "$R" -p --oneshot --noreplace --usepkg @system; exit; }
"$alm" --root "$R" --oneshot --noreplace --usepkg --jobs "${ALM_JOBS:-4}" @system
