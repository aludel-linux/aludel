#!/bin/bash
# Makes Aludel on a disk, from nothing: this disc lends the compiler, the description says what there will be, and every package
# comes from the network or is built. Nothing of the disc is copied.
#   aludel-install                the menu that asks for all this and then runs this script
#   aludel-install.sh ANSWERS     ANSWERS: a file with lines like  disk=/dev/vda  (see below); the password comes from standard
#                                input, so that it is in no file and no list of processes
#   aludel-install.sh --look                 what is on the disks here, one thing a line, with tabs between; changes nothing
#   aludel-install.sh --describe ANSWERS     only shows the description it would make the system from
# Where to, one of these:
#   disk=/dev/sda                     the WHOLE disk; everything on it is lost
#                                     fs=btrfs, ext4 or xfs, here and with root=; only btrfs has snapshots
#   root=/dev/sda3 efi=/dev/sda1      two partitions; what is on the first is lost, the second stays as it is when it has a FAT
#   beside=/dev/sda2 efi=/dev/sda1    a btrfs that has other systems already: new subvolumes @NAME, @NAME-home and
#                                     @NAME-snapshots there, nothing else is touched; the EFI partition keeps the boot loaders it has
#   mounted=yes                       what is mounted at /mnt/aludel, with the EFI partition at /mnt/aludel/efi
# name=aludel user=anna timezone=Europe/Warsaw locale=pl_PL.UTF-8 keymap=pl   user may be empty: only root then
# boot=dybbuk (btrfs only), limine, grub or none     first=no leaves the order of the firmware: Aludel starts once, then what did
#    init=s6 or sysvinit, OpenRC looks after the services with both
# what=base (the system and its compiler) or a desktop: zoria kde gnome cinnamon budgie xfce mate lxqt     repos=guru,arbor besides Gentoo's     sshd=yes
# binhost=http://... another source of binary packages, taken without a signature
set -euo pipefail
declare -A a=([name]=aludel [user]= [timezone]=UTC [locale]=C.UTF-8 [keymap]=us [disk]= [root]= [efi]= [beside]= [mounted]= [first]=yes [fs]=btrfs [what]=base [boot]=dybbuk [init]=s6 [repos]= [sshd]= [binhost]=)
die() { echo "!!! $*" >&2; exit 1; }
step() { echo; echo ">>> $*"; }
look() {
	local live dev type fs size model part free efi m d os found systems=
	live=$(blkid -L ALUDEL || true); live=$([[ ! $live ]] || lsblk -dnro PKNAME,KNAME "$live" | tr '\n' ' ')
	m=$(mktemp -d)
	while read -r dev type size; do
		[[ $type == disk && $dev != /dev/zram* && $dev != /dev/fd* && " $live " != *" ${dev##*/} "* ]] || continue
		((size >= 16 << 30)) || continue
		printf 'disk\t%s\t%s\t%s\n' "$dev" "$size" "$(lsblk -dno MODEL "$dev" | sed 's/  */ /g; s/ $//')"
	done < <(lsblk -bnro PATH,TYPE,SIZE,RO | awk '$4 == 0 { print $1, $2, $3 }')
	while read -r dev type size; do
		[[ $type == part && " $live " != *" ${dev##*/} "* && " $live " != *" $(lsblk -dnro PKNAME "$dev") "* ]] || continue
		fs=$(blkid -p -s TYPE -o value "$dev" || true); part=$(lsblk -dnro PARTTYPE "$dev")
		if [[ $fs == vfat && $part == c12a7328-f81f-11d2-ba4b-00a0c93ec93b ]]; then
			systems=; ! mount -o ro "$dev" "$m" 2> /dev/null || { [[ ! -d $m/EFI/Microsoft ]] || systems=Windows; umount "$m"; }
			printf 'esp\t%s\t%s\t%s\n' "$dev" "$size" "$systems"; continue
		fi
		((size >= 16 << 30)) || continue
		printf 'part\t%s\t%s\t%s\t%s\n' "$dev" "$size" "$fs" "$(lsblk -dno LABEL "$dev")"
		[[ $fs == btrfs ]] || continue
		# Not even the journal is written: another system may only be asleep.
		mount -o ro,rescue=nologreplay,subvolid=5 "$dev" "$m" 2> /dev/null || continue
		systems= free=$(findmnt -bno AVAIL -M "$m")
		for os in "$m"/etc/os-release "$m"/*/etc/os-release "$m"/*/*/etc/os-release; do
			d=${os%/etc/os-release}; [[ ( -e $os || -L $os ) && ( -d $d/boot || -d $d/usr/lib/modules ) && $d != *snapshot* ]] || continue
			# Not through links: they could lead out of that system into this one.
			[[ $(readlink "$os") == *share/aludel/os-release && -f $d/usr/share/aludel/os-release ]] && os=$d/usr/share/aludel/os-release
			[[ ! -L $os ]] || os=$d/usr/lib/os-release; [[ -f $os && ! -L $os ]] || continue
			found=$(sed -n 's/^NAME=//p' "$os" | tr -d "\"'\t" | head -1); [[ $found && ", $systems, " != *", $found, "* ]] && systems+="${systems:+, }$found"
		done
		umount "$m"
		efi=$(lsblk -nro PATH,PARTTYPE "/dev/$(lsblk -dnro PKNAME "$dev")" | awk '$2 == "c12a7328-f81f-11d2-ba4b-00a0c93ec93b" { print $1; exit }')
		[[ $efi ]] || efi=$(lsblk -nro PATH,PARTTYPE | awk '$2 == "c12a7328-f81f-11d2-ba4b-00a0c93ec93b" { print $1; exit }')
		[[ ! $systems ]] || printf 'beside\t%s\t%s\t%s\t%s\n' "$dev" "$free" "$efi" "$systems"
	done < <(lsblk -bnro PATH,TYPE,SIZE,RO | awk '$4 == 0 { print $1, $2, $3 }')
	rmdir "$m"
}
[[ ${1-} != --look ]] || { set +e; look; exit 0; }
describe=; [[ ${1-} != --describe ]] || { describe=1; shift; }
[[ $describe || $EUID == 0 ]] || die "only root can do this"
[[ -f ${1-} ]] || die "aludel-install.sh [--describe] ANSWERS"
while IFS='=' read -r k v; do
	[[ $k && $k != \#* ]] || continue
	[[ -v a[$k] ]] || die "what is $k?"
	[[ $v =~ ^[A-Za-z0-9_./:+@,-]*$ ]] || die "$k has a character that does not belong there"
	a[$k]=$v
done < "$1"
[[ ! ${a[user]} || ${a[user]} =~ ^[a-z_][a-z0-9_-]*$ ]] || die "a user has small letters, digits, _ and -"
[[ ${a[user]} != root ]] || die "root is there anyway; choose another name, or none"
[[ ${a[boot]} =~ ^(dybbuk|limine|grub|none)$ ]] || die "boot is dybbuk, limine, grub or none"
[[ ${a[fs]} =~ ^(btrfs|ext4|xfs)$ ]] || die "fs is btrfs, ext4 or xfs"
[[ ${a[boot]} != dybbuk || ${a[fs]} == btrfs || ${a[mounted]}${a[beside]} ]] || die "DYBBUK starts systems on btrfs only; with ${a[fs]} take boot=limine or boot=grub"
[[ ${a[init]} =~ ^(s6|sysvinit)$ ]] || die "init is s6 or sysvinit"
[[ ${a[what]} =~ ^[a-z]+$ ]] || die "there is no ${a[what]}"
D=${ALUDEL_SHARE:-/usr/share/aludel}; [[ -f $D/system.conf && ( ${a[what]} == base || -f $D/desktops/${a[what]}.conf ) ]] || die "there is no ${a[what]} here"

description() {
	local gb j r edit=()
	case ${a[boot]} in
	grub) edit+=(-e 's/^sys-boot.dybbuk .*/grub -branding -themes      # the menu without the name and the picture of Gentoo/' -e 's/^args quiet$/&\ntimeout 2/') ;;
	limine) edit+=(-e 's/^sys-boot.dybbuk .*/sys-boot\/limine-bin         # the boot menu; limine-menu keeps the kernels on the EFI partition/') ;;
	none) edit+=(-e '/^sys-boot.dybbuk/d') ;;
	esac
	[[ ${a[init]} == s6 ]] || edit+=(-e '/^# s6 is process 1/d' -e 's/^sys-apps.s6-openrc-init //' -e '/^sys-apps.openrc +s6/d')
	sed "${edit[@]}" -e '$a\' "$D/system.conf"
	[[ ${a[what]} == base ]] && printf '\n# A desktop: take away the # and run "alm system apply". The others are in desktops/ as well.\n# include desktops/zoria.conf\n' || printf '\ninclude desktops/%s.conf\n' "${a[what]}"
	[[ ${a[fs]} != xfs ]] || printf '\n[packages]\nsys-fs/xfsprogs\n'
	[[ ${a[boot]} != grub || ! ${a[beside]}${a[root]} ]] || printf '\n[packages]\nsys-boot/os-prober           # the other systems in the menu of GRUB\n'
	printf '\n# ---- This computer ----\n[host]\nname %s\ntimezone %s\nlocale %s%s\nkeymap %s\n' "${a[name]}" "${a[timezone]}" "${a[locale]}" "$([[ ${a[locale]} == C.UTF-8 ]] || echo ' C.UTF-8')" "${a[keymap]}"
	[[ ! ${a[user]} ]] || printf '\n[users]\n%s wheel video input audio shell:/bin/bash\n' "${a[user]}"
	[[ ${a[sshd]} != yes ]] || printf '\n[packages]\nnet-misc/openssh\n\n[services]\ndefault sshd\n'
	# Compilers want a gigabyte each, some two; without that the kernel kills one, and the package fails.
	gb=$(( ($(sed -n 's/^MemTotal: *\([0-9]*\).*/\1/p' /proc/meminfo) + 524288) / 1048576 )); j=$(nproc)
	(( j > gb )) && j=$(( gb > 1 ? gb : 1 ))
	printf '\n[system]\nMAKEOPTS="-j%s" EMERGE_DEFAULT_OPTS="--jobs %s --load-average %s"\n' "$j" "$(( gb >= 24 ? 3 : gb >= 12 ? 2 : 1 ))" "$(nproc)"
	for r in ${a[repos]//,/ }; do
		case $r in
		guru) echo "repo guru" ;;
		arbor) echo "repo arbor https://gitlab.exherbo.org/exherbo/arbor.git" ;;
		*) echo "!!! there is no repository $r" >&2; return 1 ;;
		esac
	done
	[[ ! ${a[binhost]} ]] || printf 'binhost extra %s priority=10 verify-signature=false\n' "${a[binhost]}"
}
text=$(description) || exit 1
[[ ! $describe ]] || { printf '%s\n' "$text"; exit; }

IFS= read -r password || true
[[ $password ]] || die "a password is needed"
((${#password} < 200)) || die "the password is too long"

# ---- is this the right place, and the right disk? Nothing is written before all of it is clear.
[[ -d /sys/firmware/efi ]] || die "this computer started the old way (BIOS); Aludel needs UEFI"
T=/mnt/aludel ours=${ALUDEL_REPOS:-https://github.com/aludel-linux}
live=$(blkid -L ALUDEL || true); [[ $live ]] || die "the disc ALUDEL is not here"
writable() { # DEVICE TYPE
	[[ -b $1 && $(lsblk -dnro TYPE "$1") == "$2" ]] || die "$1 is no $2"
	[[ $(lsblk -dnro RO "$1") == 0 ]] || die "$1 cannot be written to"
	[[ $(readlink -f "$live") != "$1"* ]] || die "$1 is what this system started from"
	! lsblk -nro MOUNTPOINTS "$1" | grep -q . || die "something of $1 is mounted"
}
big() { (($(blockdev --getsize64 "$1") >= 16 << 30)) || die "$1 is too small, 16 GiB are needed"; }
fat() { [[ $(blkid -s TYPE -o value "$1") == vfat ]]; }
disk=${a[disk]} rootp=${a[root]} efip=${a[efi]} sub=@ home=@home snaps=@snapshots
if [[ -r /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c && ${a[boot]} != none ]]; then
	[[ $(od -An -tu1 -j4 -N1 /sys/firmware/efi/efivars/SecureBoot-*) != *1* ]] || die "Secure Boot is on, and nothing here is signed for it; switch it off in the firmware first"
fi
if [[ ${a[mounted]} == yes ]]; then
	[[ ! $disk$rootp$efip${a[beside]} ]] || die "either mounted=yes or something to divide, not both"
	mountpoint -q "$T" || die "nothing is mounted at $T"
	[[ -z $(ls -A "$T" | grep -vxE 'efi|home|boot|lost\+found|etc|\.snapshots') ]] || die "there is something in $T already"
	[[ ${a[boot]} == none || $(findmnt -no FSTYPE -M "$T/efi") == vfat ]] || die "the EFI partition has to be mounted at $T/efi"
	[[ ${a[boot]} != dybbuk || $(findmnt -no FSTYPE -M "$T") == btrfs ]] || die "DYBBUK starts systems on btrfs only"
	! mountpoint -q "$T/boot" || [[ ${a[boot]} != dybbuk ]] || die "DYBBUK wants the kernels on the file system of the system; leave $T/boot alone"
	goal="what is mounted at $T"
elif [[ ${a[beside]} ]]; then
	[[ ! $disk$rootp ]] || die "either beside= or disk= or root="
	rootp=${a[beside]} sub=@${a[name]} home=@${a[name]}-home snaps=@${a[name]}-snapshots
	writable "$rootp" part; writable "$efip" part
	[[ $(blkid -s TYPE -o value "$rootp") == btrfs ]] || die "$rootp has no btrfs"
	fat "$efip" || die "$efip is no EFI partition with a FAT"
	# What sleeps there remembers its files as they were; a change from outside would destroy them.
	! blkid | grep -q 'TYPE="swsuspend"' || die "a system here is hibernated; start it, shut it down, then come back"
	mkdir -p "$T"; mount -o ro,subvolid=5 "$rootp" "$T"; room=$(findmnt -bno AVAIL -M "$T"); there=
	for s in "$sub" "$home" "$snaps"; do [[ ! -e $T/$s ]] || there+=" $s"; done
	umount "$T"
	[[ ! $there ]] || die "$rootp has$there already; give the computer another name"
	((room >= 16 << 30)) || die "only $((room >> 30)) GiB are free on $rootp, 16 are needed"
	goal="the new part of $rootp"
elif [[ $rootp ]]; then
	[[ ! $disk ]] || die "either disk= or root=, not both"
	writable "$rootp" part; big "$rootp"; writable "$efip" part; [[ $rootp != "$efip" ]] || die "root and efi are the same"
	goal=$rootp
else
	writable "$disk" disk; big "$disk"; goal=$disk
fi

timeout 20 bash -c 'exec 3<> /dev/tcp/distfiles.gentoo.org/443' 2> /dev/null || die "there is no network; iwctl connects to a wireless one"

clean() {
	local r=$?; set +e; exec 3>&-
	mountpoint -q /var/db/repos && umount /var/db/repos
	for m in "$T"/{dev,proc,sys,run}; do mountpoint -q "$m" && umount -l "$m"; done
	[[ ${a[mounted]} == yes ]] || for m in "$T"/{efi,home,.snapshots} "$T"; do mountpoint -q "$m" && umount "$m"; done
	((r == 0)) || echo "!!! The installation did not finish. What went wrong is above; $goal holds nothing that could start." >&2
}
trap clean EXIT
mkdir -p "$T"

uuid() { blkid -s UUID -o value "$1"; }
if [[ ${a[mounted]} == yes ]]; then
	mkdir -p "$T"/{efi,home,etc}
	[[ -s $T/etc/fstab ]] || findmnt -Rnro TARGET,SOURCE,FSTYPE,OPTIONS "$T" | while read -r at from type opts; do
		at=${at#"$T"}; from=${from%%\[*}; opts=$(sed -E 's/(^|,)(rw|subvolid=[0-9]+|space_cache[^,]*|ssd|discard=async)(,|$)/,/g; s/(^|,)(rw|subvolid=[0-9]+|space_cache[^,]*|ssd)(,|$)/,/g; s/,+/,/g; s/^,|,$//g' <<< "$opts")
		printf 'UUID=%s  %s  %s  %s  0 %s\n' "$(uuid "$from")" "${at:-/}" "$type" "${opts:-defaults}" "$([[ $type == btrfs ]] && echo 0 || { [[ $at ]] && echo 2 || echo 1; })"
	done > "$T/etc/fstab"
else
	if [[ $disk ]]; then
		step "Partitions on $disk"
		wipefs -aq "$disk"
		printf 'label: gpt\nsize=512MiB, type=U, name="aludel-efi"\ntype=L, name="aludel"\n' | sfdisk -q --wipe always --wipe-partitions always "$disk"
		udevadm settle
		p=$disk; [[ $disk != *[0-9] ]] || p=${disk}p
		rootp=${p}2 efip=${p}1
		for i in {1..20}; do [[ -b $efip && -b $rootp ]] && break; sleep 0.5; done
	elif [[ ${a[beside]} ]]; then step "New subvolumes $sub, $home and $snaps on $rootp"
	else step "File systems on $rootp and $efip"; fi
	# An EFI partition that is in use has the boot loaders of other systems.
	[[ ! $disk ]] && fat "$efip" || mkfs.vfat -F 32 -n ALUDEL-EFI "$efip" > /dev/null
	mkdir -p "$T"
	if [[ ${a[beside]} || ${a[fs]} == btrfs ]]; then
		[[ ${a[beside]} ]] || mkfs.btrfs -qf -L aludel "$rootp"
		mount -o subvolid=5 "$rootp" "$T"; for s in "$sub" "$home" "$snaps"; do btrfs -q subvolume create "$T/$s"; done; umount "$T"
		mount -o "noatime,compress=zstd:1,subvol=$sub" "$rootp" "$T"
		mkdir -p "$T"/{efi,home,etc}; mkdir -m 700 "$T/.snapshots"
		mount -o "noatime,compress=zstd:1,subvol=$home" "$rootp" "$T/home"
		mount -o "noatime,compress=zstd:1,subvol=$snaps" "$rootp" "$T/.snapshots"; chmod 700 "$T/.snapshots"
		cat > "$T/etc/fstab" <<X
UUID=$(uuid "$rootp")  /      btrfs  noatime,compress=zstd:1,subvol=$sub  0 0
UUID=$(uuid "$rootp")  /home  btrfs  noatime,compress=zstd:1,subvol=$home  0 0
UUID=$(uuid "$rootp")  /.snapshots  btrfs  noatime,compress=zstd:1,subvol=$snaps  0 0
X
	else
		if [[ ${a[fs]} == xfs ]]; then mkfs.xfs -qf -L aludel "$rootp"; else mkfs.ext4 -qF -L aludel "$rootp"; fi
		mount -o noatime "$rootp" "$T"; mkdir -p "$T"/{efi,home,etc}
		echo "UUID=$(uuid "$rootp")  /      ${a[fs]}  noatime  0 1" > "$T/etc/fstab"
	fi
	mount -o umask=0077 "$efip" "$T/efi"
	echo "UUID=$(uuid "$efip")  /efi   vfat   noatime,umask=0077  0 2" >> "$T/etc/fstab"
fi

step "The description: /etc/alembique/system.conf"
conf=$(mktemp); printf '%s\n' "$text" > "$conf"
[[ ! ${a[binhost]} ]] || echo " * The packages of ${a[binhost]} are taken without a signature."

step "The recipes"
mkdir -p "$T"/var/{db/repos,cache/distfiles,cache/binpkgs,tmp} /var/db/repos; chmod 1777 "$T/var/tmp"
mount --bind "$T/var/db/repos" /var/db/repos
# Everything of ours from GitHub, as it is today: the recipes (and "alm --sync" brings the next ones), the sources of alm and of
# DYBBUK, the patches for musl. All of it or nothing: the disc has the same, only older. Nobody is asked for a password here;
# while the repositories are private, git has to know one already (install.txt says how).
overlay=/var/db/repos/alembique dist=$T/var/cache/distfiles src=$T/var/tmp/aludel-sources
get() { GIT_TERMINAL_PROMPT=0 timeout 300 git clone -q --depth 1 -- "$ours/$1.git" "$2" 2> /dev/null; }
pack() { # DIRECTORY RECIPE: its sources, under the name the recipe asks for
	local n; n=$(printf '%s\n' "$overlay/$2"/*.ebuild | sort -V | tail -1); n=$(basename "$n" .ebuild)
	tar -C "$1" --exclude=./{build,dist,container,.git} -cJf "$dist/$n.tar.xz" --transform "s,^\\.,$n," .
}
if get overlay "$overlay" && get alembique "$src/alembique" && get dybbuk "$src/dybbuk" && get musl-patches "$src/musl-patches"; then
	pack "$src/alembique" sys-apps/alembique; pack "$src/dybbuk" sys-boot/dybbuk
	bash "$src/musl-patches/pack.sh" "$dist" "$overlay" > /dev/null || rm -f "$dist"/aludel-musl-patches-*
	sed -i "s,^repo alembique .*,repo alembique $ours/overlay.git priority=10," "$conf"
	echo " * from $ours, the recipes of $(git -C "$overlay" log -1 --format='%cs (%h)')"
else
	echo " * $ours did not give us everything: the recipes and sources of the disc"
	rm -rf "$overlay"; cp -r "$D/overlay" "$overlay"
	cp "$D"/{alembique,dybbuk}-*.tar.xz "$dist/"
fi
rm -rf "$src"
alm webrsync

step "The system itself, made by this disc"
# Everything that needs room is on the new disk; what the disc holds is in memory.
export PKGDIR=$T/var/cache/binpkgs DISTDIR=$T/var/cache/distfiles PORTAGE_TMPDIR=$T/var/tmp
cp "$conf" /etc/alembique/system.conf; cp -r "$D/desktops" /etc/alembique/
alm system apply --settings --yes > /var/log/aludel-settings.log 2>&1 || { tail -20 /var/log/aludel-settings.log; exit 1; }
mkdir -p "$T/etc/alembique"; cp -r "$D/desktops" "$T/etc/alembique/"
bash "$D/new-root.sh" "$T" "$conf" "$overlay"
umount /var/db/repos

step "The rest, made by the new system"
for d in dev proc sys run; do mount --rbind "/$d" "$T/$d"; mount --make-rslave "$T/$d"; done
install -m 644 "$(readlink -f /etc/resolv.conf)" "$T/etc/resolv.conf"; cp "$D/finish.sh" "$T/var/tmp/finish.sh"
in_new() { chroot "$T" /usr/bin/env -i PATH=/usr/bin:/usr/sbin:/bin:/sbin HOME=/root TERM="${TERM:-linux}" LC_ALL=C.UTF-8 "$@"; }
in_new bash /var/tmp/finish.sh
rm "$T/var/tmp/finish.sh"
hash=$(printf '%s' "$password" | openssl passwd -6 -stdin); unset password # no lecture from PAM about a password that was chosen
if [[ ${a[user]} ]]; then printf '%s:%s\n' "${a[user]}" "$hash" | in_new chpasswd -e; fi
if [[ ${a[user]} && -x $T/usr/bin/sudo ]]; then
	mkdir -p "$T/etc/sudoers.d"; echo '%wheel ALL=(ALL:ALL) ALL' > "$T/etc/sudoers.d/wheel"; chmod 440 "$T/etc/sudoers.d/wheel"
else printf 'root:%s\n' "$hash" | in_new chpasswd -e; fi # there has to be a way to become root

entries() { efibootmgr 2> /dev/null | grep -i "^Boot[0-9A-F]\{4\}.*$1" | grep -iF -- "$2" | cut -c5-8 || true; } # PARTITION'S-UUID FILE
firmware() { # LABEL FILE: an entry of its own; first in the order, or only for the next start
	local dev id old n
	dev=$(findmnt -no SOURCE -M "$T/efi" | tail -1); id=$(blkid -s PARTUUID -o value "$dev")
	# One of an installation before this, for the same file at the same place, would only be a second line in the firmware's menu.
	for old in $(entries "$id" "$2"); do efibootmgr -q -b "$old" -B || true; done
	set -- "$1" "$2" -d "/dev/$(lsblk -dnro PKNAME "$dev")" -p "$(cat "/sys/class/block/${dev##*/}/partition")"
	if [[ ${a[first]} != no ]]; then efibootmgr -q -c "${@:3}" -L "$1" -l "$2" && return
	else
		old=$(efibootmgr | sed -n 's/^BootOrder: //p')
		if efibootmgr -q -C "${@:3}" -L "$1" -l "$2" && n=$(entries "$id" "$2") && [[ $n ]]; then
			efibootmgr -q -o "${old:+$old,}$n"; efibootmgr -q -n "$n"
			echo " * The next start is $1. After it the computer starts as before; $1 is in the menu of the firmware."; return
		fi
	fi
	echo " * The firmware did not take an entry of its own. The file is $2 on the EFI partition."
}
fallback() { # FILE: where the firmware looks when it knows nothing; never in the place of somebody else's
	[[ ! $disk && -e $T/efi/EFI/BOOT/BOOTX64.EFI ]] || { mkdir -p "$T/efi/EFI/BOOT"; cp "$1" "$T/efi/EFI/BOOT/BOOTX64.EFI"; }
}
snapshots() { [[ $(findmnt -no FSTYPE -M "$T") == btrfs ]]; }
case ${a[boot]} in
dybbuk)
	step "Boot menu: DYBBUK"
	mkdir -p "$T/efi/EFI/dybbuk"; cp "$T/usr/lib/dybbuk/dybbuk.efi" "$T/efi/EFI/dybbuk/dybbuk.efi"
	fallback "$T/usr/lib/dybbuk/dybbuk.efi"
	firmware Aludel '\EFI\dybbuk\dybbuk.efi'
	in_new alm snapshots create "as installed" || echo " * No snapshot was made; later: alm snapshots create"
	# With several systems it would wait for somebody to choose.
	own=$(findmnt -no FSROOT -M "$T" | tail -1)
	in_new dybbuk "$([[ ${a[first]} == no ]] && echo once || echo default)" "${own#/}" || echo " * DYBBUK will ask what to start; later: dybbuk default ${own#/}"
	in_new dybbuk list | tee /tmp/dybbuk-list; grep -q 'kernel ' /tmp/dybbuk-list || die "DYBBUK does not find the new system" ;;
limine)
	step "Boot menu: Limine"
	in_new limine-menu install
	fallback "$T/efi/EFI/limine/limine.efi"; in_new limine-menu # once more: a Limine in EFI/BOOT gets the menu, too
	firmware Aludel '\EFI\limine\limine.efi'
	if snapshots; then in_new alm snapshots create "as installed" && in_new alm snapshots boot-menu limine || echo " * No snapshots in the boot menu; later: alm snapshots boot-menu limine"; fi ;;
grub)
	step "Boot menu: GRUB"
	[[ $disk ]] || echo 'GRUB_DISABLE_OS_PROBER=false' >> "$T/etc/default/grub"
	in_new grub-install --target=x86_64-efi --efi-directory=/efi --bootloader-id=Aludel --no-nvram
	firmware Aludel '\EFI\Aludel\grubx64.efi'
	[[ ! $disk ]] || in_new grub-install --target=x86_64-efi --efi-directory=/efi --removable --no-nvram
	in_new grub-mkconfig -o /boot/grub/grub.cfg
	# Every change of the system is preceded by a snapshot, and each can be started from the menu. The first is the system as it is now.
	if snapshots; then in_new alm snapshots create "as installed" && in_new alm snapshots boot-menu on && in_new grub-mkconfig -o /boot/grub/grub.cfg || echo " * No snapshots in the boot menu; later: alm snapshots boot-menu on"; fi ;;
none) echo; echo " * Nothing starts this system yet: that is yours to do. The kernel is in $T/boot." ;;
esac
sync
step "Done. Take the disc out and start the computer again: reboot"
echo "    What this computer is, is in /etc/alembique/system.conf. Change it there, then: alm system apply"
