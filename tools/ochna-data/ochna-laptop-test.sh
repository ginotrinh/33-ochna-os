#!/bin/sh
# OCHNA-G7: check the sleep verdict of ochna-laptop with stubbed commands (no root, no real sleep).
# Usage: sh tools/ochna-data/ochna-laptop-test.sh [script]   exits 1 when a case gets the wrong verdict.
# The optional script is another copy to judge, e.g. an old version that must fail the stall cases.
set -u
H=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin"
stub() { printf '#!/bin/sh\n%s\n' "$2" > "$W/bin/$1"; chmod +x "$W/bin/$1"; }
stub id '[ "$1" = -u ] && { echo 0; exit; }; /usr/bin/id "$@"'
stub date 'if [ "$1" = +%s ]; then if [ -f "$STUB/slept" ]; then echo $((1000 + AWAY)); else echo 1000; fi; else /usr/bin/date "$@"; fi'
# Kernel log: marker at 100 s, entry FALL s later, exit 3.5 s of suspend and resume work (or ABORT s) after entry.
stub dmesg 'echo "[    1.000000] boot"
[ -f "$STUB/slept" ] || exit 0
echo "[  100.000000] ochna-laptop sleep marker"
echo "[ $((100 + FALL)).000000] PM: suspend entry (deep)"
echo "[ $((100 + FALL + WORK)).500000] PM: suspend exit"'
stub systemctl '[ "$1" = suspend ] && touch "$STUB/slept"; exit 0'
stub journalctl '[ "$FREEZE" = 1 ] && echo "Failed to freeze unit user.slice"; exit 0'
stub pgrep 'echo 1'
for c in ping sleep nmcli wpctl bluetoothctl; do stub "$c" 'exit 0'; done
sed "s#/sys/class/rtc/rtc0/wakealarm#$W/alarm#g; s#/dev/kmsg#$W/kmsg#; s#^nvidia_ready() {#nvidia_ready() { return 0#" \
    "${1:-$H/ochna-laptop}" > "$W/script"
touch "$W/alarm"
bad=0
# case_is NAME WANT AWAY FALL WORK FREEZE
case_is() {
    rm -f "$W/slept" "$W/report"
    STUB=$W AWAY=$3 FALL=$4 WORK=$5 FREEZE=$6 PATH=$W/bin:$PATH OCHNA_LAPTOP_REPORT=$W/report sh "$W/script" sleep >/dev/null 2>&1
    got=$(sed -n 's/^RESULT wake: \([A-Z]*\).*/\1/p' "$W/report")
    [ "$got" = "$2" ] && mark=ok || { mark=WRONG; bad=1; }
    echo "$mark: $1: want $2, got $got"
}
case_is "good sleep" PASS 47 3 3 0
case_is "run 38: 60 s freeze, about 3 s asleep" FAIL 67 60 3 1
case_is "30 s stall, same total as a good sleep" FAIL 47 30 3 0
case_is "kernel gives up freezing after 20 s" FAIL 24 3 20 0
case_is "back at once" FAIL 8 3 3 0
case_is "freeze failure line with good times" FAIL 47 3 3 1
exit $bad
