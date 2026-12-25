#!/usr/bin/env bash
# OCHNA-A016: in the VM, repackage a released cosmic-comp with the binary just built, under a new version.
#
# What: unpacks /scratch/comp/old.deb (the released package the P50 runs), swaps in target/release/cosmic-comp,
#       strips it, sets Version, rebuilds md5sums and writes /scratch/comp/cosmic-comp_<version>_amd64.deb.
# Why: a trial package for the P50 must keep the released Depends and files; only the binary changes.
# Result: prints the package path; exit non-zero when old.deb or the binary is missing.
# Usage (on the host): desktop/vm/vm.sh ssh "bash -s 0.1+ochna35.3" < desktop/vm/comp-repack.sh
set -euo pipefail
V="${1:?version, e.g. 0.1+ochna35.3}"
cd /scratch/comp
[ -f old.deb ] || { echo "comp-repack: put the released package at /scratch/comp/old.deb first" >&2; exit 1; }
[ -x cosmic-comp/target/release/cosmic-comp ] || { echo "comp-repack: no built binary" >&2; exit 1; }
rm -rf pkg
dpkg-deb -R old.deb pkg
install -m755 cosmic-comp/target/release/cosmic-comp pkg/usr/bin/cosmic-comp
strip pkg/usr/bin/cosmic-comp
sed -i "s/^Version: .*/Version: $V/" pkg/DEBIAN/control
(cd pkg && find . -type f -not -path './DEBIAN/*' -printf '%P\0' | xargs -0 md5sum >DEBIAN/md5sums)
dpkg-deb --root-owner-group -b pkg "cosmic-comp_${V}_amd64.deb" >/dev/null
sync
ls -l "/scratch/comp/cosmic-comp_${V}_amd64.deb"
