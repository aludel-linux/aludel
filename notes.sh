#!/bin/bash
# What the release of a disc says, read from what was built: distro/notes.sh WORKDIR > NOTES.md
# ALM_MACHINE (the computer that built it), ALM_LENDER (where the first compiler came from) and ALM_RUN (an address) are said when
# they are given; HEAD_NAME=COMMIT stands for a part that does not lie here as a git repository.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); W=$(cd "${1:?WORKDIR}" && pwd); V=$W/root/var/db/pkg; ours=https://github.com/aludel-linux
[[ -d $V ]] || { echo "there is no system in $W/root" >&2; exit 2; }
ver() { # CATEGORY/NAME: its version, the newest when there are several
	local d v; d=$(printf '%s\n' "$V/$1"-[0-9]* | sort -V | tail -1); [[ -d $d ]] || { echo "notes.sh: $1 is not in the system" >&2; return 1; }
	v=${d#"$V/$1-"}; echo "${v%-r[0-9]*}"
}
part() { # NAME DIRECTORY: a link to the commit it was at
	local h=HEAD_$1; h=${!h-}; [[ $h ]] || h=$(git -C "$2" rev-parse HEAD); echo "[$1 ${h::7}]($ours/$1/commit/$h)"
}
all=$(ls -d "$V"/*/*/ | wc -l)
ready=$(grep -ls -- '-mtune=generic' "$V"/*/*/CFLAGS | wc -l) # the flags of Gentoo's binary packages; ours have none of that
flags=$(sed -n 's/^COMMON_FLAGS="\(.*\)"/\1/p' "$here/system.conf")
recipes=$(date -u -d "$(cat "$W/repos/gentoo/metadata/timestamp.chk")" +%Y-%m-%d)
row() { echo "| $1 | $2 |"; }
cat <<E
An installation disc for x86-64 computers with UEFI (Secure Boot off). It is a place to build in, not a finished system: it starts to a root shell without a password, and from there \`aludel-install\`, a menu, or \`less install.txt\`, the same by hand, makes the new system from nothing. A network is needed; packages come from there or are compiled on the spot. No desktop is on the disc, the installer offers them.

Experimental. The installer can erase whole disks. Read the [manual]($ours/alembique/blob/main/docs/manual.pdf) first.

### How it was built

| | |
|---|---|
E
row "Sources" "$(part aludel "$here"), $(part alembique "$here/.."), $(part overlay "$here/overlay"), $(part dybbuk "${ALM_DYBBUK:-$here/../../dybbuk}")"
row "Recipes" "Gentoo's repository of $recipes, signature checked, and our overlay; profile \`$(sed -n 's/^profile //p' "$here/system.conf")\`, \`~amd64\`"
[[ ! ${ALM_MACHINE-} ]] || row "Built on" "$ALM_MACHINE${ALM_RUN:+, [log of the run]($ALM_RUN)}"
[[ ! ${ALM_LENDER-} ]] || row "First compiler" "$ALM_LENDER, for alembique and the first part of the system; the system finished itself with its own"
row "Compiler" "GCC $(ver sys-devel/gcc), \`$flags\`"
row "Packages" "$all in the system: $ready are Gentoo's own binary packages, signature checked, the other $((all - ready)) were made from their recipes with \`alm\`"
cat <<E

### What is on it

| | |
|---|---|
E
row "Kernel" "Linux $(ver sys-kernel/gentoo-kernel-bin) (\`gentoo-kernel-bin\`)"
row "Start and services" "s6 $(ver sys-apps/s6) as process 1, OpenRC $(ver sys-apps/openrc), GRUB $(ver sys-boot/grub) for the disc itself"
row "Package manager" "alembique $(ver sys-apps/alembique)"
row "Base" "glibc $(ver sys-libs/glibc), Bash $(ver app-shells/bash), coreutils $(ver sys-apps/coreutils), util-linux $(ver sys-apps/util-linux), OpenSSL $(ver dev-libs/openssl)"
row "For building" "GCC $(ver sys-devel/gcc), binutils $(ver sys-devel/binutils), CMake $(ver dev-build/cmake), Meson $(ver dev-build/meson), Ninja $(ver dev-build/ninja), Python $(ver dev-lang/python), Perl $(ver dev-lang/perl), git $(ver dev-vcs/git)"
row "File systems" "btrfs-progs $(ver sys-fs/btrfs-progs), e2fsprogs $(ver sys-fs/e2fsprogs), xfsprogs $(ver sys-fs/xfsprogs), dosfstools $(ver sys-fs/dosfstools)"
row "Network" "dhcpcd $(ver net-misc/dhcpcd), iwd $(ver net-wireless/iwd), OpenSSH $(ver net-misc/openssh), curl $(ver net-misc/curl)"
cat <<E

The recipes of our overlay and the sources of alembique and DYBBUK are on the disc, too, for when GitHub cannot be reached; otherwise the installer takes the present ones.

### Checking the file

\`sha256sum -c aludel.iso.sha256\`, both files in the same directory. For a USB stick: \`dd if=aludel.iso of=/dev/sdX bs=4M oflag=sync\`, which erases the stick.
E
