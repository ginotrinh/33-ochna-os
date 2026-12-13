#!/usr/bin/env bash
# OCHNA-A011: try a greeter build on a machine that has no other way in, with an automatic way back.
# Usage (root): desktop/greeter-trial.sh install <dir with the new cosmic-greeter*.deb> <user>
#               desktop/greeter-trial.sh undo
#               desktop/greeter-trial.sh guard            (run by the systemd unit that install creates)
# install keeps a copy of the installed packages, installs the new ones and arms a guard. The guard waits for
# <user> to log out (or for a reboot), then gives WAIT seconds to get a desktop back. No desktop in time, it
# reinstalls the old packages and restarts the login screen. A desktop that lasts 30 s ends the trial.
# Exit: 0 done | 1 failure | 2 usage
set -euo pipefail
STATE=/var/lib/ochna-greeter-trial
UNIT=/etc/systemd/system/ochna-greeter-trial.service
PACKAGES="cosmic-greeter cosmic-greeter-daemon"
die() { echo "greeter-trial: $1" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run as root"

disarm() {
    systemctl disable ochna-greeter-trial.service >/dev/null 2>&1 || true
    rm -f "$UNIT"
    systemctl daemon-reload
}

rollback() {
    dpkg -i "$STATE"/old/*.deb
}

desktop() { pgrep -u "$(cat "$STATE/user")" -x cosmic-session >/dev/null; }

case "${1:-}" in
install)
    new="${2:?directory with the new packages}" user="${3:?user who logs in}"
    id "$user" >/dev/null || die "no user $user"
    rm -rf "$STATE" && mkdir -p "$STATE/old" "$STATE/new"
    for p in $PACKAGES; do
        v="$(dpkg-query -W -f='${Version}' "$p")"
        old="/var/cache/apt/archives/${p}_${v}_amd64.deb"
        [ -f "$old" ] || (cd "$STATE/old" && apt-get download "$p=$v") || die "no copy of $p $v to go back to"
        [ ! -f "$old" ] || cp "$old" "$STATE/old/"
        cp "$new/${p}"_*.deb "$STATE/new/" || die "no new $p package in $new"
    done
    echo "$user" >"$STATE/user"
    install -m 0755 "${BASH_SOURCE[0]}" "$STATE/greeter-trial.sh"
    printf '%s\n' '[Unit]' 'Description=OchnaOS greeter trial: go back if no desktop comes up' '[Service]' \
        "ExecStart=$STATE/greeter-trial.sh guard" '[Install]' 'WantedBy=multi-user.target' >"$UNIT"
    dpkg -i "$STATE"/new/*.deb
    systemctl daemon-reload
    systemctl enable --now ochna-greeter-trial.service
    echo "greeter-trial: installed; the guard is armed. Log out to see the new login screen."
    ;;
guard)
    wait="${WAIT:-$(cat "$STATE/wait" 2>/dev/null || echo 300)}"
    echo "guard: waiting for $(cat "$STATE/user") to log out"
    while desktop; do sleep 2; done
    echo "guard: no desktop, $wait s to log in"
    deadline=$((SECONDS + wait))
    while [ "$SECONDS" -lt "$deadline" ]; do
        if desktop; then
            sleep 30
            if desktop; then
                echo "guard: desktop is up, keeping the new packages"
                disarm
                exit 0
            fi
        fi
        sleep 2
    done
    echo "guard: no desktop after $wait s, going back to the old packages"
    rollback
    systemctl restart cosmic-greeter.service
    disarm
    ;;
undo)
    [ -d "$STATE/old" ] || die "nothing to undo"
    rollback
    disarm
    echo "greeter-trial: old packages are back; log out to use them"
    ;;
*)
    echo "usage: $0 install <deb dir> <user> | undo | guard" >&2
    exit 2
    ;;
esac
