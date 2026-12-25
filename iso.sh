#!/bin/bash
# Makes a disc that starts on any computer with UEFI: WORKDIR/root as an environment for building, and the installer, which
# makes a new system from nothing with it. WORKDIR/root comes from "bootstrap.sh disc" and finish.sh. No root needed:
#   distro/iso.sh WORKDIR [OUT.iso]
# The tools are the system's own (squashfs-tools, libisoburn, mtools, dracut, grub); the host needs podman only.
# build/aludel-install comes from "cmake --build build --target aludel-install". Try it with: distro/boot-iso.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); W=$(cd "${1:?WORKDIR of bootstrap.sh}" && pwd); out=${2:-$W/aludel.iso}; I=$W/iso
if [[ ${ALM_INSIDE-} == stage ]]; then # as root of a user namespace, so that owners are right
	rm -rf "$I"; mkdir -p "$I/disc/LiveOS" "$I/disc/boot/grub"; cp -a --reflink=auto "$W/root" "$I/system"; R=$I/system
	rm -rf "$R"/var/tmp/portage "$R"/var/cache/{distfiles,binpkgs,edb/dep}/* "$R"/{tmp,run}/* "$R"/var/log/{portage,emerge*,alm-kernel} "$R"/var/lib/alembique/{generations,current}
	rm -f "$R"/etc/ssh/ssh_host_* "$R"/var/lib/dbus/machine-id "$R"/etc/fstab; : > "$R/etc/machine-id"
	mkdir -p "$R"/{efi,home,proc,sys,dev,run}
	# Nobody but root; the installer makes the user, and writes that into the description.
	for u in $(awk -F: '$3 >= 1000 && $3 < 60000 { print $1 }' "$R/etc/passwd"); do chroot "$R" /usr/sbin/userdel -r "$u" 2> /dev/null; done
	[[ ! -f $R/var/lib/alembique/host ]] || sed -i '/^\(user\|group\) /d' "$R/var/lib/alembique/host"
	sed -i 's/^root:[^:]*:/root:*:/' "$R/etc/shadow"
	# Only the disc: no desktop, but root and the installer on the first screen.
	rm -f "$R/etc/runlevels/default/zoria-login"
	install -Dm755 "${ALM_BUILD:-$here/../build}/aludel-install" "$R/usr/bin/aludel-install"; install -m755 "$here/installer/aludel-install.sh" "$R/usr/bin/"
	echo '--autologin root --noclear' > "$R/etc/s6-linux-init/agetty-options"
	cat > "$R/root/.bash_profile" <<'X'
if [ -z "${ALUDEL_TOLD-}" ]; then
	export ALUDEL_TOLD=1
	printf '\n  aludel-install      the menu that installs Aludel\n  less install.txt    the same by hand\n  iwctl               a wireless network      loadkeys pl    another keyboard\n\n'
fi
X
	install -m644 "$here/installer/install.txt" "$R/root/install.txt"
	# What the installer makes a system from: the descriptions, the overlay and the source of alm. Nothing that is ready.
	mkdir -p "$R/usr/share/aludel"; cp "$here/system.conf" "$here"/{new-root,finish}.sh "$R/usr/share/aludel/"; cp -r "$here/desktops" "$R/usr/share/aludel/"
	cp -r "$here/overlay" "$R/usr/share/aludel/overlay"; rm -rf "$R/usr/share/aludel/overlay/.git"
	tar -C "$here/.." --exclude=./build --exclude=./distro --exclude=./container --exclude=./patches --exclude=./.git -cJf "$R/usr/share/aludel/alembique-0.3.tar.xz" --transform 's,^\.,alembique-0.3,' .
	# DYBBUK is a project of its own; its sources lie beside this one, or where ALM_DYBBUK says.
	tar -C "${ALM_DYBBUK:-$here/../../dybbuk}" --exclude=./dist --exclude=./build --exclude=./menu.png --exclude=./.git -cJf "$R/usr/share/aludel/dybbuk-0.1.tar.xz" --transform 's,^\.,dybbuk-0.1,' .
	# Not needed for building: texts, translations, the repositories (they come fresh from the network), a second kernel image, the kernel's headers.
	rm -rf "$R"/usr/share/{doc,man,info,gtk-doc,locale} "$R"/var/db/repos/* "$R"/usr/lib/debug "$R"/usr/src/*
	find "$R/usr/lib/locale" -mindepth 1 -maxdepth 1 ! -iname 'C.utf*8' ! -name locale-archive -exec rm -rf {} +
	rm -rf "$R"/usr/share/{fonts,icons,applications,bash-completion,zsh,cmake/Help} "$R"/usr/lib/grub/i386-pc "$R"/usr/lib/python3*/{test,idlelib,tkinter,ensurepip,turtledemo}
	find "$R/usr" -name __pycache__ -type d -prune -exec rm -rf {} +
	rm -f "$R"/usr/lib/gcc/*/*/lib{a,hwa,t,l,ub}san*.a "$R"/usr/x86_64-pc-linux-gnu/gcc-bin/*/*lto-dump "$R"/usr/libexec/gcc/*/*/{f951,d21,gnat1,lto-dump} "$R"/usr/lib64/libleancrypto*.a
	# Drivers of what no installation needs: sound, cameras, 3D (the picture of the firmware is enough; the small ones for virtual machines stay). What another one needs stays.
	for m in "$R"/usr/lib/modules/*; do
		(cd "$m"; rm -rf build source vdso
		awk -F: 'function idle(p) { return p !~ /drm\/(tiny|virtio|qxl|vmwgfx)\// && p ~ /^kernel\/(sound|drivers\/(media|gpu|staging|iio|infiniband|isdn|accel|comedi|hwmon|video|input\/(joystick|touchscreen|tablet)|mtd|leds|w1|parport|pcmcia|firewire|watchdog|edac|extcon|greybus|counter|gnss|most|siox|soundwire|vfio|vhost|xen|target|atm))\// }
			{ if (idle($1)) out[$1]; else { n = split($2, d, " "); for (i = 1; i <= n; i++) need[d[i]] } }
			END { for (p in out) if (!(p in need)) print p }' modules.dep | xargs -r rm -f)
		chroot "$R" depmod "${m##*/}"
	done
	k=$(cd "$R/boot"; ls vmlinuz-* | sort -V | tail -1); cp "$R/boot/$k" "$I/disc/boot/vmlinuz"; echo "${k#vmlinuz-}" > "$I/release"; rm -f "$R"/boot/{vmlinuz,initramfs}-*
	cp -r "$here/menu" "$I/disc/boot/grub/menu"
	cat > "$I/disc/boot/grub/grub.cfg" <<'X'
# With a picture where the screen can; a menu of plain text otherwise.
if loadfont /boot/grub/fonts/unicode.pf2; then
	set gfxmode=1280x800,1920x1080,auto
	# The picture of the firmware, not GRUB's own drivers: the kernel of the disc goes on with what it finds here.
	if [ "$grub_platform" = efi ]; then insmod efi_gop; insmod efi_uga; else insmod all_video; fi
	insmod gfxterm
	insmod gfxmenu
	insmod png
	terminal_output gfxterm
	set theme=/boot/grub/menu/theme.txt
	export theme
fi
set timeout=5
set default=0
set args="root=live:CDLABEL=ALUDEL rd.live.image rd.live.overlay.overlayfs=1 rw"
menuentry "Aludel, to install or to repair" {
	linux /boot/vmlinuz $args quiet
	initrd /boot/initramfs.img
}
menuentry "The same, with every message (and ttyS0)" {
	linux /boot/vmlinuz $args console=tty0 console=ttyS0,115200
	initrd /boot/initramfs.img
}
menuentry "Firmware settings" {
	fwsetup
}
X
	exit
fi
if [[ ${ALM_INSIDE-} == clean ]]; then rm -rf "$I"; exit; fi
type -P podman > /dev/null || { echo "podman is missing" >&2; exit 2; }
[[ -x ${ALM_BUILD:-$here/../build}/aludel-install ]] || { echo "build it first: cmake --build build --target aludel-install" >&2; exit 2; }
for f in mksquashfs xorriso mformat dracut grub-mkrescue; do podman unshare test -x "$W/root/usr/bin/$f" 2> /dev/null || { echo "the system has no $f" >&2; exit 2; }; done
ALM_INSIDE=stage podman unshare bash "$here/iso.sh" "$W"
trap 'ALM_INSIDE=clean podman unshare bash "$here/iso.sh" "$W"' EXIT
cat > "$I/make.sh" <<'X'
set -e; . /etc/profile
v=$(cat /share/release)
case ${1:-xz} in xz) comp="-comp xz -Xbcj x86" ;; *) comp="-comp zstd -Xcompression-level $1" ;; esac
dracut --quiet --force --no-hostonly --xz --omit "drm plymouth nfs iscsi multipath lvm mdraid crypt network" --add "dmsquash-live overlayfs" --kver "$v" /share/disc/boot/initramfs.img & a=$!
mksquashfs /share/system /share/disc/LiveOS/squashfs.img $comp -b 1M -noappend -quiet -no-progress -xattrs
wait $a
chmod 644 /share/disc/boot/initramfs.img
grub-mkrescue --compress=xz -o /share/aludel.iso /share/disc -volid ALUDEL -iso-level 3 2> /share/xorriso.log || { cat /share/xorriso.log >&2; exit 1; }
X
ALM_SHARE=$I "$here/enter.sh" "$W" bash /share/make.sh "${ALM_LEVEL:-xz}"
mv "$I/aludel.iso" "$out"; (cd "$(dirname "$out")"; sha256sum "$(basename "$out")" > "$out.sha256")
echo "$out: $(du -h "$out" | cut -f1)"
