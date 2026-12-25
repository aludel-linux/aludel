#!/bin/bash
# Makes the system in WORKDIR/root from nothing. Runs inside the container, whose Gentoo lends the compiler:
#   ALM_NET=1 container/run.sh -w WORKDIR /src/distro/bootstrap.sh [disc|desktop]
# disc: with the tools of the installation disc; desktop: with ZORIA. Packages come from WORKDIR/pkg, from Gentoo's binary host
# with the signatures checked, or are built. Then: ALM_SHARE=$PWD/distro distro/enter.sh WORKDIR bash /share/finish.sh
set -eu
[[ -f /src/container/init.sh && -d /work ]] || { echo "only for the container" >&2; exit 2; }
install -Dm755 "${ALM_BUILD:-/src/build}/alembique" /usr/local/bin/alm; export ALM=/usr/local/bin/alm # a copy: the project may be built meanwhile
mkdir -p /work/{pkg,distfiles,root}
more=${1:+/src/distro/$1.conf}; [[ ${1-} != desktop ]] || more=/src/distro/desktops/zoria.conf
cat /src/distro/system.conf ${more:+"$more"} > /work/system.conf
# The disc needs no boot menu of a disk, and that one would be built from source.
[[ ${1-} != disc ]] || sed -i '/^sys-boot.dybbuk /d' /work/system.conf
rm -rf /etc/portage.lent /etc/alembique; mv /etc/portage /etc/portage.lent; mkdir -p /etc/portage /etc/alembique
[[ ! -d /etc/portage.lent/gnupg ]] || cp -a /etc/portage.lent/gnupg /etc/portage/ # keys for binary packages; else getuto makes them
rm -rf /work/overlay; cp -r /src/distro/overlay /work/overlay; rm -rf /work/overlay/.git
# The lender has sysvinit, which s6-linux-init cannot stand beside; finish.sh brings s6.
sed 's,^repo alembique .*,repo alembique /work/overlay priority=10,; /^repo \(guru\|arbor\)/d; /^sys-apps.openrc +s6/d' /work/system.conf > /etc/alembique/system.conf
printf 'PKGDIR="/work/pkg"\nDISTDIR="/work/distfiles"\nPORTAGE_TMPDIR="/work/tmp"\n' > /etc/portage/make.conf
ln -sfn /var/db/repos/gentoo/profiles/default/linux/amd64/23.0 /etc/portage/make.profile
# Its own source, as the ebuild wants it, and no package of an earlier one.
rm -rf /work/pkg/sys-apps/alembique
tar -C /src --exclude=./build --exclude=./distro --exclude=./container --exclude=./patches --exclude=./.git -cJf /work/distfiles/alembique-0.3.tar.xz --transform 's,^\.,alembique-0.3,' .
"$ALM" system apply --settings --yes > /work/settings.log 2>&1 || { tail -20 /work/settings.log; exit 1; }
printf 'MAKEOPTS="-j%s"\nFEATURES="${FEATURES} buildpkg -news"\n' "${ALM_JOBS:-6}" >> /etc/portage/make.conf
exec bash /src/distro/new-root.sh /work/root /work/system.conf /work/overlay
