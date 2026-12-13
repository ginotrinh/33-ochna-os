#!/bin/bash
# OCHNA-A007 trial without touching the disk: run user-level readers with the new names bound over os-release.
# Usage: bash a007-try.sh <work dir>   (compares each command's output before and after)
w=$1
mkdir -p "$w"
sed -e 's/^PRETTY_NAME=.*/PRETTY_NAME="OchnaOS (Beta 0)"/' -e 's/^NAME=.*/NAME="OchnaOS"/' /usr/lib/os-release > "$w/os-release"
diff /usr/lib/os-release "$w/os-release"
gaos=/home/gino/Desktop/projects/0-gaos

probe() {
    echo "dkms: $(dkms status 2>&1 | tr '\n' ' ' | cut -c1-120)"
    echo "dkms distro: $(. /etc/os-release; echo "ID=$ID ID_LIKE=$ID_LIKE VERSION_ID=$VERSION_ID CODENAME=$VERSION_CODENAME")"
    echo "python: $(python3 -c 'import platform;d=platform.freedesktop_os_release();print(d["NAME"],"|",d["ID"],"|",d["PRETTY_NAME"])')"
    echo "apt: $(apt-get -s upgrade 2>&1 | tail -1)"
    echo "beauty-chat label: $(cd "$gaos/utils" && python3 -c 'import importlib.util as u;s=u.spec_from_file_location("b","beauty-chat-sync.py");m=u.module_from_spec(s);s.loader.exec_module(m);print(m.machine_label())')"
    echo "snap: $(snap list 2>&1 | wc -l) rows"
    echo "claude: $(claude --version 2>&1 | head -1)"
    echo "gh: $(gh --version 2>&1 | head -1)"
    echo "fcitx5-diagnose: $(fcitx5-diagnose 2>/dev/null | grep -m1 -iE 'PRETTY_NAME|OchnaOS|Ubuntu' | cut -c1-80)"
}
export -f probe
export gaos
echo "== now"
probe
echo "== with the new names"
bwrap --dev-bind / / --ro-bind "$w/os-release" /usr/lib/os-release bash -c probe
