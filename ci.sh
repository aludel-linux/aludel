#!/bin/bash
# The whole way from the source to the disc, without a Gentoo on this computer: for a machine that was made a minute ago (CI).
#   distro/ci.sh LENDER WORKDIR [STEP...]
# LENDER: a directory with the root of a Gentoo or of an Aludel that lends its compiler: an unpacked stage3, or the root of an
# earlier Aludel. Needed besides: podman, a network, 30 GB. WORKDIR/pkg keeps every finished package, so a run that was cut off,
# or the next one, goes on from there: that directory is what a CI should keep between runs.
# Steps, all of them without any named: build repos plan base finish disc
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); lender=$(cd "${1:?LENDER}" && pwd); mkdir -p "${2:?WORKDIR}"; W=$(cd "$2" && pwd); shift 2
[[ $# -gt 0 ]] || set -- build repos plan base finish disc
export ALM_ROOT=$lender ALM_REPOS=$W/repos ALM_NET=1 ALM_OWN_REPOS=1
mkdir -p "$W/repos"
run() { "$here/container/run.sh" -w "$W" "$@"; }
for step; do
	echo "::group::$step"; t=$SECONDS
	case $step in
	build) # with the lender's compiler, so that nothing of this computer matters; a stage3 has no cmake. Tests included
		run bash -c 'set -e; /src/container/bare-build.sh /src /work/build "$ALM_JOBS"
			for t in /work/build/unit*; do echo "${t##*/}"
				if [[ $t == */unit_etc ]] && ! type -P git > /dev/null; then echo "needs git, which the lender does not have: after finish"; else "$t"; fi
			done' ;;
	repos) [[ -f $W/repos/gentoo/profiles/repo_name ]] || run /work/build/alm webrsync ;;
	plan) PLAN=1 ALM_BUILD=/work/build run /src/distro/bootstrap.sh disc | grep -v '^\[binary' ;;
	base) ALM_BUILD=/work/build run /src/distro/bootstrap.sh disc ;;
	finish) ALM_SHARE=$here/distro "$here/distro/enter.sh" "$W" bash /share/finish.sh
		ALM_SHARE=$W/build "$here/distro/enter.sh" "$W" /share/unit_etc ;;
	disc) ALM_BUILD=$W/build "$here/distro/iso.sh" "$W" ;;
	*) echo "there is no step $step" >&2; exit 2 ;;
	esac
	echo "::endgroup::"; echo "$step: $((SECONDS - t)) s"
done
