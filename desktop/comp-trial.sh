#!/usr/bin/env bash
# OCHNA-A016: try a cosmic-comp build on a machine that has no other way in, with an automatic way back.
# A broken compositor can leave a black screen with every process running, so nothing but the user can tell a good
# trial from a bad one: the old package comes back unless the user confirms.
# Usage (root): desktop/comp-trial.sh install <new .deb> <old .deb> <user>
#               desktop/comp-trial.sh confirm    (the new build works, keep it)
#               desktop/comp-trial.sh undo       (put the old package back now)
#               desktop/comp-trial.sh guard      (run by the systemd unit that install creates)
# After install the guard waits for <user> to log out (or for a reboot), then gives WAIT seconds (default 300) for
# `confirm`. Without it, it reinstalls the old package and restarts the login screen, which ends any session.
# Exit: 0 done | 1 failure | 2 usage
set -euo pipefail
STATE=/var/lib/ochna-comp-trial
UNIT=/etc/systemd/system/ochna-comp-trial.service
die() { echo "comp-trial: $1" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run as root"

disarm() {
    systemctl disable --now ochna-comp-trial.service >/dev/null 2>&1 || true
    rm -f "$UNIT"
    systemctl daemon-reload
}

case "${1:-}" in
install)
    new="${2:?new .deb}" old="${3:?old .deb to go back to}" user="${4:?user who logs in}"
    [ -f "$new" ] && [ -f "$old" ] || die "package not found"
    id "$user" >/dev/null || die "no user $user"
    disarm
    rm -f "$STATE/rolled-back"
    rm -rf "$STATE" && mkdir -p "$STATE"
    cp "$new" "$STATE/new.deb" && cp "$old" "$STATE/old.deb"
    echo "$user" >"$STATE/user"
    echo "${WAIT:-300}" >"$STATE/wait"
    install -m 0755 "${BASH_SOURCE[0]}" "$STATE/comp-trial.sh"
    printf '%s\n' '[Unit]' 'Description=OchnaOS compositor trial: go back unless confirmed' '[Service]' \
        "ExecStart=$STATE/comp-trial.sh guard" '[Install]' 'WantedBy=multi-user.target' >"$UNIT"
    dpkg -i "$STATE/new.deb"
    systemctl daemon-reload
    systemctl enable --now ochna-comp-trial.service
    echo "comp-trial: installed; the guard is armed. Log out, log in, then run: $0 confirm"
    ;;
guard)
    user="$(cat "$STATE/user")" wait="$(cat "$STATE/wait")"
    echo "guard: waiting for $user to log out"
    while pgrep -u "$user" -x cosmic-session >/dev/null; do sleep 2; done
    echo "guard: logged out, $wait s for confirm"
    sleep "$wait"
    echo "guard: not confirmed, going back to the old package"
    dpkg -i "$STATE/old.deb"
    # Run 59: a late `confirm` said "the new package stays" after this rollback; leave a mark it can report.
    date '+%F %T' >"$STATE/rolled-back"
    systemctl restart cosmic-greeter.service
    # Not disarm: `disable --now` would stop this very process.
    systemctl disable ochna-comp-trial.service >/dev/null 2>&1 || true
    rm -f "$UNIT"
    systemctl daemon-reload
    ;;
confirm)
    [ -f "$STATE/new.deb" ] || die "no trial running"
    [ -f "$STATE/rolled-back" ] && die "too late: the guard put the old package back at $(cat "$STATE/rolled-back"); install again"
    disarm
    echo "comp-trial: confirmed, the new package stays"
    ;;
undo)
    [ -f "$STATE/old.deb" ] || die "nothing to undo"
    disarm
    dpkg -i "$STATE/old.deb"
    echo "comp-trial: the old package is back; log out to use it"
    ;;
*)
    echo "usage: $0 install <new .deb> <old .deb> <user> | confirm | undo | guard" >&2
    exit 2
    ;;
esac
