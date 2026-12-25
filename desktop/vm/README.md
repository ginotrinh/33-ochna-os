# desktop/vm: build and try desktop components in a VM

One script per step, each a single call, so an agent (and dsh, where every sandbox escape needs an approval) does not poll by hand.

- `vm.sh start | stop | ssh <cmd> | put <src...> <dst>`: the throwaway VM in `~/vms/ochna33` (overlay on `out/ochna-base.qcow2` of the main checkout). After `start`: `vm.sh ssh 'mount /dev/vdb /scratch'`. Before `stop`: `vm.sh ssh sync`.
- `vm-build.sh <component> [--no-lto]`: builds `/scratch/comp/<component>` in the VM and waits (up to 45 min, `VM_BUILD_TIMEOUT`). A release build of cosmic-comp takes about 18 min, `--no-lto` about 3 min. A package for the owner is built without `--no-lto`. In dsh, give the bash call a timeout of 3000000 ms.
- `comp-repack.sh <version>`: in the VM, puts the built cosmic-comp into the released package at `/scratch/comp/old.deb` under a new version: `vm.sh ssh "bash -s 0.1+ochna35.3" < desktop/vm/comp-repack.sh`.
- `login-test.sh <out dir> [password]`: one login with the P50's `transitions.conf` and the owner's bar layout; screen dumps, both compositor logs, `bar-check.py` and `anim-log-summary.py --check`.
- `login-capture.py`, `bar-check.py`: the parts `login-test.sh` uses.

The P50 boots with `drm_kms_helper.fbdev_emulation=0`. For fade tests put that line into `/etc/kernel/cmdline.d/50-vm-fade.conf` in the VM, run `/usr/lib/ochna/esp-sync` and reboot; an edit of the boot entry itself is lost when a package runs `esp-sync`. `login-test.sh` says PASS with the fade off too, so check `login through black true` in `session.log`.

Sleep: after a suspend (`deep`) the VM screen stays black until a reboot, because the kernel driver `virtio_gpu` has no suspend or resume functions. That is not an OchnaOS fault; test sleep of the display on the P50. An idle VM suspends by itself and then ssh times out: run `systemctl mask sleep.target suspend.target` in it before a long wait.
