#!/bin/bash
# Starts the disk image of image.sh in a virtual machine, with the console in this terminal. Ctrl-A X switches it off.
#   distro/boot.sh WORKDIR [MORE OPTIONS OF QEMU]
# ALM_MEMORY=4G and ALM_CPUS=4 are the defaults; ALM_KEEP=0 forgets all changes afterwards.
# ALM_GPU=1 gives it a graphics card that draws with the one of the host; no window either way. Its screen can be fetched
# through ALM_QMP=SOCKET (the command "screendump").
set -eu
W=$(cd "${1:?WORKDIR}" && pwd); shift
fw=; for f in /usr/share/edk2/x64/OVMF_CODE.4m.fd /usr/share/edk2-ovmf/x64/OVMF_CODE.4m.fd /usr/share/edk2/OvmfX64/OVMF_CODE.fd; do [[ $fw || ! -f $f ]] || fw=$f; done
[[ $fw ]] || { echo "the UEFI firmware for virtual machines (edk2-ovmf) is missing" >&2; exit 2; }
[[ -f $W/efivars.fd ]] || cp --no-preserve=mode "${fw/CODE/VARS}" "$W/efivars.fd"
more=(); [[ ${ALM_KEEP-} == 0 ]] && more+=(-snapshot)
screen=(-display none -vga std); [[ ${ALM_GPU-} ]] && screen=(-display "egl-headless${ALM_NODE:+,rendernode=$ALM_NODE}" -vga none -device virtio-vga-gl)
[[ ${ALM_QMP-} ]] && more+=(-qmp "unix:$ALM_QMP,server=on,wait=off")
exec qemu-system-x86_64 -enable-kvm -cpu host -smp "${ALM_CPUS:-4}" -m "${ALM_MEMORY:-4G}" "${screen[@]}" -serial mon:stdio \
	-drive if=pflash,format=raw,readonly=on,file="$fw" -drive if=pflash,format=raw,file="$W/efivars.fd" \
	-drive file="$W/disk.img",format=raw,if=virtio,cache=writeback,discard=unmap -nic user,model=virtio-net-pci -device virtio-rng-pci "${more[@]}" "$@"
