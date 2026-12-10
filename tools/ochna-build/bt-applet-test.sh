#!/bin/sh
# OCHNA-G7: does the Bluetooth applet come back after the adapter is re-added? Runs one applet binary against
# bt-fake-bluez.py on a private bus with a headless compositor; the real Bluetooth and desktop are not touched.
# Usage (inside the build rootfs, see chroot-run.sh): sh /w/tools/ochna-build/bt-applet-test.sh <cosmic-applets binary>
# Needs: dbus-daemon python3-dbus python3-gi weston
# Exit 0: the applet read the new adapter and asked to connect the headset again; 1: it did not; 2: setup failed.
set -eu
BIN=$(readlink -f "$1")
T=$(mktemp -d)
trap 'kill $APPLET $FAKE $COMP $BUS 2>/dev/null || true; rm -rf "$T"' EXIT
APPLET= FAKE= COMP= BUS=
export XDG_RUNTIME_DIR="$T" HOME="$T" WAYLAND_DISPLAY=wayland-test
chmod 700 "$T"

dbus-daemon --session --nofork --address="unix:path=$T/bus" >"$T/bus.log" 2>&1 &
BUS=$!
sleep 1
export DBUS_SYSTEM_BUS_ADDRESS="unix:path=$T/bus" DBUS_SESSION_BUS_ADDRESS="unix:path=$T/bus"
weston --backend=headless --socket="$WAYLAND_DISPLAY" --idle-time=0 >"$T/weston.log" 2>&1 &
COMP=$!
sleep 2
[ -S "$T/$WAYLAND_DISPLAY" ] || { cat "$T/weston.log"; exit 2; }
python3 "$(dirname "$0")/bt-fake-bluez.py" >"$T/fake.log" 2>&1 &
FAKE=$!
sleep 1
ln -s "$BIN" "$T/cosmic-applet-bluetooth"
"$T/cosmic-applet-bluetooth" >"$T/applet.log" 2>&1 &
APPLET=$!
sleep 50

echo "== fake BlueZ"
awk '/read Powered/ { n[$NF]++; if (n[$NF] > 2) next } { print }' "$T/fake.log"
echo "== applet"
grep -i -E "bluetooth|panic" "$T/applet.log" | tail -n 20 || true
kill -0 "$APPLET" 2>/dev/null || { echo "applet exited"; tail -n 20 "$T/applet.log"; exit 2; }
grep -q "agent registered" "$T/fake.log" || { echo "applet never reached the fake BlueZ"; tail -n 20 "$T/applet.log"; exit 2; }

if grep -q "read Powered /org/bluez/hci1" "$T/fake.log" && grep -q "CONNECT /org/bluez/hci1" "$T/fake.log"; then
    echo "PASS reads hci1 and connects $(grep -c 'CONNECT /org/bluez/hci1' "$T/fake.log") time(s)"
else
    echo "FAIL stays on the removed adapter or never connects"
    exit 1
fi
