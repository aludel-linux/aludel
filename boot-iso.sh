#!/bin/bash
# Starts the disc in a virtual machine with an empty disk, WORKDIR/target.img, that is made when it is not there.
#   distro/boot-iso.sh WORKDIR [DISC.iso, or "none" for what was installed]      the variables are those of boot.sh
set -eu
W=$(cd "${1:?WORKDIR}" && pwd); iso=${2:-$W/aludel.iso}; here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$W/target"; [[ -f $W/target/disk.img ]] || truncate -s "${ALM_SIZE:-32G}" "$W/target/disk.img"
more=(); [[ $iso == none ]] || more=(-drive "file=$iso,format=raw,if=none,id=disc,readonly=on,media=cdrom" -device virtio-scsi-pci -device scsi-cd,drive=disc,bootindex=0)
exec "$here/boot.sh" "$W/target" "${more[@]}"
