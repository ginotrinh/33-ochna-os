# PLAN giai đoạn 1

Dựa trên: `docs/SPEC.md`, duyệt giai đoạn 1, 2026-11-27.

1. `LICENSE`: GPL-2.0.
2. `kernel/series`: nhánh LTS đang theo (`6.18`).
3. `kernel/config/ubuntu-26.04.config`: cấu hình khởi đầu (Ubuntu 26.04, kernel `7.0.0-43-generic`).
4. `kernel/config/ochna.fragment`: các khoá OchnaOS ghi đè lên cấu hình khởi đầu.
5. `kernel/build.sh [bản|auto]`: tải mã kernel.org, kiểm sha256, ghép cấu hình, `make bindeb-pkg`, ra gói ở `out/`.
6. Build thử ở máy anh (tiêu chí 1), cài vào máy ảo Ubuntu 26.04 (tiêu chí 2).
7. `.github/workflows/kernel.yml`: chạy mỗi tuần và chạy tay; `check` so bản mới nhất với `status` trên nhánh `kernel-status` (`kernel/state.sh`); có bản mới thì `build`, `nvidia`, `release`; không có thì ghi ngày kiểm lên nhánh đó.
8. Chạy workflow bằng tay một lần, đo thời gian (tiêu chí 3 tới 5).
9. Kiểm `git ls-files` (tiêu chí 6), đối chiếu SPEC.

# PLAN giai đoạn 2

Dựa trên: `docs/SPEC.md`, duyệt giai đoạn 2, 2026-11-28.

1. Cài `mmdebstrap` ở máy anh (một lần, cần `sudo`); Ubuntu có sẵn profile AppArmor `/etc/apparmor.d/mmdebstrap` cho chế độ `unshare`.
2. `base/packages.txt`: danh sách gói.
3. `base/rootfs/`: file cấu hình chép vào image (chặn kernel Ubuntu bằng `apt` pin, tạo khoá host `ssh` lúc boot, hostname).
4. `base/build.sh`: tải kernel từ GitHub Releases (hoặc `out/`), kiểm `SHA256SUMS`, `mmdebstrap --mode=unshare` ra tar, `mkfs.ext4 -d` từ tar, ESP `mkfs.vfat` + `mcopy` (`systemd-bootx64.efi`, kernel, initrd, mục loader), ghép GPT bằng `sfdisk` + `dd`, ra `out/ochna-base.qcow2` (tiêu chí 1).
5. `base/vm-test.sh`: boot bằng OVMF, khoá `ssh` thử truyền qua credential systemd (`ssh.authorized_keys.root`, SMBIOS), kiểm tiêu chí 2 tới 5.
6. Kiểm repo và image không có khoá hay mật khẩu (tiêu chí 6), đối chiếu SPEC.

## Giai đoạn 4b (dựa trên SPEC duyệt 2026-11-30)

1. Version tăng theo run: gói desktop `<version trong changelog>+ochna<số run desktop>` (`dch` trước khi build); theme, icon build trong workflow `desktop` (job riêng, artifact `desktop-*`), version `+ochna<số run>`; `base.yml` chỉ tải artifact. Kiểm cũ nhỏ hơn mới bằng `dpkg --compare-versions`.
2. Gói `linux-ochna`: metapackage phụ thuộc `linux-image-<bản>` và `linux-headers-<bản>` hiện hành, dựng từ thư mục gói kernel; cài vào image, xuất bản cùng kho.
3. Gói `ochna-archive-keyring`: khoá công khai (`/usr/share/keyrings/ochna-archive-keyring.gpg`, nhị phân), `/etc/apt/sources.list.d/ochna.sources` có `Signed-By`, ghim `o=OchnaOS` ưu tiên 900; kiểm ghim kernel Ubuntu hiện có không bắt gói của mình; image có `ca-certificates`.
4. `ochna-update` (Rust, `tools/ochna-update`): `apt-get update`, `full-upgrade -s` lấy danh sách (không có dòng `Inst` là không có gì mới), rồi `full-upgrade` với `--force-confold`; mã thoát 0 đã cập nhật, 3 không có gì mới, 1 lỗi; đóng gói deb, cài vào image.
5. `packaging/apt/build-repo.sh <thư mục gói> <thư mục ra>`: kho phẳng `apt-ftparchive`, `Release` có `Origin: OchnaOS`, không `Valid-Until`, ký `InRelease`, `Release.gpg`, kiểm bằng `gpgv`.
6. Thử tại máy trước: khoá tạm, `python3 -m http.server`, máy ảo vào `10.0.2.2`: sửa `InRelease` thì `apt update` lỗi; ghim giữ gói của mình; bản N lên N+1 (theme, một gói desktop, kernel mới qua `linux-ochna`), khởi động lại vào kernel mới.
7. Khoá thật: `GNUPGHOME` tạm ngoài repo, ed25519 không passphrase, hạn đặt rõ và đọc lại bằng `gpg --list-keys`, khoá riêng chuyển thẳng qua stdin vào `gh secret set APT_SIGNING_KEY` (không in ra), xoá bản tạm bằng đường dẫn cụ thể; secret chỉ ghi được nên không còn bản sao, ghi vào tài liệu xoay khoá.
8. Bật Pages (nguồn GitHub Actions); workflow `apt.yml` (chạy tay, input `kernel_release`, `desktop_run`): tải gói, dựng và ký kho, `apt-get update` thử trên cây vừa dựng, deploy Pages sau cùng. Lần đầu kiểm gói kernel 119 MB tải về đúng sha256 và `Cache-Control` của Pages.
9. Thử trên kho thật: máy ảo từ image bản N cập nhật lên bản N+1 bằng `ochna-update`.

## Giai đoạn 4c vòng 1 (dựa trên SPEC duyệt 2026-11-30)

1. Root và ESP theo PARTUUID: `base/build.sh` đọc PARTUUID của hai phân vùng vừa tạo, ghi `root=PARTUUID=…` vào `/etc/kernel/cmdline` và mục boot, `fstab` dùng PARTUUID; bỏ `LABEL=` ở cả hai.
2. Chế độ live: cmdline của image có `ochna.live`; drop-in `getty@tty1` tự đăng nhập root chỉ khi có `ochna.live` (`ConditionKernelCommandLine`).
3. `base.yml` xuất thêm `ochna-base.img.zst` và `ochna-base.img.zst.sha256` (ổ raw nén zstd) cho trình cài.
4. `tools/ochna-install` (Rust): đọc ổ bằng `lsblk -J` và `/dev/disk/by-id`; từ chối ổ chứa `/`, ổ có phân vùng mount, ổ chứa image nguồn; gõ lại tên ổ mới ghi; ghi image (`zstd -dc`), nới root tới hết ổ (`sfdisk`, `e2fsck`, `resize2fs`), đổi disk GUID, PARTUUID, UUID ext4; mount, sửa `/etc/kernel/cmdline` (PARTUUID mới, bỏ `ochna.live`) và `fstab`; chroot tạo tài khoản (nhóm `sudo`), mật khẩu, hostname, xoá `machine-id`, chạy `esp-sync`; tháo, `sync`. Logic chọn ổ có test đơn vị. Gói `.deb` build ở job extras, cài vào image.
5. Thử live trong QEMU: image làm USB ảo cộng ổ ảo trống 40 GB, chạy `ochna-install` (tiêu chí 1, 2, 3); boot lại khi còn cắm USB, kiểm `findmnt /` là ổ đã cài (tiêu chí 4); `ochna-update` (tiêu chí 5); đăng nhập greeter bằng `desktop/login-test.sh` với tài khoản vừa tạo.
6. Thử từ Linux đang chạy: máy ảo Ubuntu 26.04 cloud image có ổ ảo thứ hai, chạy `ochna-install`; so sha256 của ổ hệ thống trước và sau; boot ổ thứ hai trong máy ảo mới (tiêu chí 7). Thử các ca từ chối: ổ hệ thống, ổ đang mount, gõ sai tên.
7. ESP: trong máy ảo đã cài, đặt 4 kernel giả vào `/boot`, chạy `esp-sync`, kiểm chỉ còn 3 mục và kernel đang chạy vẫn còn (tiêu chí 6).
8. Đối chiếu SPEC.

## Giai đoạn 4c vòng 2 (dựa trên SPEC duyệt 2026-11-30)

1. Đọc cấu hình Ubuntu tìm chỗ trỏ tới `sdb` (tiêu chí 1).
2. `ochna-install` tắt `ssh.socket`, `ssh.service` trên hệ thống đã cài, trừ khi có `--keep-ssh`; `install-test.sh` kiểm mặc định tắt, `install-ubuntu-test.sh` dùng `--keep-ssh`.
3. Ghi `sfdisk -d` và `blkid` của `nvme0n1`, `sda` trước khi cài.
4. Anh chạy `ochna-install` bản build ở máy, image `out/ochna-base.img.zst` (base run 46354544731), đích `ata-SAMSUNG_MZNLN512HAJQ-000L7_S3S1NF0K403492`, log bằng `script`; agent đọc log.
5. So `sfdisk -d`, `blkid` của `nvme0n1`, `sda` sau khi cài; anh reboot vào Ubuntu một lần (tiêu chí 2).
6. Anh chọn `sdb` ở F12: greeter, đăng nhập, Wi-Fi, `ochna-update`, `ss -ltn` (tiêu chí 3, 4).
7. Boot lại Ubuntu, mount chỉ đọc root của `sdb`, đọc journal lần boot OchnaOS, ghi lỗi thành backlog (tiêu chí 5).
8. Đối chiếu SPEC.

## Giai đoạn 5 vòng 1 (dựa trên SPEC duyệt 2026-11-30)

1. `packaging/p50-nvidia/build.sh`: gói `ochna-p50-nvidia` (`all`), `Depends: nvidia-driver-580, linux-ochna, mesa-utils`, chứa `copyright` và script kiểm ở bước 6; phiên bản trong `VERSION`. Không cài vào image.
2. `apt.yml`: build gói cùng `linux-ochna` và keyring, thêm vào danh sách `REQUIRE`.
3. `base/nvidia-vm-test.sh`: máy ảo từ `out/ochna-base.qcow2`, cài gói vừa build bằng `apt-get install ./…deb`, kiểm `dkms status`, initrd trên ESP mới hơn lúc cài và có file chặn `nouveau`, ESP còn trống từ 100 MB; reboot, kiểm `modinfo nvidia` cho kernel đang chạy và greeter chạy (tiêu chí 2).
4. Chạy `apt.yml` để gói lên kho; kiểm `apt-cache policy ochna-p50-nvidia` trên kho thật (tiêu chí 1).
5. Cách boot không nạp NVIDIA: ở menu systemd-boot bấm `e`, thêm `module_blacklist=nvidia,nvidia_drm,nvidia_modeset,nvidia_uvm`; anh boot thử một lần trước khi cài, script ghi `/proc/cmdline` (tiêu chí 3).
6. `/usr/bin/ochna-p50-nvidia-check` (trong gói): anh chạy trong phiên đăng nhập, ghi ra `~/ochna-nvidia-check.log`: `lsmod`, `modeset`, `nvidia-smi`, renderer có và không có offload, `pkcheck` Wi-Fi và reboot. Agent đọc file từ Ubuntu bằng `mount -o ro,noload` (tiêu chí 4, 5).
7. Anh cài trên P50: `sudo apt update && sudo apt install ochna-p50-nvidia`, reboot, chạy script ở bước 6.
8. Đối chiếu SPEC.

## Giai đoạn 5 vòng 2 (dựa trên SPEC duyệt 2026-12-01)

1. `desktop/packages.txt` thêm `libspa-0.2-bluetooth`.
2. `desktop/login-test.sh`: sau khi đăng nhập qua greeter, kiểm `wireplumber` của user đang chạy và journal không có "BlueZ SPA plugin is missing".
3. Chạy `base.yml` (desktop run 46350313900), tải image, chạy `login-test.sh` trên image mới (tiêu chí 1).
4. Anh cài trên P50: `sudo apt-get install -y libspa-0.2-bluetooth` qua `script`, đăng xuất, đăng nhập lại; ghi `wpctl status` và journal của `wireplumber` ra file (tiêu chí 2).
5. Anh ghép thiết bị Bluetooth bằng applet của COSMIC, phát nhạc; ghi `wpctl status`, `bluetoothctl info` ra file (tiêu chí 3); reboot rồi ghi lại (tiêu chí 4). Agent đọc file từ Ubuntu.
6. Sau reboot loa nối vào WirePlumber của greeter (uid 987) rồi mất tiếng khi greeter đóng phiên: `desktop/greeter/50-ochna-greeter-no-bluetooth.conf` tắt `monitor.bluez` cho greeter, `base/build.sh` chép file vào `/usr/share/ochna/greeter/` và `desktop/greeter/ochna-greeter.tmpfiles` vào `/usr/lib/tmpfiles.d/ochna-greeter.conf`, lúc boot tmpfiles tạo `/var/lib/cosmic-greeter/.config/wireplumber/wireplumber.conf.d/` chủ `cosmic-greeter` và symlink tới file; `login-test.sh` kiểm file và chủ sở hữu; dựng lại image, chạy `login-test.sh`.
7. Đối chiếu SPEC.

## Giai đoạn 6 vòng 1 (dựa trên SPEC duyệt 2026-12-01, gồm tiêu chí 6, 7 và các phụ thuộc ở bước 0)

0. Cần anh duyệt trước khi viết mã: crate `uefi` (UEFI cho Rust), `fontdue` hoặc atlas chữ vẽ sẵn, `resvg` (chỉ dùng lúc build, vẽ logo SVG ra ảnh); cài `rustup` trong `~` để có thư viện chuẩn của target `x86_64-unknown-uefi` (máy chỉ có cargo của distro); font Roboto Condensed (Apache-2.0), Lora (OFL), DejaVu Sans Mono vào `docs/ASSETS.md`.
1. Thử nhanh trên P50: một ứng dụng UEFI tối giản in các chế độ GOP và số mili giây để vẽ N khung đầy màn hình. Kết quả quyết cách vẽ chuyển cảnh (cả màn hay chỉ vùng thay đổi) cho tiêu chí 5; độ phân giải firmware giao cho kernel chưa có trong journal.
2. `tools/ochna-boot/`: target `x86_64-unknown-uefi` không có SSE (`rustc --print cfg` chỉ có `fxsr`), nên logo, khung kính, chữ và vòng đếm ngược vẽ sẵn lúc build trên máy dựng; lúc chạy chỉ ghép ảnh bằng số nguyên. Cỡ tính từ độ phân giải GOP thật (QEMU không phải 4K).
3. Đọc mục từ `loader/entries/ochna-*.conf` trên ESP (khuôn của `esp-sync`), xếp theo version; Other kernels là danh sách con.
4. Vào Linux: nạp `vmlinuz` theo device path; initrd cấp qua giao thức LoadFile2 (kernel không bật `EFI_GENERIC_STUB_INITRD_CMDLINE_LOADER`, không dùng được `initrd=`). Phím E sửa dòng lệnh trước khi vào.
5. Ubuntu: tìm `EFI/ubuntu/shimx64.efi` (rồi `grubx64.efi`) trên ESP của ổ khác, nạp theo device path. UEFI firmware settings: đặt bit `BOOT_TO_FW_UI` trong `OsIndications` rồi reset. Reboot, Power off: `ResetSystem`.
6. Đếm ngược 5 giây bằng vòng tròn; phím bất kỳ dừng. Chuyển cảnh 400 ms (logo phóng vào giữa, khung lùi và mờ), đo tới lúc giao cho kernel; phần sau lúc giao thuộc vòng 2.
7. Cài đặt: `EFI/ochna/ochna-boot.efi`; systemd-boot giữ ở `EFI/BOOT/BOOTX64.EFI`, `loader.conf` mặc định mục `ochna-boot` với `timeout 0`, các mục OchnaOS giữ nguyên làm đường dự phòng (tiêu chí 6). Sửa `esp-sync` để không ghi đè mặc định này; `update-test.sh` kiểm lại sau một lần cập nhật kernel.
8. Máy ảo QEMU + OVMF: kiểm 6 mục, đếm ngược, chụp màn; ba ca lỗi của tiêu chí 6: thiếu file, ứng dụng trả lỗi, ứng dụng treo (giữ phím để hiện menu systemd-boot). Chạy lại `vm-test.sh`, `install-test.sh`, `update-test.sh`. Image live không có menu này.
9. Gói `ochna-boot` dựng trên CI, vào kho `apt`; anh cài trên P50, quay màn hình để kiểm tiêu chí 1, 3, 5.
10. Đối chiếu SPEC.

## Giai đoạn 6 vòng 2 (dựa trên SPEC duyệt 2026-12-03, số nền 11.35 giây duyệt cùng ngày)

Điểm xuất phát (`logs/notes.2026.12.md`, 2026-12-03): `simpledrm` dựng sẵn trong kernel, `i915` là module nạp sau khi đổi root (khoảng 5.8 giây), không có trong initramfs; `CONFIG_FRAMEBUFFER_CONSOLE_DEFERRED_TAKEOVER=y`; `nvidia-drm` cũng tạo thiết bị DRM lúc khoảng 7.4 giây; cmdline trên P50 chưa có `quiet`; `greetd.service` và `cosmic-greeter.service` xếp `After=plymouth-quit-wait.service`. So với mã nguồn mở (Plymouth, GDM, psplash, Fairing, smithay): `logs/notes.2026.12.md` mục so sánh màn chờ.

0. Anh duyệt 2026-12-03: crate `drm` (DRM/KMS từ Rust, nhóm smithay, cùng thư viện cosmic-comp dùng) và `libc`. Không thêm crate cho udev, D-Bus, evdev: dò `/sys/class/drm`, gọi `busctl` của systemd, đọc `/dev/input/event*` bằng `libc`. Ảnh logo dùng lại tài sản vẽ sẵn của `tools/ochna-boot` (`resvg` lúc build).
1. Phép thử không cần mã trên P50: ở menu bấm E, thêm `quiet loglevel=3 vt.global_cursor_default=0`, quay chậm tới khung đăng nhập. Đo phần còn lại phải che: khung logo của menu có nằm yên qua lúc kernel chạy không (fbcon trì hoãn), đen 1 (đổi simpledrm sang i915) còn không, đen 2 (tới khung đầu của cosmic-comp) còn không. Kết quả quyết bước 2 làm tới đâu.
2. Thử phần trao màn hình trước (tiêu chí 1, 4), chưa có thanh tiến trình. `tools/ochna-splash/` (Rust, chạy trên Linux):
   - Vẽ đúng khung cuối của menu (nền `--page-bg`, logo cùng vị trí và cỡ, tính từ độ phân giải như `ochna-boot`); đặt VT ở chế độ đồ hoạ để fbcon không vẽ đè.
   - Trên `simpledrm`: giữ fd mở tới khi thiết bị bị gỡ (đóng sớm thì kernel xoá đen). `simpledrm` vẽ thẳng vào framebuffer của firmware, còn `i915` dựng lại framebuffer đó làm plane ban đầu, nên ảnh có thể sống qua lúc đổi driver; đo trên P50. Thiết bị mới: chọn thẻ có connector đang nối (bỏ thẻ NVIDIA không có crtc), vẽ lại cùng khung ngay.
   - Trao cho greeter theo hai bước như Plymouth với GDM: trước khi greetd chạy thì nhả quyền master nhưng giữ fd và framebuffer; khi plane có framebuffer khác của compositor, hoặc hết thời gian chờ, thì `DRM_IOCTL_MODE_CLOSEFB` (đóng mà không gỡ khỏi plane) rồi thoát. cosmic-comp mở thiết bị không reset connector (`DrmDevice::new(fd, false)`), nên khung cuối có thể nằm tới khung đầu của nó.
   - Unit của màn chờ không chặn `greetd` (không mang tên `plymouth-quit-wait`). Còn đen 2 sau các bước này thì báo anh trước khi sửa cosmic-comp hoặc greetd (đổi phạm vi SPEC).
3. Đường khởi động: initramfs-tools hook đưa `ochna-splash` vào initramfs, script `init-top` chạy nó ngay khi có `/dev/dri`; tiến trình sống qua lúc đổi root (quy ước tiến trình initramfs được giữ của systemd, kiểm trước khi dùng); unit systemd ở root nhận lại tiến trình.
4. Thanh tiến trình (tiêu chí 2, 3): trong initramfs không có systemd, thanh chạy theo thời gian đã lưu của lần boot trước; sau khi đổi root đọc `Manager.Progress` (bằng 1 trừ job còn lại trên job đã xếp, không phát tín hiệu khi đổi, phải hỏi định kỳ) qua `/run/systemd/private`, ghép với ước lượng thời gian để thanh nhích mỗi khung và chỉ tiến, không lùi; đầy khi trao cho greeter. Lưu thời gian của lần boot này khi xong. Vẽ chỉ vùng thanh mỗi khung (vùng nhỏ, như vòng 1).
5. Xem log và dự phòng (tiêu chí 5, 7): Esc đọc từ `/dev/input/event*` không giữ độc quyền (đổi VT và SysRq vẫn chạy), trả VT về chế độ chữ để fbcon hiện log; `ochna-boot` thêm phím L (vào OchnaOS với `ochna.splash=0` và bỏ `quiet`), dòng phím hiện L. Mọi lần chờ có hạn giờ; lỗi, không có thiết bị DRM hay hết giờ thì tiến trình thoát, VT về chữ, máy vẫn vào greeter.
6. Đóng gói (tiêu chí 8): gói `ochna-splash` gồm file chạy, hook initramfs, unit systemd và tham số kernel. `esp-sync` đọc thêm `/etc/kernel/cmdline.d/*.conf` (giữ `/etc/kernel/cmdline` riêng của từng máy); gói đặt `quiet splash loglevel=3 vt.global_cursor_default=0` ở đó, postinst dựng lại initramfs và chạy `esp-sync`; gỡ gói thì bỏ tham số. Đường dự phòng Space của vòng 1 giữ nguyên. Dựng trên CI, vào kho `apt`.
7. Máy ảo QEMU + OVMF (`virtio-gpu`): kiểm màn chờ hiện, `journalctl -b` đủ log, Esc hiện log, ba ca lỗi của tiêu chí 7 (thiếu ảnh, tiến trình chết, không có DRM); chạy lại `vm-test.sh`, `install-test.sh`, `update-test.sh`.
8. P50: anh cài qua `apt upgrade`, quay 120 khung/giây từ Enter tới khung đăng nhập; đo tiêu chí 1, 2, 3, 4, 6 (số nền 11.35 giây, cho chậm thêm tối đa 1 giây), thử với `ochna-p50-nvidia`.
9. Đối chiếu SPEC.

## Giai đoạn 6 vòng 2 tiêu chí 4 và vòng 3 (dựa trên SPEC duyệt 2026-12-05)

Điểm xuất phát (`logs/notes.2026.12.md`, 2026-12-05): commit đầu của cosmic-comp tắt panel vì i915 Skylake không giữ SSC và M/N của firmware; sau đó cosmic-comp tô nền tối khoảng 4.35 giây rồi xám khoảng 1.15 giây trước khi khung đăng nhập bật lên. Cmdline đã có `drm_kms_helper.fbdev_emulation=0 quiet loglevel=3 vt.global_cursor_default=0` (`tools/ochna-splash/kernel-cmdline.conf`, `esp-sync` đọc `/etc/kernel/cmdline.d`).

1. Bản vá i915 `kernel/patches/0001-drm-i915-skl-keep-firmware-edp-ssc-link.patch`: trước so sánh fastset, khi trạng thái đang chạy có SSC và link trùng (tốc độ, lane, bpp, timing), chép ctrl1, M/N, `crtc_clock` của nó sang trạng thái mới. `kernel/build.sh` áp `kernel/patches/*.patch` theo tên, bản vá không áp được thì dừng build.
2. Thử trên P50 không cần build cả kernel: build riêng module (`make M=drivers/gpu/drm/i915 modules` trong `build/linux-6.18.65` đã vá), `sudo kernel/p50-i915.sh install` từ Ubuntu (giữ bản gốc, gỡ bằng `remove`), boot với `drm.debug=0x04`, quay clip 120 khung/giây; đạt khi log có `kept firmware eDP link`, không có `forcing full modeset` hay `turn panel power off` trên eDP trước khi đăng nhập (tiêu chí 4).
3. Đưa vào kho: tăng revision gói kernel (`KDEB_PKGVERSION` hiện cố định `-1ochna`, HANDOFF backlog 6) để `apt` thấy bản vá cùng version 6.18.65; chạy workflow `kernel` rồi `apt`.
4. Vòng 3 tiêu chí 1: khung đầu của cosmic-comp là ảnh màn chờ (nền và logo cùng vị trí, cỡ) thay cho nền tối. Nguồn đã đọc (cosmic-comp `8cb1802`, cosmic-greeter `80e8a10`, bản ghim trong `desktop/components.txt`): nền tối là `CLEAR_COLOR` `#27292a` (`src/backend/render/mod.rs:128`) tô khi chưa client nào phủ output; đoạn xám là ảnh dự phòng `res/background.jpg` mà greeter vẽ tới khi đọc xong hình nền người dùng (`src/greeter.rs:1940`, `src/common.rs:123`). Cách làm: `ExecStartPre` của greeter chạy `ochna-splash --dump <W> <H>` ra ảnh khung màn chờ cho từng output trong `/run/ochna/`; bản vá `desktop/patches/cosmic-comp/` vẽ ảnh đó làm lớp dưới cùng thay `CLEAR_COLOR` khi có file đúng cỡ output (không có file thì giữ `CLEAR_COLOR`, tiêu chí 4).
5. Vòng 3 tiêu chí 2: bản vá cosmic-comp cho layer surface của greeter hiện dần (độ trong suốt 0 tới 1 trong khoảng 400 ms) lần đầu map, trên lớp ảnh màn chờ: vì greeter và màn chờ cùng nền trời, mắt thấy logo mờ đi và khung đăng nhập hiện ra. Bản vá `desktop/patches/cosmic-greeter/` thay ảnh dự phòng bằng chính hình nền mặc định của ochna-aero để khung đầu của greeter không xám. Đo khung trên P50 4K.
6. Tiêu chí 3, 4, 5 vòng 3: đo Enter tới gõ được mật khẩu so với 11.35 giây; thiếu ảnh hay lỗi vẽ thì greeter về giao diện thường; gói qua kho `apt`.

## Giai đoạn 6 vòng 3 tiêu chí 2, 4, 7, 8 (dựa trên SPEC duyệt 2026-12-05, hiệu ứng kiểu macOS)

Điểm xuất phát (`logs/notes.2026.12.md`, 2026-12-05, lần thử 13): logo sang khung đăng nhập là một đoạn mờ thẳng 400 ms tính theo đồng hồ từ lần vẽ đầu, clip chỉ thấy khoảng 150 ms; đăng nhập sang desktop là một lần cắt trong 1 khung; panel và dock bật ra trong 1 khung, khoảng 1.2 giây sau hình nền. Namespace layer của cosmic-panel `ca20ce3`: `Panel`, `Dock` (`cosmic-panel-config/src/container_config.rs:136`, `:181`).

1. Bản vá `desktop/patches/cosmic-comp/0002`: mỗi hiệu ứng tiến theo từng khung đã vẽ, mỗi khung tối đa 25 ms, nên khung chậm làm hiệu ứng chậm theo chứ không nhảy. Greeter hiện dần 500 ms, đường cong chậm hai đầu. Greeter bỏ quyền nhận phím (`keyboard_interactivity` None) thì mờ đi 350 ms. Compositor của greeter giải mã hình nền trên luồng riêng và dùng nó làm lớp dưới khi greeter đã hiện đủ. Compositor của phiên: `Panel` (neo mép trên) và `Dock` (neo mép dưới) trượt vào 350 ms kèm hiện dần, chỉ ở lần hiện đầu trong 30 giây đầu. Log mỗi khung vào `ochna-comp.log` (tối đa 300 dòng).
2. Bản vá `desktop/patches/cosmic-greeter/0002`: khi greetd báo đã mở phiên, greeter bỏ quyền nhận phím trên mọi surface, chờ 450 ms rồi mới huỷ surface và thoát.
3. `cargo check` cả hai, build release, cài lên P50 bằng `tools/ochna-splash/p50-login.sh install`.
4. P50 lần thử 14: quay 120 khung/giây từ Enter ở menu tới desktop, lấy log bằng `p50-boot-log.sh run14`. Đo bước tăng mỗi khung trong `ochna-comp.log` (tiêu chí 2), clip không có khung đổi đột ngột (tiêu chí 7, 8), thời gian từ Enter tới gõ được mật khẩu (tiêu chí 3).
5. Đối chiếu SPEC.

6. Tối dần khi thoát (tiêu chí 10): cosmic-comp bắt SIGTERM, SIGHUP bằng `sigaction` và self-pipe, phủ lớp đen 400 ms rồi dừng ở 450 ms; cosmic-session dừng compositor trước khi thoát phiên (`desktop/patches/cosmic-session/0002`). Thử trong QEMU bằng `desktop/anim-test.sh` (Log Out), trên P50 cả Log Out, Restart, Power Off.

## Giai đoạn 8 (dựa trên SPEC duyệt 2026-12-11)

1. Đo trước khi sao lưu: `docs/test-runs/run49-stage8-measure.txt`.
2. `tools/ochna-install`: chế độ thay phân vùng riêng, chế độ cả ổ không đổi. Đầu vào khai báo id ổ và sector đầu, số sector, PARTUUID của phân vùng dữ liệu; so với bảng thật. Quyết định nhận hay từ chối là hàm thuần có unit test cho mọi ca của tiêu chí 4.
3. Không ghi vào thiết bị cả ổ: sửa bảng bằng `sfdisk` (bỏ ba phân vùng, thêm ESP và root nằm trước phân vùng dữ liệu), rồi ghi nội dung từng phân vùng của image vào thiết bị phân vùng. Kiểm root kết thúc trước sector đầu của phân vùng dữ liệu trước khi nới filesystem; sau khi cài đúng ba phân vùng.
4. Thử máy ảo: ổ mô phỏng bố cục P50, không khe hở, phân vùng dữ liệu đầy dữ liệu ngẫu nhiên tới sector đầu và cuối; so SHA-256 cả phân vùng. Bài thử phải FAIL với trình cài hiện tại. Mỗi ca từ chối: SHA-256 cả ổ không đổi.
5. Build trong chroot (`tools/ochna-build/chroot-run.sh`); chạy lại `base/install-test.sh`.
6. `ochna-boot`: không thêm dòng Ubuntu khi không có loader.
7. Danh sách cấu hình mang sang (HANDOFF mục 25); chọn công cụ mã hoá; script sao lưu và kiểm SHA-256.
8. Image cài là bản mới nhất của CI, không dùng `out/` cũ.
9. Run sheet đêm cài làm theo được không cần Claude, mọi thứ cần dùng chép sẵn sang SSD SATA; dừng ở cổng xoá.
