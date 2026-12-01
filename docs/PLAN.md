# PLAN giai đoạn 1

Dựa trên: `docs/SPEC.md`, duyệt giai đoạn 1, 2026-11-27.

1. `LICENSE`: GPL-2.0.
2. `kernel/series`: nhánh LTS đang theo (`6.18`).
3. `kernel/config/ubuntu-26.04.config`: cấu hình khởi đầu (Ubuntu 26.04, kernel `7.0.0-43-generic`).
4. `kernel/config/ochna.fragment`: các khoá OchnaOS ghi đè lên cấu hình khởi đầu.
5. `kernel/build.sh [bản|auto]`: tải mã kernel.org, kiểm sha256, ghép cấu hình, `make bindeb-pkg`, ra gói ở `out/`.
6. Build thử ở máy anh (tiêu chí 1), cài vào máy ảo Ubuntu 26.04 (tiêu chí 2).
7. `.github/workflows/kernel.yml`: chạy mỗi tuần và chạy tay; `check` so bản mới nhất với `kernel/status`; có bản mới thì `build`, `nvidia`, `release`; không có thì cập nhật `kernel/status`.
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

## Giai đoạn 6 vòng 1 (dựa trên SPEC duyệt 2026-12-01; chờ anh duyệt tiêu chí 6 và các phụ thuộc mới ở bước 0)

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
