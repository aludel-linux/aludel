#!/bin/bash
# Runs a command (or a shell) in the system that bootstrap.sh made. Here changes stay.
#   distro/enter.sh WORKDIR [COMMAND...]
# The repositories gentoo and guru are lent by the host, read-only, unless ALM_OWN_REPOS=1. ALM_SHARE=DIR shows up as /share.
set -eu
work=$(cd "${1:?WORKDIR of bootstrap.sh}" && pwd); shift
[[ -d $work/root/var/db/pkg ]] || { echo "$work/root is not a system yet" >&2; exit 2; }
host=${ALM_HOST:-/mnt/gentoo}
more=(); [[ ${ALM_OWN_REPOS-} ]] || for r in gentoo guru; do # those that the description asks for and the host has
	[[ ! -d $host/var/db/repos/$r ]] || ! grep -q "^repo $r\\b" "$work/root/etc/alembique/system.conf" || more+=(-v "$host/var/db/repos/$r:/var/db/repos/$r:ro")
done
[[ ${ALM_SHARE-} ]] && more+=(-v "$ALM_SHARE:/share")
podman run --help 2>/dev/null | grep -q -- --no-hostname && more+=(--no-hostname) # the name belongs to the system
[[ -t 0 && -t 1 ]] && more+=(-it)
[[ $# -gt 0 ]] || set -- /bin/bash -l
exec podman run --rm --init "${more[@]}" --network "${ALM_NETWORK:-pasta}" --hostname alm --cap-add all --pids-limit 8192 \
    --security-opt seccomp=unconfined --security-opt label=disable --security-opt unmask=ALL \
    --cpus "${ALM_CPUS:-8}" --memory "${ALM_MEMORY:-10g}" --tmpfs /run --tmpfs /dev/shm -e LC_ALL=C.UTF-8 \
    --rootfs "$work/root" "$@"
