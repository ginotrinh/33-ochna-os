#!/usr/bin/env bash
# OCHNA-A016: one login in the VM with the P50's transitions.conf and the owner's bar layout, then the checks.
#
# What: copies the P50's /etc/ochna/transitions.conf (comments dropped, `trace = on` forced) into the VM, sets the VM
#       user to one Panel at the bottom (the owner's layout), restarts the greeter, logs in while dumping the screen,
#       then fetches both compositor logs and runs bar-check.py and anim-log-summary.py on them.
# Why: a VM run with default settings proved the defaults, not what the P50 runs; this is the run that stands for a
#      P50 trial. One call instead of the dozen an agent needs by hand.
# Result: writes <out>/{session.log,greeter.log,brightness.tsv,*.png}; prints the checks and a brightness timeline;
#         exit 1 when a check fails.
# Usage: desktop/vm/login-test.sh <out dir> [password]   (VM running, /scratch mounted, VM user `ochna`)
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
vm() { bash "$H/vm.sh" ssh "$@"; }
out="${1:?usage: login-test.sh <out dir> [password]}"
pw="${2:-ochnadock1}"
mkdir -p "$out"
{ grep -vE '^[[:space:]]*(#|$|trace)' /etc/ochna/transitions.conf 2>/dev/null; echo "trace = on"; } |
    vm 'mkdir -p /etc/ochna && cat > /etc/ochna/transitions.conf && cat /etc/ochna/transitions.conf' || exit 2
vm 'c=/home/ochna/.config/cosmic; sudo -u ochna mkdir -p $c/com.system76.CosmicPanel/v1 $c/com.system76.CosmicPanel.Panel/v1
sudo -u ochna sh -c "printf %s \"[\\\"Panel\\\"]\" > $c/com.system76.CosmicPanel/v1/entries; printf Bottom > $c/com.system76.CosmicPanel.Panel/v1/anchor; printf S > $c/com.system76.CosmicPanel.Panel/v1/size"
systemctl stop cosmic-greeter; sleep 3; rm -f /home/ochna/ochna-comp.log /var/lib/cosmic-greeter/ochna-comp.log; systemctl start cosmic-greeter; sync'
sleep 35
python3 -I "$H/login-capture.py" "$HOME/vms/ochna33/dev.qmp" "$pw" "$out" 11 >/dev/null 2>&1
vm 'cat /home/ochna/ochna-comp.log' >"$out/session.log"
vm 'cat /var/lib/cosmic-greeter/ochna-comp.log' >"$out/greeter.log"
rc=0
python3 "$H/bar-check.py" "$out/session.log" || rc=1
for f in greeter session; do python3 "$H/../anim-log-summary.py" --check "$out/$f.log" | tail -3 || rc=1; done
python3 "$H/../anim-log-summary.py" "$out/session.log" | grep -E "flip (open|slide)"
echo "screen brightness (time:mean)"
cut -f1,2 "$out/brightness.tsv" |
    awk '{v = int($2 + 0.5); if (NR == 1 || v - last >= 8 || last - v >= 8) {printf "%.2f:%d  ", $1, v; last = v}} END {print ""}'
exit $rc
