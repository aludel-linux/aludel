#!/bin/bash
# The rest of the installation, done by the new system itself:
#   ALM_SHARE=$PWD/distro distro/enter.sh WORKDIR bash /share/finish.sh
# Programs that packages run while they are installed (IDEPEND) were the lender's until now.
set -eu
. /etc/profile
[[ -f /etc/portage/gnupg/pubring.kbx ]] || getuto # the keys for Gentoo's binary packages
[[ -f /var/db/repos/gentoo/profiles/repo_name ]] || alm webrsync # unless it was lent, or fetched by the installer
[[ -s /etc/shadow ]] || { pwconv; grpconv; }
[[ -e /usr/lib/locale/locale-archive ]] || { mkdir -p /usr/lib/locale; localedef -i C -f UTF-8 C.UTF-8; } # some builds need it
export EMERGE_DEFAULT_OPTS="${EMERGE_DEFAULT_OPTS:---jobs 4}"
alm system apply --update --yes # writes the settings, fetches repositories, and goes from stable to testing versions
env-update
. /etc/profile
emerge @preserved-rebuild # what still uses a library that has a newer version now
grep -q '^[^#]' /etc/locale.gen 2>/dev/null || echo 'C.UTF-8 UTF-8' >> /etc/locale.gen
locale-gen
[[ -e /etc/env.d/02locale ]] || echo 'LANG="C.UTF-8"' > /etc/env.d/02locale
env-update
tmpfiles --create 2>/dev/null || true
if [[ -f /etc/default/grub ]]; then
	# This is not Gentoo, and must not look like it. The entries of the firmware only push the snapshots out of sight.
	sed -i -e '/^GRUB_THEME=/d' -e 's/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR="Aludel"/' /etc/default/grub
	grep -q '^GRUB_DISTRIBUTOR=' /etc/default/grub || echo 'GRUB_DISTRIBUTOR="Aludel"' >> /etc/default/grub
	grep -q '^GRUB_DISABLE_BOOTNEXT=' /etc/default/grub || echo 'GRUB_DISABLE_BOOTNEXT=true' >> /etc/default/grub
fi
