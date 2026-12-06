#!/usr/bin/env bash
# OCHNA-D6: compile and run the host test of src/cmdline.rs (the command line the "L" key boots with).
# The menu itself is a UEFI program that cannot run on the host; this file holds no UEFI item, so rustc builds it as is.
# Usage: tools/ochna-boot/cmdline-test.sh   (exit 0 = all assertions hold)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
rustc --edition 2024 -o "$TMP/cmdline-test" "$HERE/tests-host/cmdline-test.rs"
"$TMP/cmdline-test"
