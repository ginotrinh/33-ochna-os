#!/usr/bin/env bash
# OCHNA-A007: install base-files and ochna-release, reinstall base-files over it, then remove ochna-release, with the
# real dpkg in a throwaway minimal root. Runs as a normal user (bwrap user namespace), nothing reaches the system.
# Usage: packaging/release/test.sh   (needs apt-get download for base-files)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
R="$W/root"
OCHNA_BUILD=0 "$HERE/build.sh" >/dev/null
# A second, higher build: every release upgrades the package over itself.
OCHNA_BUILD=2 "$HERE/build.sh" >/dev/null

mkdir -p "$R"/usr/{bin,sbin,lib,lib64,share} "$R"/{etc/dpkg,tmp,w,proc,dev} "$R"/var/lib/dpkg/{info,updates,triggers}
for l in bin sbin lib lib64; do ln -s "usr/$l" "$R/$l"; done
: > "$R/var/lib/dpkg/status"
cp /etc/passwd /etc/group "$R/etc/"
tools="sh bash dash cat chmod chown chgrp cp mv rm ln ls mkdir rmdir readlink stat touch sed grep sha256sum head true false
 dirname basename uname id mktemp sort cut tr wc dpkg dpkg-deb dpkg-divert dpkg-split dpkg-query dpkg-trigger
 dpkg-maintscript-helper tar rm ldconfig start-stop-daemon update-alternatives diff mawk find xargs env test"
for t in $tools; do
    p="$(command -v "$t" || true)"
    case "$p" in /*) ;; *) p="$(command -v "/usr/bin/$t" || command -v "/usr/sbin/$t" || true)" ;; esac
    [ -n "$p" ] && [ -e "$p" ] || continue
    cp -L "$p" "$R/usr/bin/$t"
    { ldd "$p" 2>/dev/null || true; } | grep -oE '/[^ )]+' | while read -r so; do
        mkdir -p "$R$(dirname "$so")"; cp -Ln "$so" "$R$so" 2>/dev/null || true
    done || true
done
mkdir -p "$R/usr/share/dpkg" && cp -r /usr/share/dpkg/. "$R/usr/share/dpkg/"
[ -e "$R/usr/bin/awk" ] || ln -s mawk "$R/usr/bin/awk"
# Only one uid is mapped, so chown to any other owner fails; ownership is not what this test checks.
for t in chown chgrp; do printf "#!/usr/bin/sh\nexit 0\n" > "$R/usr/bin/$t"; chmod 0755 "$R/usr/bin/$t"; done
cp "$ROOT/out/packaging/ochna-release_1+ochna0_all.deb" "$R/w/first.deb"
cp "$ROOT/out/packaging/ochna-release_1+ochna2_all.deb" "$R/w/next.deb"
rm "$ROOT"/out/packaging/ochna-release_1+ochna{0,2}_all.deb
(cd "$R/w" && apt-get download base-files >/dev/null)

cat > "$R/w/inside.sh" <<'EOF'
export PATH=/usr/bin:/usr/sbin
set -e
bad=0
check() { if [ "$2" = 1 ]; then echo "PASS $1"; else echo "FAIL $1"; bad=1; fi; }
name() { grep '^PRETTY_NAME=' /etc/os-release; }
want='PRETTY_NAME="OchnaOS (Beta 0)"'
run() { dpkg --force-depends --force-script-chrootless -i "$@" >/w/last.log 2>&1 || { cat /w/last.log; exit 1; }; }
run /w/base-files_*.deb
before=$(sha256sum < /usr/lib/os-release)
run /w/first.deb
check "install sets the name" "$([ "$(name)" = "$want" ] && echo 1)"
check "NAME and ID are untouched" "$(grep -q '^NAME="Ubuntu"' /etc/os-release && grep -q '^ID=ubuntu' /etc/os-release && echo 1)"
run /w/base-files_*.deb
check "the name survives reinstalling base-files" "$([ "$(name)" = "$want" ] && echo 1)"
check "base-files wrote to the diverted path" "$([ -f /usr/lib/os-release.distrib ] && echo 1)"
check "reinstalling base-files ran the trigger" "$(grep -q 'ochna-release' /w/last.log && echo 1)"
run /w/next.deb
check "an upgrade keeps the name" "$([ "$(name)" = "$want" ] && echo 1)"
check "an upgrade keeps one diversion" "$([ "$(dpkg-divert --list /usr/lib/os-release | wc -l)" = 1 ] && echo 1)"
check "an upgrade keeps the file of base-files aside" "$([ "$(sha256sum < /usr/lib/os-release.distrib)" = "$before" ] && echo 1)"
dpkg -r ochna-release >/w/last.log 2>&1 || { cat /w/last.log; exit 1; }
check "removal restores the file of base-files" "$([ "$(sha256sum < /usr/lib/os-release)" = "$before" ] && echo 1)"
check "removal drops the diversion" "$([ -z "$(dpkg-divert --list /usr/lib/os-release)" ] && echo 1)"
exit $bad
EOF

bwrap --unshare-user --uid 0 --gid 0 --bind "$R" / --dev /dev --proc /proc /usr/bin/bash /w/inside.sh
