#!/bin/bash
# The source as it lies here, under the name that a recipe of ours asks for, instead of the published release:
#   own-source.sh OVERLAY CATEGORY/RECIPE SOURCE DIRECTORY
# OVERLAY has to be a copy: its Manifest gets the checksum of this archive.
set -euo pipefail
o=${1:?OVERLAY} r=${2:?CATEGORY/RECIPE} s=${3:?SOURCE} out=${4:?DIRECTORY}
[[ ! -e $o/.git ]] || { echo "$o is the repository itself, not a copy" >&2; exit 2; }
n=$(printf '%s\n' "$o/$r"/*.ebuild | sort -V | tail -1); n=$(basename "$n" .ebuild); n=${n%-r[0-9]*}
tar -C "$s" --exclude=./{build,dist,distro,container,patches,.git,menu.png} -cJf "$out/$n.tar.xz" --transform "s,^\\.,$n," .
m=$o/$r/Manifest; touch "$m"; sed -i "/^DIST $n\\.tar\\.xz /d" "$m"
sum() { "$1" < "$out/$n.tar.xz" | cut -d' ' -f1; }
echo "DIST $n.tar.xz $(stat -c %s "$out/$n.tar.xz") BLAKE2B $(sum b2sum) SHA512 $(sum sha512sum)" >> "$m"
