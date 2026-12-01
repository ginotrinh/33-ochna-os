# Ghi chú 2026-11

## 2026-11-27 · hướng đi của dự án · `docs/SPEC.md`

- Anh chốt dựng lại OchnaOS từ kernel theo hướng C, thay cho ISO dựng trên nền Pop!_OS (`32-ochna-os`, vòng 1 tới 3). Lý do: dò lỗi trong lớp desktop của Pop (nút cửa sổ app GTK, Orca tự bật) tốn nhiều công; anh muốn tự kiểm soát.
- Các hướng bị loại: Linux From Scratch (không có trình quản lý gói, vá bảo mật tay), Gentoo (build gói lớn nhiều giờ trên P50), NixOS (cách làm khác hẳn).
- Desktop mới do anh tự thiết kế; phần đã làm ở `32-ochna-os` vòng 3 mang sang khi phù hợp.
- CI chỉ build; kiểm trong máy ảo làm ở máy anh để có lỗi thì vá trước khi cài. P50 chỉ cài khi anh chạy lệnh cập nhật. Lịch CI mỗi tuần.

## 2026-11-27 · 3 câu hỏi giai đoạn 1 · `docs/SPEC.md`

- Nguồn kernel: kernel.org LTS với cấu hình khởi đầu lấy từ Ubuntu 26.04. Lý do em đề xuất: đúng nghĩa tự build kernel, còn cấu hình Ubuntu giúp phần cứng chạy ngay. Phương án bị loại: dùng mã kernel của Ubuntu.
- Phát hành: GitHub Releases ở giai đoạn 1, kho `apt` có ký ở giai đoạn 4. Lý do: giai đoạn 1 chưa cần ký kho bằng GPG.
- Tuần không có bản vá mới: bỏ build, ghi file trạng thái. Lý do: repo công khai 60 ngày không hoạt động thì GitHub tự tắt lịch chạy.
- Anh duyệt giai đoạn 1 cùng ngày, kèm yêu cầu rút gọn SPEC.

## 2026-11-27 · giới hạn GitHub Actions · CI

Đọc trên docs.github.com, 2026-11-27:
- Repo công khai: runner chuẩn "free and unlimited"; Linux 4 CPU, 16 GB RAM, 14 GB SSD.
- Repo riêng tư (gói Free): 12 USD mỗi tháng (khoảng 2000 phút Linux, em tự chia, tài liệu không ghi số phút); Linux 2 CPU, 8 GB RAM, 14 GB SSD; 500 MB lưu artifact.
- Mỗi job tối đa 6 giờ; lịch chạy ngắn nhất 5 phút; repo công khai 60 ngày không hoạt động thì lịch chạy tự tắt.
- ISO (khoảng 30 GiB chỗ build ở vòng 2, ước tính) không vừa 14 GB SSD: ISO build ở máy anh.

## 2026-11-27 · tra dự án mã nguồn mở (luật 29 của gaos) · CI

Tra bằng `gh search repos` (`bindeb-pkg`, `kernel build actions deb`, `custom kernel ubuntu workflow`) và đọc workflow:
- `damentz/liquorix-package` (356 sao, GPL-2.0): `build-test.yml` chỉ chạy tay ("Kernel builds take too long for every push, Jenkins builds the releases"); bước đầu dọn đĩa (`mathio/gha-cleanup`); build theo ma trận bản Debian và Ubuntu; ký gói GPG. Ý mượn: dọn đĩa trước khi build, ma trận theo bản Ubuntu, ký gói.
- `EmbeddedAndroid/kbuild-deb` (1 sao): Action đóng gói bằng `make bindeb-pkg`; quá ít người dùng để dựa vào.
- `pop-os/linux`, `zen-kernel/zen-kernel`: không có `.github/workflows` công khai.
- Kết luận: chưa thấy dự án lớn build kernel mỗi tuần hoàn toàn trên runner miễn phí của GitHub; thời gian build trên máy 4 CPU phải đo (tiêu chí 4).

## 2026-11-27 · luật viết file của repo · `CLAUDE.md`

- Anh đặt luật: file trong repo chỉ chứa nội dung hiện hành, câu ngắn, không diễn giải, không lý do; diễn giải và lý do ghi vào `logs/`. Đã rút gọn `CLAUDE.md`, `docs/SPEC.md`, `HANDOFF.md`, `.gitignore`, `kernel/README.md`; phần diễn giải chuyển vào file này.
- License: repo công khai chưa có license nên người khác chỉ xem được; chọn khi biết repo chứa gì (kernel GPL-2.0; WhiteSur, apple_cursor GPL-3.0 nếu mang sang).

## 2026-11-27 · comment trong mã · `CLAUDE.md` luật 10

- Luật 1 (không nêu lý do) đụng khuôn comment 4 dòng ticket, BUG, FIX, WHY trong luật chung của anh. Anh chọn: comment trong mã chỉ giữ ticket ID và mô tả ngắn; BUG, FIX, WHY ghi ở file này kèm ticket ID, để tra ngược từ mã sang lý do.

## 2026-11-27 · license · `LICENSE`

- Anh chọn GPL-2.0 cho cả repo. Không license nào chặn được việc xem hay clone repo công khai (điều khoản GitHub cho phép xem và fork); license chỉ quyết người khác được dùng lại thế nào. GPL-2.0 khớp với kernel, phần chiếm nhiều nhất của repo.

## 2026-11-27 · OCHNA-K1 · `kernel/build.sh`, `kernel/config/`

- Nhánh kernel: 6.18 longterm, bản mới nhất là 6.18.65 (kernel.org `releases.json`, đọc 2026-11-27). Ubuntu 26.04 chạy 7.0; 6.18 cũ hơn một nhánh lớn nhưng được vá dài hạn. Muốn theo nhánh mới hơn thì sửa `kernel/series`.
- Cấu hình khởi đầu: `/boot/config-7.0.0-43-generic` của máy anh. Ghép sang 6.18 bằng `merge_config.sh` rồi `make olddefconfig`: khoá không có trong 6.18 bị bỏ, khoá mới lấy mặc định.
- `SYSTEM_TRUSTED_KEYS`, `SYSTEM_REVOCATION_KEYS` để rỗng: cấu hình Ubuntu trỏ tới `debian/canonical-certs.pem`, file chỉ có trong mã kernel của Ubuntu, build mã kernel.org sẽ lỗi.
- Tắt `DEBUG_INFO`, BTF: giảm dung lượng build và gói, vừa ổ 14 GB của runner (ước tính, chưa đo). Hệ quả: công cụ eBPF cần BTF (bpftrace với kiểu dữ liệu kernel) không chạy được.
- Ký module giữ bật, khoá ký sinh mới mỗi lần build (`certs/signing_key.pem`, không vào git). `MODULE_SIG_FORCE` tắt, nên module DKMS không ký (NVIDIA) vẫn nạp được, kernel đánh dấu tainted.
- Kiểm tarball bằng `sha256sums.asc` của kernel.org; chưa kiểm chữ ký GPG của file đó.

## 2026-11-27 · OCHNA-K2 · `.github/workflows/kernel.yml`

- Build trong container `ubuntu:26.04` để trình biên dịch khớp với nền Ubuntu 26.04; runner chỉ có `ubuntu-24.04`.
- Dọn đĩa runner bằng `rm` trực tiếp thay cho action ngoài (ý từ `damentz/liquorix-package`).
- NVIDIA: P50 dùng Quadro M1000M (Maxwell), driver mở `-open` cần Turing trở lên, nên test `nvidia-dkms-580` bản đóng. Bước cài `|| true` vì postinst gọi DKMS cho kernel của runner và lỗi; `dkms build` ngay sau đó mới là phép thử.
- Tuần không có bản mới: job `check` ghi ngày vào `kernel/status` rồi commit, để repo có hoạt động (GitHub tắt lịch sau 60 ngày không hoạt động).
- Chưa chạy thật: thời gian build trên runner 4 CPU, dung lượng đĩa, việc `nvidia-dkms-580` có trong kho mặc định của image `ubuntu:26.04`.
- Sửa sau review: `build.sh` kiểm thêm `DEBUG_INFO_NONE=y` và BTF tắt sau `olddefconfig` (cấu hình lệch thì dừng sớm, không để CI build kèm debug info rồi hết đĩa); bước ghi ngày bỏ qua khi không đổi gì (chạy lại cùng ngày không lỗi); hai bước push rebase trước (job release push sau vài giờ, main có thể đã có commit mới); thêm `libdw-dev`, `gawk` theo `Build-Depends-Arch` của `scripts/package/mkdebian` bản 6.18.65.
- Đã chạy ở máy anh: tải và kiểm sha256 6.18.65 đạt; `merge_config.sh` ra `DEBUG_INFO_NONE=y`, BTF tắt. Chưa chạy `olddefconfig` và build vì máy thiếu `bison flex libssl-dev libelf-dev libdw-dev dwarves gawk debhelper`.

## 2026-11-27 · OCHNA-K3 · `kernel/config/ochna.fragment`, `kernel/build.sh`

- Anh chốt: driver và giao diện mới viết bằng Rust. Lõi kernel vẫn là C (cần gcc); Rust chỉ dùng cho module, gọi sang C qua lớp abstractions và bindgen.
- Giữ `CONFIG_RUST=y` và cài toolchain (`rustc` 1.93.1, `rust-src`, `bindgen` 0.72.1, `libclang-dev`, kho Ubuntu 26.04), vì thiếu `rustc` thì `olddefconfig` âm thầm tắt Rust; `build.sh` dừng nếu `CONFIG_RUST=y` không còn.
- Driver Rust có sẵn trong 6.18.65: `nova-core`, `nova` (NVIDIA có GSP, Turing trở lên, em suy luận chưa kiểm), `tyr` (Arm Mali), binder Android, `rnull`, PHY, firmware loader. Phần cứng P50 (Intel HD 530, Quadro M1000M Maxwell, iwlwifi, NVMe) đều dùng driver C.
- Module Rust ngoài cây kernel phải build bằng đúng bản `rustc` đã build kernel; máy anh và CI cùng lấy `rustc` từ kho Ubuntu 26.04.

## 2026-11-27 · ưu tiên Rust · `CLAUDE.md` luật 11

- Anh chốt: ưu tiên Rust cho mã mới, chỉ sang C khi Rust không làm được (vd lõi kernel, driver chưa có abstractions Rust).
- Anh chốt: chưa push; push khi kernel boot được và chạy ổn trong VM, vì push là bật lịch CI và đăng Release công khai.
- Build lần 1 dừng ở bước kiểm: `olddefconfig` tắt `CONFIG_RUST`. Nguyên nhân (`init/Kconfig` 6.18.65): `RUST` cần `!MODVERSIONS || GENDWARFKSYMS`, mà `GENDWARFKSYMS` cần `DEBUG_INFO`, đã tắt để tiết kiệm đĩa. Chọn tắt `MODVERSIONS` (kiểm phiên bản ký hiệu khi nạp module): module DKMS luôn build bằng headers của chính kernel này nên rủi ro thấp; phương án bị loại: bật lại debug info (build và gói lớn hơn, đĩa runner 14 GB), bỏ Rust (trái luật 11).

## 2026-11-27 · OCHNA-K4 · `kernel/vm-test.sh`

- Anh chốt: giai đoạn 1 thử kernel trên image cloud Ubuntu 26.04 (bàn thử, không phải nền OchnaOS). Lý do: chỉ kernel thay đổi, boot lỗi thì khoanh ngay vào kernel. Giai đoạn 2 đổi sang rootfs `debootstrap` của mình.

## 2026-11-27 · OCHNA-K5 · `kernel/build.sh`

- Build lần 2 ở máy anh: 1:25:35 với 8 luồng, RAM tối đa 1.8 GB, thư mục `build/` 6.7 GB; gói image 111 MB, headers 10 MB.
- Gói ghi maintainer là user và tên máy build (`scripts/package/mkdebian` dòng 137 tới 145), `uname -v` ghi user và host. Đặt tên trung tính để Release công khai không mang tên máy; `.invalid` là tên miền dành riêng, không gửi thư được.

## 2026-11-27 · kết quả `kernel/vm-test.sh` · `docs/SPEC.md` tiêu chí 2

- 4 PASS, 46 module nạp, 8 dòng dmesg mức err: 6 dòng `I/O error, dev fd0` (QEMU giả lập ổ mềm không có đĩa, không liên quan kernel) và 2 dòng `systemd: bpf-restrict-fs: Failed to load BPF object: No such process`.
- `bpf-restrict-fs` là chương trình BPF LSM của systemd thực thi `RestrictFileSystems=`. Em suy luận (chưa kiểm) lỗi do tắt BTF: libbpf cần `/sys/kernel/btf/vmlinux`, không có thì trả `ESRCH`. Hệ quả: dịch vụ khai `RestrictFileSystems=` chạy không có lớp chặn đó. Tiêu chí 1 mới đạt nửa ở máy anh (`build.sh` exit 0, 1:25:35), còn CI.

## 2026-11-28 · OCHNA-K6 · đo build có BTF

- Build có BTF (DWARF5, BTF, BTF module, bỏ gói dbg): 1:49:07 (không BTF 1:25:35, +27%), RAM tối đa 1.9 GB, đỉnh `build/` 32.8 GB (không BTF 6.7 GB); gói image 125 MB (111), headers 11 MB (10).
- 32 GB gồm: `.o` 17 GB, `.ko` 9.4 GB, `debian/` 0.7 GB, `vmlinux` 0.45 GB; gần hết là DWARF trong file object.
- `kernel/vm-test.sh`: 4 PASS; hết 2 dòng `bpf-restrict-fs`, còn 6 dòng `fd0`. Đã kiểm: lỗi `bpf-restrict-fs` do thiếu BTF.
- 32.8 GB không vừa 14 GB SSD tài liệu GitHub ghi cho runner chuẩn.

## 2026-11-28 · OCHNA-K7 · đo build có BTF và nén zstd

- 1:46:13 (BTF không nén 1:49:07); đỉnh `build/` 22.97 GiB (BTF không nén 31.3 GiB, không BTF 6.7 GiB, cùng đơn vị GiB); gói image 125 MB, headers 11 MB, không đổi.
- Cây build: `.o` 10.9 GiB (17), `.ko` 6.0 GiB (9.4), `vmlinux` 233 MB (449). Nén chỉ giảm khoảng 27%.
- `vmlinux` có `.BTF` và `.BTF_ids` (pahole đọc được DWARF nén). `kernel/vm-test.sh`: 4 PASS, không còn `bpf-restrict-fs`.
- Vẫn quá 14 GB SSD tài liệu GitHub ghi; chưa đo dung lượng trống thật của runner.

## 2026-11-28 · OCHNA-K8 · `.github/workflows/kernel.yml`

- Anh chọn: push, tạm tắt lịch tuần, chạy tay một lần để đo đĩa thật của runner (bản build BTF + zstd cần 23 GiB ở máy anh, tài liệu GitHub ghi 14 GB). Job build in `df` trước, sau dọn đĩa, và đỉnh dùng đĩa lấy mẫu mỗi 60 giây, kể cả khi build hỏng. Lần chạy tay vẫn đăng Release nếu build và NVIDIA đạt.

## 2026-11-28 · OCHNA-K9 · lần chạy CI đầu `46056804098`

- Runner `ubuntu-24.04`: `/` 145 GB, trống 85 GB, sau dọn đĩa 110 GB; build dùng đỉnh 60234 MiB trên `/` (từ khoảng 35 GB, tức khoảng 24 GB cho build). Con số 14 GB trong tài liệu GitHub không phải dung lượng trống thật. Build 1:35:37 (máy anh 1:46:13).
- Job `nvidia` hỏng: `dkms build` exit 2, log CI không in `make.log`. Cùng gói `nvidia-dkms-580` 580.178.04 build đạt trong máy ảo chạy kernel `-ochna` (rc 0), nên lỗi nằm ở môi trường container, chưa biết thiếu gì. Sửa: in 80 dòng cuối `make.log` khi hỏng, chạy lại.

## 2026-11-28 · OCHNA-K10 · `kernel/build.sh`

- Run `46069444033`: build 2:00:04, `nvidia` hỏng vì `objtool` trong gói headers báo `libelf.so.1: cannot open shared object file`. Gói `linux-headers` do `bindeb-pkg` sinh không khai `Depends` (`scripts/package/mkdebian` 6.18.65), mà `objtool`, `sign-file` và vài công cụ khác liên kết động tới `libelf.so.1`, `libcrypto.so.3`, `libz.so.1`, `libgcc_s.so.1`, `libc.so.6` (đọc bằng `readelf -d`). Máy ảo cloud image có sẵn các thư viện đó nên build đạt; container tối giản và nền `debootstrap` tối giản thì không.
- Sửa: `build.sh` thêm `Depends: libc6, libelf1t64, libssl3t64, zlib1g, libgcc-s1` vào gói headers trước khi build (sửa `mkdebian` trong cây mã đã giải nén, có kiểm chỗ neo). Phương án bị loại: cài `libelf1t64` riêng trong bước test CI (che lỗi, nền tối giản vẫn dính).

## 2026-11-28 · run `46082094150`

- Cả 4 job đạt: build 1:25:47, đỉnh `/` 56947 MiB; nvidia build ra `nvidia.ko`; Release `v6.18.65-ochna` có 3 file; bot commit `kernel/status` (`e38a638`). Thời gian build trên runner dao động 1:25 tới 2:00 qua 3 lần chạy.

## 2026-11-28 · OCHNA-K12 · lịch tuần

- Anh duyệt bật lại lịch sau lần chạy tay đạt (`46082094150`). Lần chạy theo lịch đầu tiên: thứ Hai 2026-11-30 02:00 UTC; 6.18.65 đã có trong `kernel/status` nên nếu chưa có bản vá mới thì chỉ ghi ngày kiểm.

## 2026-11-28 · SPEC giai đoạn 2 (chờ duyệt) · `docs/SPEC.md`

- Anh chốt theo đề xuất: `mmdebstrap` 1.5.7 (không cần root, nhanh hơn `debootstrap`, sau này chạy được trên CI), `systemd-boot` 259.9 (gọn, ít cấu hình; GRUB bị loại vì nền tối giản), NetworkManager (desktop và Wi-Fi P50 ở giai đoạn 3 cần), chỉ console.
- Tiêu chí 4 (không có kernel Ubuntu): `apt` có thể kéo `linux-image-generic` qua gói meta; nền phải chặn để kernel OchnaOS không bị thay.
- Tiêu chí 5 (NVIDIA): gói headers giai đoạn 1 đã khai `Depends` (`OCHNA-K10`), image tối giản là phép thử thật cho việc đó.
- Dựng image trên CI để sang giai đoạn 4, cùng đợt đóng gói.

## 2026-11-28 · PLAN giai đoạn 2 · `docs/PLAN.md`

- Không root: `mmdebstrap --mode=unshare` (máy có `apparmor_restrict_unprivileged_userns=1`, Ubuntu cho phép riêng `/usr/bin/mmdebstrap` qua profile); `mke2fs` 1.47.2 nhận tar ở `-d` nên giữ đúng chủ sở hữu file mà không cần giải nén bằng root; ESP dựng bằng `mtools`.
- Không cài gói `systemd-boot` (postinst gọi `bootctl install`, cần ESP thật lúc dựng); chỉ lấy `systemd-boot-efi` và tự viết mục loader. Hệ quả: kernel mới cài bằng `apt` chưa tự vào ESP; việc đó để lệnh cập nhật ở giai đoạn 4.
- Không nướng khoá vào image: xoá khoá host `ssh` sau khi dựng, tạo lại lúc boot; tài khoản thử dùng credential systemd `ssh.authorized_keys.root` (`/usr/lib/tmpfiles.d/provision.conf`) truyền lúc chạy máy ảo. Đăng nhập console kiểm bằng dấu nhắc `login:` trên cổng serial và đăng nhập `ssh` bằng khoá thử.
- Firmware: Ubuntu 26.04 tách `linux-firmware` thành gói nhỏ; lấy `linux-firmware-intel-wireless` (Wi-Fi) và `linux-firmware-intel-graphics` (HD 530).

## 2026-11-28 · OCHNA-B3 · `.github/workflows/base.yml`, `docs/SPEC.md`

- Anh ở xa, máy không có `mmdebstrap` và không có `sudo` không cần mật khẩu, Tailscale đăng xuất. Anh chọn: dựng image trên GitHub Actions (container `ubuntu:26.04` chạy `--privileged`, `mmdebstrap` chế độ `root`), tải artifact về máy anh và chạy `base/vm-test.sh` (chỉ cần QEMU, KVM). SPEC đổi: thêm mục 4 "Cái gì", bỏ "dựng image trên CI" khỏi ngoài phạm vi; anh duyệt cùng ngày. Tiêu chí 1 (dựng không cần `sudo` ở máy anh) vẫn chờ anh cài `mmdebstrap`.
- Phương án bị loại: chạy `mmdebstrap` giải nén từ `.deb` ở chế độ `fakechroot` (profile AppArmor chỉ cho đường dẫn `/usr/bin/mmdebstrap` dùng user namespace; `fakechroot` hay hỏng ở maintainer script).

## 2026-11-28 · OCHNA-B4 · `base/build.sh`

- Run `46110726244` hỏng sau 23 giây: `api.github.com` trả 403 cho runner (gọi không token; em đoán do giới hạn lượt gọi dùng chung theo IP runner, chưa kiểm). Sửa: lấy bản kernel từ `kernel/status`, tải thẳng `SHA256SUMS` và các file nó liệt kê từ `releases/download/v<bản>-ochna/`; không cần API, bản tải luôn khớp bản CI đã phát hành. Đã thử đoạn tải ở máy anh: 2 file khớp sha256.
- Run `46110857840`: rootfs dựng xong trong 54.5 giây (`mmdebstrap` root mode), 3 bước kiểm khoá và mật khẩu đạt; `mkfs.ext4 -d <tar>` hỏng "you need libarchive to be able to process tarballs": `mke2fs` nạp `libarchive` lúc chạy (dlopen), gói `e2fsprogs` không kéo nó theo. Sửa: thêm `libarchive13t64` vào workflow, ghi vào dòng Needs của `build.sh`.
- Run `46111043181`: `mkfs.ext4 -d` hỏng "Pathname can't be converted from UTF-8 to current locale" (container chạy locale POSIX, rootfs có tên file UTF-8). Sửa: `build.sh` đặt `LC_ALL=C.UTF-8` (glibc luôn có sẵn locale này), áp cho mọi máy chạy script.
- Run `46111220122` đạt: dựng 79 giây, rootfs tar 1.2 GB, qcow2 1.33 GB, 205 gói. Máy ảo boot qua OVMF và `systemd-boot` vào `6.18.65-ochna`, NetworkManager chạy, khoá host ssh tạo ở lần boot đầu, serial hiện `ochna login:`; nhưng `ssh.socket` không được bật (chỉ có `sshd-unix-local.socket`), nên test không vào được. Sửa: bật `ssh.socket` trong hook `systemctl enable`.
- Run `46113114796`: `ssh.socket` bị systemd bỏ để phá vòng thứ tự `ssh.socket` → `ochna-ssh-hostkeys.service` → `basic.target` → `sockets.target` → `ssh.socket` (unit của em có `Before=ssh.socket` và phụ thuộc mặc định `After=basic.target`). Sửa: chỉ `Before=ssh.service`; socket nhận kết nối, sshd chạy khi có kết nối, lúc đó khoá đã tạo. Credential `ssh.authorized_keys.root` đã được systemd nhận (serial log).
- Run `46114942983`: ssh nhận TCP nhưng không có banner. `debugfs` trên image (không root): `ssh.socket` đã bật, Ubuntu có sẵn `sshd-keygen.service`; `/usr/lib/NetworkManager/conf.d/10-globally-managed-devices.conf` của Ubuntu đặt `unmanaged-devices=*,except:type:wifi,...` (Ubuntu giao Ethernet cho netplan), `/etc/netplan` rỗng, nên máy ảo không có địa chỉ. Sửa: file cùng tên ở `/etc/NetworkManager/conf.d/` với `unmanaged-devices=none` (file ở `/etc` che file ở `/usr/lib`).
- Run `46117066579` (dựng 71 giây, qcow2 1.33 GB, 205 gói) + `base/vm-test.sh`: 10 PASS, dmesg 0 dòng lỗi. Tiêu chí 2 tới 6 đạt; tiêu chí 1 còn chờ dựng không `sudo` ở máy anh. Chuỗi lỗi đã sửa trên đường: API 403, thiếu `libarchive`, locale, `ssh.socket` chưa bật, vòng thứ tự với `ssh.socket`, NetworkManager không quản lý Ethernet.

## 2026-11-28 · hướng giai đoạn 3, 4 · `HANDOFF.md`

- Anh muốn desktop kiểu Windows 7 glass liquid theo `gino-style.css` (token Aero: nền xanh có vệt màu, kính `blur(22px) saturate(185%)`, bóng giọt nước, viền sáng, nút kính, bo 26/20px, Roboto Condensed + Lora, sáng và tối).
- Blur cần compositor: cosmic-comp mới có bản nháp `ext-background-effect-v1` (PR 2179, tháng 3/2026, chưa thấy merge); niri 26.04 đã có blur qua cùng giao thức; GNOME 51 Mutter và Plasma 6.7 cũng có (tra web 2026-11-28, nguồn tin thứ cấp).
- Đường cập nhật kernel: kernel.org là nguồn phụ thuộc duy nhất của kernel; CI, Release, cài gói, DKMS do mình giữ; còn thiếu chép vào ESP (4a) và kho `apt` (4b, anh để sau 4a).

## 2026-11-28 · SPEC giai đoạn 3 vòng 1 và 4a (chờ duyệt văn bản)

- Anh chốt: COSMIC nhưng tên hiển thị `ochna-aero`; nút cửa sổ bên trái, tròn, màu ochna-aero; dock kiểu macOS, màu và hành vi Windows 7; icon kiểu Windows, đổi được; mặc định sáng như gino-style; theme dạng module, đặt icon hay wallpaper đúng chỗ thì hiện danh sách chọn. Duyệt hướng 4a.
- Em hiểu "hành vi Windows 7" của dock là đèn sáng app đang chạy và xem trước cửa sổ khi rê chuột; anh sửa nếu khác.
- Đổi tên chỉ ở chữ người dùng thấy; đổi tên crate và gói upstream sẽ tách khỏi bản vá của System76, mỗi lần cập nhật phải gộp tay.
- Rủi ro đã biết: nút bên trái cho app GTK là chỗ vòng 3 (`32-ochna-os`) chưa giải được (`cosmic-settings-daemon` ghi `button-layout` mỗi lần đăng nhập, bản vá đã soạn chưa build). Kính mờ phụ thuộc bản nháp `ext-background-effect-v1` của cosmic-comp.
- 4a cần bản kernel thứ hai để thử: chạy tay workflow `kernel` với `version` là bản 6.18.y khác.
- Anh duyệt SPEC giai đoạn 3 vòng 1 và 4a, bỏ phần xem trước cửa sổ của dock.
- Gói System76: image nền hiện không có gói nào của System76 (toàn kho Ubuntu cộng kernel OchnaOS). Desktop sẽ dựa trên mã COSMIC ở `github.com/pop-os` (cosmic-comp, cosmic-panel, cosmic-settings, cosmic-greeter, cosmic-session, libcosmic và các app), Ubuntu 26.04 không có trong kho; mình tự build từ mã nguồn như vòng 3 đã build 8 gói. Phụ thuộc còn lại: mã nguồn và nhịp phát hành của System76, không phụ thuộc kho `apt` của họ.
- Giấy phép: phần lớn mã COSMIC là GPL-3.0; bản vá cho mã đó phải theo GPL-3.0, khác GPL-2.0 của repo; cần anh chốt cách ghi license cho thư mục desktop.

## 2026-11-28 · OCHNA-U2 tới U4 · giai đoạn 4a

- `esp-sync` đồng bộ theo trạng thái (không theo sự kiện): đọc kernel đang có trong `/boot`, giữ 3 bản mới nhất trên ESP, mặc định bản số cao nhất (`sort -V`). Chọn cách này để ba hook (cài, gỡ, dựng lại initrd) cùng gọi một lệnh, chạy lại bao nhiêu lần cũng ra cùng kết quả. Bỏ qua khi `/boot/efi` chưa mount (lúc dựng image trong chroot).
- Thử: kernel 6.18.64 build trên CI với `publish=false` (không Release, không đổi `kernel/status`), image dựng bằng kernel đó (`kernel_run`), rồi cập nhật lên 6.18.65 qua `apt`. 6 PASS. Mỗi bản chiếm 78 MiB trên ESP 512 MiB khi chưa cài NVIDIA; initrd có thể lớn hơn khi có thêm module, chưa đo.
- Anh duyệt: thư mục `desktop/` dùng `LICENSE` GPL-3.0 riêng (bản vá cho mã COSMIC GPL-3.0).

## 2026-11-28 · OCHNA-D1 · `desktop/`

- `desktop/LICENSE` GPL-3.0 (anh duyệt): bản vá cho mã COSMIC theo giấy phép của mã đó.
- 22 thành phần COSMIC ghim theo commit submodule của `pop-os/cosmic-epoch` tag `epoch-1.11.0` (Release mới nhất, 2026-10-20; tag `epoch-1.12.0` có nhưng chưa thành Release). Bỏ: store, player, viewer, initial-setup, osk, monitor, edit, sound-theme, simple-wrapper (chưa cần cho vòng 1).
- Build: mỗi thành phần một job CI song song trong `ubuntu:26.04`, `apt-get build-dep` theo `debian/control`, `just vendor` nếu có, `dpkg-buildpackage -b`. Lấy mã ở GitHub theo commit, không dùng kho `apt` của Pop.
- Run `46142244069`: 19/22 đạt lần đầu. Hỏng: `pop-launcher` (repo thật là `pop-os/launcher`, theo `.gitmodules` của cosmic-epoch), `cosmic-osd` (build-dep `cosmic-randr` là thành phần mình tự build, kho Ubuntu không có), `xdg-desktop-portal-cosmic` (`just vendor` đòi `SOURCE_DATE_EPOCH`). Sửa: cột repo trong `components.txt`; `build-deps.txt` cho phụ thuộc giữa các thành phần, build trước trong cùng job rồi cài; `SOURCE_DATE_EPOCH` lấy thời điểm commit.
- Run `46144578124`: `pop-launcher`, `cosmic-osd` đạt; `xdg-desktop-portal-cosmic` còn đòi `SOURCE_GIT_HASH` (justfile chạy `sh -u`). Sửa: đặt bằng commit đã ghim.
- Cả 22 thành phần build đạt (3 run sửa lỗi). Run đủ bộ 46146485629 để có một bộ gói đồng bộ cho image.
- Tiêu chí 1 giai đoạn 2 đạt: `base/build.sh` ở máy anh không `sudo`, `mmdebstrap` chế độ `unshare` qua profile AppArmor của Ubuntu, 1:51.85 (CI 71 tới 112 giây). Dựng trong worktree riêng để không đè `out/` của chuỗi image desktop đang chạy; chưa chạy `vm-test` trên bản dựng cục bộ (máy ảo của chuỗi desktop đang dùng cổng 2234).
- Run base `46148115860` (desktop run `46146485629`): cài gói desktop hỏng vì `cosmic-settings-daemon` Depends `adw-gtk3`, gói Pop không có trong kho Ubuntu 26.04 (các dòng `qalc`, `libgbm1`... là hệ quả kéo theo, Ubuntu có đủ). Sửa: thêm `pop-os/adw-gtk3` (LGPL-2.1, có `debian/`) vào `components.txt`, ghim commit `master` 2026-11-28 vì không nằm trong submodule của cosmic-epoch. Giai đoạn theme sẽ thay bằng GTK theme ochna-aero.
- Base run `46150374437`: thiếu tiếp `pop-sound-theme`. Quét một lượt Depends của 25 gói đã build so với kho Ubuntu 26.04 (`tmp` script, `apt-cache` trên máy anh): chỉ thiếu `cosmic-osk`, `pop-fonts`, `pop-sound-theme`. Sửa: thêm `cosmic-osk` (submodule epoch); bản vá `debian/control` bỏ `pop-fonts` ở `cosmic-session` (ochna-aero dùng font riêng) và thay `pop-sound-theme` bằng `sound-theme-freedesktop` ở `cosmic-settings-daemon` (`pop-sound-theme` không có `debian/` ở `pop-os/cosmic-sound-theme`).

## 2026-11-28 · cách theo upstream COSMIC

- Anh chốt: fork mềm, theo upstream theo nhịp của mình (đổi commit ghim trong `desktop/components.txt` khi có Release `epoch` mới, CI build, sửa bản vá không áp được, thử trong máy ảo rồi mới dùng). Tên hiển thị ochna-aero, tên gói và crate giữ `cosmic-*` để bản vá áp thẳng.
- Tuỳ biến chia 3 lớp, ưu tiên lớp thấp: (1) cấu hình mặc định (màu, bo góc, font, sáng tối, vị trí và cỡ panel, dock, danh sách applet) ghi thành file, không vá mã; (2) applet hay app riêng là gói riêng của mình; (3) bản vá mã cho thứ cấu hình không làm được (nút tròn bên trái, kính mờ, đèn sáng dock). Lớp 3 càng ít thì mỗi lần theo upstream càng rẻ.
- Base run `46152767613` (desktop run `46151070225`) đạt: 448 gói, qcow2 2.5 GB, dựng 215 giây, `vm-test` 9 PASS, dmesg 0. `cosmic-greeter.service` hỏng: `greetd` báo "PAM error reading PAM configuration file" vì `/etc/pam.d/greetd` có `@include login` mà gói `login` chưa cài (biến thể `apt` của `mmdebstrap` không kéo nó); `pam_gnome_keyring.so` thiếu dù `/etc/pam.d/cosmic-greeter` gọi; thiếu `/etc/default/locale`. Đọc bằng `debugfs` trên image (`stat` của debugfs luôn thoát 0, phải grep "File not found"). Sửa: `login` vào nền, `desktop/packages.txt` (gói Ubuntu riêng cho desktop: `libpam-gnome-keyring`, `gnome-keyring`), file locale.
- Base run có desktop (sau `OCHNA-D5`): `cosmic-greeter.service` active, chạy `cosmic-comp`, `cosmic-greeter`, `cosmic-osk`; chụp màn hình qua QEMU monitor (`-device virtio-vga`, `screendump`) ra màn đăng nhập COSMIC mặc định, tối, chưa có user nên chỉ có ô mật khẩu. Còn: `pam_env` vẫn báo thiếu `/etc/default/locale` dù đã thêm vào `rootfs/` (chưa rõ vì sao, cần kiểm); greeter báo "Failed to create watcher for com.system76.CosmicTheme.*" vì chưa có cấu hình mặc định, sẽ có khi làm theme.
- Đăng nhập vào desktop đạt: user thử `ochna` tạo qua ssh (khoá thử truyền bằng credential), mật khẩu gõ vào greeter bằng `sendkey` của QEMU monitor; phiên `seat0` của uid 1000, chạy `cosmic-session`, `cosmic-comp`, `cosmic-panel`, dock, applet, launcher. Desktop mặc định tối, chưa có hình nền. Script giữ lại ở `desktop/login-test.sh`.
- `/etc/default/locale` có trong image (root 0644) nhưng `pam_env` vẫn báo không mở được 3 lần mỗi lần boot; giả thuyết "file thiếu" đã bị bác. Chưa chặn việc gì, để mở.

## 2026-11-28 · OCHNA-D7 · theme ochna-aero lớp 1 (`desktop/theme/`)

- Gói riêng `ochna-aero-theme` (arch all) thay cho chép đè vào mã nguồn cosmic-settings, cosmic-bg: gói upstream mang version `1.11.0`, đổi file mặc định bên trong mà không đổi version thì đường cập nhật apt (4b) không giao được; gói riêng build vài giây, thử trên máy ảo không cần chạy lại CI desktop.
- File mặc định do cosmic-settings (Theme, Builder, Mode) và cosmic-bg (`CosmicBackground/v1/all`) sở hữu: preinst `dpkg-divert --rename` mọi file gói ship, bản upstream thành `<file>.cosmic`; postrm gỡ diversion. Không divert thì lần cài lại gói upstream ghi đè im lặng.
- Theme đang chạy đọc khoảng 40 khoá tính sẵn ở `CosmicTheme.Light/v2`, không đọc Builder. Tool Rust `ochna-theme` dùng `cosmic-theme` của libcosmic `430f3d48` (rev trong `Cargo.lock` của cosmic-settings ở commit ghim) gọi `ThemeBuilder::build`, nên ra đúng giá trị cosmic-settings sẽ ghi. Bộ khoá sinh ra là tập lớn hơn bộ file tĩnh của cosmic-settings (thêm `list_button`, `frosted_maximized_apps`).
- Font giao diện và bộ icon nằm ở `com.system76.CosmicTk/v1` (`interface_font`, `icon_theme`), không gói nào ship; Builder ở bản ghim không có khoá `font` (khác bản xuất vòng 3 của `32-ochna-os`).
- Roboto Condensed: gói Ubuntu `fonts-roboto-unhinted`, family `Roboto Condensed` (fc-scan, width 100, stretch Normal). Lora không dùng: COSMIC chỉ có font giao diện và font mono, không có font tiêu đề.
- Hình nền `ochna-aero.png` 3840x2160 do tool vẽ từ `theme.ron` (gradient dọc và 3 đốm màu theo `--page-bg` của gino-style), không có file ảnh trong git. `filter_by_theme: false` để chỉ cần một file `all`.
- `frosted: true` bật `frosted_panel`, `frosted_applets`, `frosted_system_interface`; kính mờ thật là tiêu chí 5 (vá cosmic-comp), cấu hình này chưa tính.
- Thử trên máy ảo (image base run `46152767613` cộng deb cài qua ssh): greeter, panel, dock, cửa sổ Settings hiện nền sáng, màu nhấn `#1559A8`, font Roboto Condensed, bo góc. Cài lại `cosmic-settings`, `cosmic-bg`: `is_dark` vẫn `false`, hình nền vẫn `ochna-aero.png`, 67 diversion; gỡ gói: `is_dark` về `true`, 0 diversion.
- Màn đăng nhập của tài khoản chưa đăng nhập lần nào vẫn nền xám: greeter lấy hình nền theo state của user (`/etc/skel/.local/state/cosmic/...`, phát hiện ở vòng 3), chưa làm.
- Dock còn vài icon bánh răng xám (app thiếu icon trong bộ `Cosmic`); thuộc tiêu chí 6 và 7 (bộ icon kiểu Windows).
- CI: workflow `base` khi có `desktop_run` thì cài cargo trong container, chạy `desktop/theme/build.sh`, chép deb vào cùng thư mục gói desktop.

## 2026-11-28 · OCHNA-D8 · tên ochna-aero thay COSMIC

- Chữ COSMIC người dùng thấy nằm ở 3 chỗ: Name, Comment của file `.desktop` (gồm session `cosmic.desktop` mà greeter hiện), và file dịch `.ftl` nhúng vào binary lúc build (i18n-embed). Đổi bằng `sed` trên mã nguồn sau bước vá, trước khi build, mọi ngôn ngữ; không viết bản vá từng file vì cosmic-settings riêng đã đổi 80 file.
- Giữ nguyên định danh: `DesktopNames`, `OnlyShowIn`, `Categories`, `X-COSMIC-*`, biến `COSMIC_*`. Đổi `DesktopNames` sẽ đổi `XDG_CURRENT_DESKTOP`, làm portal và mục `OnlyShowIn=COSMIC` hỏng.
- Thử trên mã cosmic-session, cosmic-files, cosmic-settings ở commit ghim: còn lại 0 chỗ ngoài các khoá định danh trên.
- Gói build lại vẫn version `1.11.0`; khi làm 4b cần thêm revision của OchnaOS để apt giao được.
- Base run `46165569051` (desktop run `46163672079`): session greeter thành `ochna-aero`, tên app đã đổi; còn sót trong binary: chữ dính hậu tố hay gạch nối (`Non-COSMIC` tiếng Anh ở cosmic-settings, `COSMICin` tiếng Phần Lan), và bản dịch của crate vendor (cosmic-term nhúng `.ftl` của cosmic-files: `COSMIC Files`). Sửa: luật `.ftl` nới cho phép gạch nối trước, chữ thường sau; đổi tên cả trong `vendor.tar` sau `just vendor`, xoá danh sách checksum từng file (`"files":{}`) của crate bị sửa để cargo chấp nhận.
- `debian/rules` của cosmic-term (và các gói cùng mẫu) chạy lại `just vendor` ở bước clean khi `VENDOR=1` (`VENDOR ?= 1`), ghi đè `vendor.tar` đã đổi tên; build.sh đặt `VENDOR=0` khi đã có `vendor.tar`. Lỗi giữa chừng: đóng gói lại cứng `.cargo vendor` (có justfile không có `.cargo`), và `grep` không khớp trả 1 dưới `pipefail`; cả hai đã sửa.
- Bỏ cách sửa `vendor.tar` và `VENDOR=0`: `VENDOR` mang nghĩa khác ở từng repo (cosmic-randr bỏ luôn bước giải nén vendor nên build hỏng). Cách đang dùng: `cargo fetch` rồi đổi tên `.ftl` trong `~/.cargo/git/checkouts`; mọi lần `cargo vendor` sau chép bản đã đổi và tự tính checksum. Thử local trên cosmic-term: vendor ra `cosmic-files = ochna-aero Files`, 0 file `.ftl` còn COSMIC.
- Base run `46184752018` (desktop run `46182989675`): 0 chuỗi dịch còn COSMIC trong binary, session và tên app là ochna-aero. Còn chữ COSMIC trong văn bản `--help` (clap, `src/main.rs`, `src/lib.rs`) của cosmic-comp, cosmic-greeter, cosmic-term, chỉ thấy khi chạy lệnh với `--help` trong terminal.
- Anh chốt sạch tuyệt đối, tính cả `--help`. Luật thêm cho file `.rs` (mã nguồn và git checkout của cargo, bỏ `examples/`): đổi COSMIC khi đứng cạnh dấu cách hoặc `™` (không ngay sau `:`), hoặc sau dấu cách và trước dấu câu, dấu nháy; chuỗi `"COSMIC"` đứng riêng và đường dẫn `::COSMIC` là định danh, giữ. Bắt thêm: trang About của Settings (`COSMIC 1.11.0`), tiêu đề cửa sổ Settings, tên bảng màu `COSMIC Dark/Light` của cosmic-term, header `GENERATED BY COSMIC` trong CSS GTK sinh ra, thông báo lỗi. Thử trên cosmic-term, cosmic-settings, libcosmic: 0 chỗ còn sót.

## 2026-11-29 · OCHNA-D9 · đo blur, hướng phát triển sau cài

- Anh xem video một desktop KDE Plasma chỉnh giống macOS 26 (Dolphin, Konsole trong menu Mục gần đây) và hỏi làm theo được không. Anh chốt: giữ COSMIC, đo blur trước; phần nâng cao (viền khúc xạ kiểu Liquid Glass, global menu) làm sau khi anh cài lên máy, tối ưu trên máy rồi đưa về source.
- cosmic-comp ở commit ghim có blur thật (`blur_effect.rs`, protocol `background_effect`, khoá theme `frosted_windows`, độ mạnh `frosted`). Máy ảo GPU virgl (`virtio-vga-gl`, `egl-headless`): trên hình nền sọc đỏ đen, panel, dock, cửa sổ Settings mờ đồng màu. Gói theme bật `frosted_windows` mặc định.
- QEMU `screendump` báo `no surface` khi khách dùng virgl; chụp qua VNC (`-vnc`) bằng một client RFB nhỏ viết tay (không xác thực, encoding raw). `login-test.sh` có `GPU=1`.
- Image thiếu `xdg-desktop-portal` (bộ điều phối portal): `cosmic-screenshot` lỗi `org.freedesktop.portal.Desktop` không có; thêm vào `desktop/packages.txt`.

## 2026-11-29 · OCHNA-D10 · nút cửa sổ tròn bên trái (tiêu chí 3)

- libcosmic không có tuỳ chọn đặt nút trái: `HeaderBar::view` đẩy `window_controls` vào cuối `end`. cosmic-comp vẽ thanh tiêu đề server-side cũng bằng `cosmic::widget::header_bar`, nên một bản vá libcosmic phủ cả app COSMIC lẫn cửa sổ có SSD.
- Bản vá `desktop/patches/libcosmic/0001-round-window-controls-left.patch`: nút ở đầu `start`, thứ tự đóng, thu nhỏ, phóng to; nút tròn 16px (`Button::Custom`, bán kính 100) màu theo theme (đóng: `destructive`, còn lại: `accent`), xám và ẩn biểu tượng khi cửa sổ không focus, có màu lại khi rê chuột. Cùng bản vá thêm CSS nút tiêu đề vào `as_gtk4()` cho GTK.
- 17 thành phần dùng libcosmic: 15 ở rev `430f3d48`, cosmic-comp ở `d922ac38`, cosmic-workspaces ở `8cb10bf6`; bản vá áp sạch cả ba (`git apply --check`). `build.sh` áp vào mọi checkout libcosmic sau `cargo fetch`, trước bước đổi tên, bỏ qua checkout đã vá, dừng build nếu vá hỏng.
- GTK: cosmic-settings-daemon chỉ xuất CSS cho GTK (`~/.config/gtk-{3,4}.0/gtk.css` trỏ tới `cosmic/light.css`) khi `CosmicTk` `apply_theme_global` bật; gói theme bật khoá này. Vị trí nút: `/etc/xdg/gtk-{3,4}.0/settings.ini` `gtk-decoration-layout` và gschema override `org.gnome.desktop.wm.preferences button-layout`; chưa kiểm cái nào GTK thật sự đọc trong phiên COSMIC.
- Không build thử trên máy anh được: thiếu thư viện dev hệ thống (`smithay-client-toolkit` build script lỗi), không có docker hay podman; kiểm bằng CI.
- Kiểm thêm cho tiêu chí 1: `index.theme` của bộ icon (`Name=COSMIC`) và metainfo, appdata (`<name>`, `<summary>`, `<p>`) còn chữ COSMIC; thêm vào bước đổi tên. Các dòng còn lại trong `.desktop` là định danh (`OnlyShowIn`, `Categories`, `DesktopNames`, `UseIn`), `<project_group>` giữ.
- Thử trên máy ảo GPU (image base run `46240315682`): app COSMIC đạt ngay. App GTK: CSS chỉ có tác dụng khi cosmic-settings-daemon đang chạy (daemon tạo symlink `~/.config/gtk-{3,4}.0/gtk.css`, khi tắt thì gỡ). `pkill -x cosmic-settings` giết luôn daemon vì tên tiến trình bị cắt còn 15 ký tự.
- Daemon gắn cứng `button-layout` nút phải (`set_gnome_button_layout` trong `src/theme.rs`) và ghi đè override gschema; bản vá `0002-button-layout-left.patch` đổi sang `close,minimize,maximize:`. GTK3 đọc gsettings trực tiếp; GTK4/libadwaita đọc qua portal Settings, cần `xdg-desktop-portal-gtk` (backend trả khoá GNOME), đã thêm vào `desktop/packages.txt`.
- libadwaita ép chiều cao nút nên nút thành viên thuốc; CSS đặt `min-width`, `min-height` 20px, `windowcontrols > button > image` bỏ nền. Kết quả thử tay trong máy ảo: GTK3 và GTK4 nút tròn bên trái, đóng đỏ, thu nhỏ và phóng to xanh nhấn, xám khi mất focus.
- Bẫy gặp lại: `pkill -f <tên>` trong cùng lệnh ssh giết chính lệnh đó; `pgrep -f` khớp chính nó; dùng `pkill -x` hoặc `pidof`.
- Image base run `46249434650` (desktop run `46245867288`, 2 job chạy lại vì kho Ubuntu trả 522): app COSMIC, GTK4 (gnome-text-editor), GTK3 (nm-connection-editor) có nút tròn bên trái, đóng đỏ, xanh nhấn, xám khi mất focus (`build/c3-*.png`). Image chưa có `gsettings` (`libglib2.0-bin`), mà daemon gọi lệnh này để đặt `button-layout`; thêm vào `desktop/packages.txt` để không phụ thuộc gói khác kéo theo.

## 2026-11-29 · OCHNA-D11 · đèn sáng dưới app đang chạy trên dock (tiêu chí 4)

- Dock là `cosmic-panel` với applet `cosmic-app-list` (repo cosmic-applets); app đang chạy chỉ có chấm nhỏ (1 cửa sổ) hoặc vạch 8-12px (nhiều cửa sổ) màu `on_bg`, màu nhấn khi focus.
- Bản vá `desktop/patches/cosmic-applets/0001-dock-running-glow.patch`: vạch sáng dài 70% icon (90% khi nhiều cửa sổ), màu nhấn mờ dần ra hai đầu; nền nút của app đang chạy có ánh màu nhấn đi lên từ đáy (35% độ đục khi focus, 60% mức đó khi không). Gradient iced: góc tính như CSS (`π` từ trên xuống, `π/2` từ trái sang), đọc ở `iced/core/src/angle.rs` của libcosmic `430f3d48`.
- Không biên dịch thử ở máy anh (thiếu thư viện dev); kiểm bằng CI.
- Image base run `46262613126` (desktop run `46260828969`): app đang chạy trên dock có nền sáng và vạch sáng (`build/c3-nm-connection-editor-dock.png`); GTK vẫn đạt, `button-layout` `close,minimize,maximize:` có sẵn nhờ `libglib2.0-bin`; quét COSMIC vẫn 0.

## 2026-11-29 · OCHNA-D12 · bộ icon WhiteSur, dock kiểu kính

- Anh hỏi bo tròn icon dock như macOS; dáng icon do bộ icon quyết định (cắt bo trong dock làm méo icon không vuông). Anh chọn WhiteSur làm mặc định (khác lựa chọn "icon hợp Windows" lúc lập SPEC). Gói `ochna-icons-whitesur` build từ `vinceliuice/WhiteSur-icon-theme` commit `73d8040d` (GPL-3.0, 2,146 sao, đẩy lần cuối 2026-09-10) bằng `install.sh -t default`; theme `icon_theme` là `WhiteSur-light`. Xoá `start-here.svg`, `start-here-symbolic.svg` (logo Apple, thương hiệu không có giấy phép tự do) và symlink gãy; logo distro và KDE giữ như các bộ icon trong kho Debian. Deb 5.3 MB (nhiều symlink, xz).
- Anh thấy ánh sáng dock màu nhấn gần màu hình nền; đổi sang kính trong: nền trắng trong mờ dần từ trên xuống (55%, 22%, 32%), viền trắng 1px (85% khi focus, 55% khi không), vạch dưới icon trắng.
- Image base run `46271197390`: WhiteSur chỉ đổi icon app có sẵn tên trong bộ (Launcher, Network); app COSMIC (`com.system76.*`) giữ icon cũ vì WhiteSur không có tên đó; 3 bánh răng xám là app ghim chưa cài (firefox, CosmicEdit, CosmicStore, theo `favorites` của cosmic-applets). Sửa: `desktop/icons/aliases.txt` tạo symlink tên COSMIC sang icon WhiteSur (App Library thành tên lửa kiểu Launchpad, Launcher thành kính lúp kiểu Spotlight), dựng lại icon cache sau đó; theme ghi `CosmicAppList` `favorites` chỉ gồm Files, Terminal, Settings.
- Login test cài lại gói cùng version: thêm `--reinstall`; `apt-get update` hỏng không chặn bước cài nữa. Thử trên image `46271197390` với 2 deb build tại máy: dock đủ icon kiểu macOS, hết bánh răng (`build/c4-dock2.png`).
- Tiêu chí 6 (2026-11-29): chuột ảo không bấm được trong máy ảo GPU (HMP `mouse_move` và PointerEvent VNC đều kẹt ở 0,0, vì virgl không có surface để quy đổi toạ độ; VGA thường có usb-tablet thì màn hình đen, chưa rõ). Anh chốt kiểm không bấm chuột: Settings quét icon ở `~/.local/share/icons`, `$XDG_DATA_DIRS/icons`, hình nền ở `/usr/share/backgrounds` sâu 3 cấp (đọc mã); ghi khoá `CosmicTk/icon_theme`, `CosmicBackground/all` như Settings ghi thì icon và hình nền đổi ngay. Anh tự kiểm tay trên máy ảo trước khi cài thật.

## 2026-11-29 · OCHNA-D13 · giấy phép icon, hình nền, font (tiêu chí 7)

- Quét image base run `46271197390`: gói cài vào `/usr/share/{icons,backgrounds,fonts,sounds}` đều có giấy phép tự do (bảng ở `docs/ASSETS.md`). Thiếu file copyright: `cosmic-wallpapers`, `cosmic-workspaces`, `xdg-desktop-portal-cosmic` (packaging upstream không có), `ochna-aero-theme`, `ochna-icons-whitesur` (thêm DEP-5).
- `cosmic-wallpapers` (CC-BY-SA-4.0 cho repo, từng ảnh ghi trong `README.md`) có 4 file logo và hoa văn COSMIC, hiện trong danh sách hình nền, trái tiêu chí 1; bỏ trước khi build bằng `desktop/remove.txt` (Makefile cài `original/*` theo wildcard), giữ 7 ảnh thiên văn. Không bỏ cả gói vì cosmic-session Depends nó và hình nền thiên văn có giá trị.
- Image base run `46281809720` (desktop run `46279939879`): 4 hình nền logo COSMIC đã bỏ, 2 gói ochna có copyright GPL-3.0, quét COSMIC 0. Tiêu chí 7 đạt; giai đoạn 3 vòng 1 đạt 7/7.
- Lỗi của agent: lệnh tick tiêu chí 4 (commit `7246294`) tìm `- [ ] 4.` đầu tiên trong cả file nên tick nhầm tiêu chí 4 giai đoạn 1 (chờ lượt chạy kernel thứ Hai) kèm bằng chứng của dock; đã trả nguyên văn (so với bản ở commit trước), tick lại trong đúng section.

## 2026-11-30 — OCHNA-U5 (4b): kho apt, khoá, ochna-update

File: `tools/ochna-update/`, `packaging/{keyring,linux-ochna,apt}/`, `base/build.sh`, `.github/workflows/{apt,desktop,base}.yml`.

- Version gói desktop dạng `<upstream>+ochna<run_number>` (SPEC ghi ví dụ `-1ochnaN`); `+` giữ nguyên version upstream và lớn hơn nó; đã so cả 24 thành phần bằng `dpkg --compare-versions`.
- Khoá công khai ship dạng armored `.asc` cho `Signed-By`, không cần `gpg --dearmor` lúc build image; apt 3.2.1 đọc được (thử local và trong VM).
- `linux-ochna` có version bằng version gói kernel (`6.18.65-1ochna`), Depends `= version` cả image lẫn headers; kernel mới tên gói mới nên cần metapackage để `full-upgrade` kéo về.
- BUG: `InRelease` bị sửa thì `apt-get update` chỉ in `W:`, giữ index cũ, thoát 0; `ochna-update` báo "nothing new" (exit 3). FIX: `apt-get update --error-on=any` (có trong `man apt-get` apt 3.2.1). WHY: đọc chuỗi `W:` thì phụ thuộc bản dịch và wording của apt. Sau sửa: tampered → exit 1 trong VM.
- `ochna-update` liệt kê cả dòng `Remv`, vì `full-upgrade -y` có thể gỡ gói.
- `build-repo.sh` có `REQUIRE=` (danh sách tên gói hoặc tên source); `apt.yml` dựng danh sách từ `desktop/components.txt` + extras + kernel, để run `only=` không đè kho đủ bằng kho thiếu.
- Test local, khoá dùng một lần: kho đúng `apt update` 0; `InRelease` sửa → BADSIG, 100; ký khoá khác → NO_PUBKEY, 100; thiếu gói → build dừng. VM (image run 46281809720): `--check` 0, cập nhật `+ochna0`→`+ochna1` 0, chạy lại 3, tampered 1, không root 1.
- Sai sót: lần test đầu dùng cổng 8765 đang bị tiến trình khác chiếm, server test chết im lặng; đổi sang 18765.
- Khoá thật: ed25519 `DFD80AC962FC3750DFCD6E083C59F1F0D8569BBB`, hết hạn 2029-11-30, tạo trong `GNUPGHOME` tạm ngoài repo, khoá riêng pipe thẳng vào `gh secret set APT_SIGNING_KEY`, đã xoá khỏi đĩa. Secret chỉ ghi, không có bản sao.
- Pages bật `build_type=workflow`; `html_url` = `https://ginotrinh.github.io/33-ochna-os/`, khớp `URIs` trong `ochna.sources`.

## 2026-11-30 — OCHNA-U5 (4b): xuất bản thật, N→N+1

File: `.github/workflows/apt.yml`, `packaging/apt/build-repo.sh`, `docs/SPEC.md`, `README.md`.

- Run `apt` 46293661258 hỏng ở cổng đủ gói: `cosmic-workspaces-epoch` build ra gói `cosmic-workspaces`. FIX: giữ artifact riêng từng thành phần, mỗi artifact phải có `.deb` (`61d26f4`). WHY: tên repo và tên gói không bắt buộc trùng; artifact là đơn vị đúng của "thành phần đã build".
- Run 46294923087 hỏng: `build-repo.sh` `cd` vào site rồi mới `cp "$PUB"` với đường dẫn tương đối. FIX: `realpath` mọi tham số đầu script (`c0135ff`). Sai sót: test local chỉ dùng đường dẫn tuyệt đối nên không bắt được.
- Run 46295083187 xuất bản: 33 gói, 299 MB, `gpgv: Good signature` với khoá công khai đã commit (secret khớp), Pages trả `cache-control: max-age=600`, sha256 gói kernel tải từ Pages khớp.
- Tiêu chí 5: run 46295311134 (`kernel_release=0.0.0`) build failure, deploy skipped, `InRelease` trên Pages giữ hash `64f35beb…`.
- Image N: base run 46295432142 dùng kernel 6.18.64 từ artifact kernel run 46128860981 (hết hạn 2026-12-05) và desktop run 20.
- `base/vm-test.sh` có bước `apt upgrade`; khi kho thật đã có N+1, bước đó tự nâng desktop lên `+ochna21` (giữ lại `linux-ochna` vì cần cài gói mới). Phần desktop của tiêu chí 3 thử bằng cách hạ `cosmic-randr` về `+ochna20` rồi chạy `ochna-update`.
- Kết quả N→N+1: kernel 6.18.64→6.18.65 qua `linux-ochna`, mục boot mặc định mới, reboot vào 6.18.65, `cosmic-greeter` active, `cosmic-comp` chạy; `cosmic-randr` +ochna20→+ochna21; chạy lại exit 3.

## 2026-11-30 — OCHNA-I1 (4c vòng 1): image cài và `ochna-install`

File: `base/build.sh`, `base/rootfs/etc/{fstab,kernel/cmdline}`, `base/rootfs/usr/lib/systemd/system-generators/ochna-live-generator`, `base/rootfs/usr/lib/ochna/esp-sync`, `tools/ochna-install/`, `base/install-test.sh`, `base/install-ubuntu-test.sh`, `desktop/login-test.sh`, `.github/workflows/{base,desktop,apt}.yml`.

- BUG: fstab và cmdline gọi root và ESP bằng nhãn; ổ live và ổ đã cài cùng nhãn `ochna-root`, `OCHNA-ESP`. Thử với image cũ và ổ live gắn kèm: `/boot/efi` không mount, emergency mode (một lần trước đó boot được do may). FIX: `base/build.sh` chọn PARTUUID trước khi phân vùng, điền vào khuôn `fstab` và `cmdline`; `ochna-install` đổi disk GUID, PARTUUID, UUID ext4 và viết lại `fstab`, `cmdline`, mục boot. WHY: nhãn trùng là chắc chắn vì cùng image; PARTUUID mới cho mỗi lần cài thì không trùng.
- Chế độ live: generator đọc `ochna.live` trong `/proc/cmdline`, tự đăng nhập root ở tty2 (greeter giữ tty1); trình cài bỏ `ochna.live`.
- `ochna-install`: chọn ổ bằng `/dev/disk/by-id`, từ chối ổ có bất kỳ thứ gì đang mount (gồm ổ hệ thống, ổ live, ổ chứa file image), mở ổ với `O_EXCL`, gõ lại tên by-id mới ghi. Không thêm crate: `lsblk -P` thay JSON.
- `esp-sync`: thêm giữ kernel đang chạy ngoài `KEEP` bản mới nhất. Backlog 4b mục 5 ghi "kernel cũ không tự gỡ" là sai: ESP đã giới hạn 3 kernel từ 4a; đã sửa dòng đó.
- Sai sót: `install-test.sh` lần đầu truyền nhầm tên log vào QEMU (thiếu `shift`); lần hai `apt-get install` file `.deb` hỏng im lặng vì image không có danh sách gói; `fetch-artifact.sh` (tmp) cố định tên file `ochna-base` nên tải `ochna-base-img` làm hỏng zip của lần tải sau (`-C -` nối vào zip cũ).
- Kết quả trên image base run 46354544731: `install-test.sh` 18/18, `install-ubuntu-test.sh` 5/5, đăng nhập greeter bằng mật khẩu đặt lúc cài, ESP 77 MB mỗi kernel.
- Kernel theo lịch: 02:00 UTC thứ Hai 2026-11-30 không chạy (0 run `event=schedule` tới 05:00 UTC). `OCHNA-K13`: cron tuần `17 2 * * 1`, thêm lượt tạm `43 5 * * 1`.

## 2026-11-30 — OCHNA-I1: sửa sau review trước vòng 2

File: `tools/ochna-install/src/{main,disks}.rs`, `base/rootfs/usr/lib/ochna/esp-sync`, `base/install-test.sh`.

- BUG: mật khẩu đọc bằng `read_line` nên terminal hiện chữ; vòng 2 ghi log lệnh `sudo` bằng `script`, agent đọc log đó, transcript được push. FIX: `stty -echo` khi stdin là terminal. WHY: không thêm crate termios.
- Thử dưới `script` lần đầu vẫn thấy mật khẩu: bài thử đổ hết câu trả lời vào pty từ đầu, terminal echo lúc byte tới, trước khi chương trình tắt echo (mật khẩu nằm trước dòng "image checksum OK"). Bài thử nay gửi từng câu cách 2 giây sau 30 giây đầu; kết quả: không có mật khẩu sau `Password:`.
- `script` trên Ubuntu 26.04 thuộc gói `bsdutils` (image không có); lần đầu cài nhầm `bsdextrautils`.
- Bỏ `console=ttyS*` khỏi cmdline của hệ thống đã cài; danh sách ổ và bước xác nhận in filesystem và nhãn; `esp-sync` gỡ kernel thừa trước khi chép.
- Cài `.deb` thử bằng `--allow-downgrades`: image có `ochna-install +ochna22`, bản build ở máy là `+ochna0`; một lần chạy trước đã thử nhầm bản cũ trong image.
- `install-test.sh` 22/22 trên image base run 46354544731 với `ochna-install 0.1.0+ochna0`.

## 2026-11-30 — OCHNA-I3: lần boot đầu trên P50

File: `desktop/packages.txt`.

- Journal lần boot `decfffe9…` (đọc từ Ubuntu, mount `ro,noload`): `iwlwifi` nạp firmware `8000C-36`, NetworkManager thấy `wlp4s0`; mọi yêu cầu của `gino` bị từ chối `Not authorized to control networking` (3 lần kết nối, 2 lần bật tắt radio). `cosmic-session` "Failed to inhibit power key … AccessDenied", `cosmic-osd` AccessDenied.
- BUG: image cài với `--no-install-recommends`, nên `polkitd` (Recommends của `network-manager`) không có; không có PolicyKit1 trên bus, NetworkManager và logind từ chối user thường. Nút Restart và Shut down của COSMIC hỏng cùng lý do. FIX: `polkitd` vào `desktop/packages.txt`. WHY: gói thật sự cần cho desktop, khai rõ thay vì bật lại Recommends cho cả image.
- Cùng lý do thiếu: `pipewire`, `pipewire-pulse`, `wireplumber` (cosmic-session thử lại pipewire 47 lần, không có âm thanh), `upower` (pin, đèn bàn phím), `power-profiles-daemon`, `bluez`, `wireless-regdb` (`regulatory.db` không nạp được), `rtkit`, `at-spi2-core`. Thêm cùng lúc.
- `sudo init 6` thoát 1 không báo gì: systemd 259 trên Ubuntu 26.04 không còn `telinit` (máy Ubuntu của anh cũng không có). Không phải lỗi của OchnaOS; dùng `sudo reboot`.
- Tắt máy: lúc 184 s logind ghi "Power key pressed short", poweroff chạy hết tới "Journal stopped" ở 186 s. Không thấy treo trong log; lần bấm Shut down trước đó không có tác dụng vì thiếu polkit.
- Bài thử VM không bắt được lỗi này: kiểm chạy bằng root qua SSH, root không qua polkit. Cần kiểm quyền của phiên user đang hoạt động (`pkcheck --process` của phiên đăng nhập qua greeter).

- 2026-11-30 OCHNA-I3: image base run 46448518386 (528 gói): `login-test.sh` 4/4 kiểm polkit cho phiên đăng nhập qua greeter (network-control, enable-disable-wifi, reboot, power-off), `install-test.sh` 22/22. Sai sót: commit `5f813ea` ghi install-test 23/23, đúng là 22/22 (5 kiểm còn lại thuộc install-ubuntu-test).

- 2026-11-30 OCHNA-N1 (`docs/SPEC.md` giai đoạn 5 vòng 1, `packaging/p50-nvidia/`): anh chọn gói tuỳ chọn thay vì đưa driver vào image, vì image công khai không được chứa file nhị phân độc quyền (luật 3). Anh đặt tên `ochna-p50-nvidia`: gói chỉ dành cho P50 có `p50` trong tên, gói chạy được trên máy khác thì không.
- 2026-11-30 OCHNA-N1, dữ kiện đo trên Ubuntu của P50 (driver 580.178.04, module dựng sẵn `linux-modules-nvidia-580`, không phải DKMS): màn hình laptop `eDP-1` thuộc GPU Intel `00:02.0`, GPU rời chỉ có DP-3/4/5; `/proc/driver/nvidia/gpus/*/power` báo "Runtime D3 status: Disabled by default", GPU luôn `active`; journal OchnaOS: `nouveau` ghi "Disabling PCI power management to avoid bug", nên đổi driver không đổi mức pin. `nvidia-kernel-common-580` tự có file chặn `nouveau` và `modeset=1`; file `nvidia-kms.conf` do `ubuntu-drivers` sinh, OchnaOS không cần. `01:00.1` (âm thanh HDMI/DP của GPU rời) chạy trên kernel Ubuntu, lỗi -22 "Too small PCI BAR0" trên kernel OchnaOS do không cấp được BAR, ngoài phạm vi vòng 1.
- 2026-11-30 OCHNA-N1, script kiểm: lệnh offload thử trên Ubuntu (GNOME Wayland) cho renderer `Quadro M2000M` cả GLX (`__NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia`) lẫn EGL Wayland (`__EGL_VENDOR_LIBRARY_FILENAMES=.../10_nvidia.json`); không offload là Intel. BUG: bản đầu dùng `lsmod | grep -q` dưới `pipefail`, `grep -q` thoát sớm làm `lsmod` nhận SIGPIPE nên check "nvidia_drm loaded" báo FAIL dù module có nạp. FIX: đọc `/proc/modules`, bỏ `pipefail`. `/sys/module/nvidia_drm/parameters/modeset` chỉ root đọc được, script dùng `sudo cat`.
- 2026-12-01 OCHNA-N1 (`desktop/packages.txt`, `docs/SPEC.md` giai đoạn 5 vòng 1): BUG: hướng dẫn cài trên P50 dùng `script -q -e -c` (luật 8) nhưng image không có `script`; mmdebstrap `--variant=apt` không kéo `bsdutils` (trên Ubuntu 26.04 `script` nằm trong `bsdutils`), `install-test.sh` đã phải tự cài `bsdutils` trong máy ảo mà agent không đưa điều đó vào hướng dẫn. FIX: anh cài `bsdutils` tay; thêm `bsdutils` vào `desktop/packages.txt`. WHY: luật 8 cần `script` trên chính hệ thống đã cài.
- 2026-12-01 OCHNA-N1: kết quả P50 đọc từ Ubuntu (`mount -o ro,noload /dev/sdb2`): ba lần boot 23:40, 23:55 (có `module_blacklist`), 23:59 (driver nạp), cả ba dừng sạch; cài gói exit 0 lúc 23:58:54; `ochna-p50-nvidia-check` 12/12. Journal lần boot 23:59 còn: `Bluetooth: hci0: Reading supported features failed (-16)`, greetd không mở được `/etc/default/locale`, các watcher của greeter (đã có ở backlog 12).
- 2026-12-01 OCHNA-N2 (`desktop/packages.txt`, `desktop/greeter/`, `base/build.sh`, `desktop/login-test.sh`): BUG 1: image không có `libspa-0.2-bluetooth`, WirePlumber báo "BlueZ SPA plugin is missing", không có thiết bị âm thanh Bluetooth. FIX: thêm gói vào `desktop/packages.txt`. BUG 2: sau reboot loa LES-105 tự kết nối nhưng không có tiếng tới khi ngắt và nối lại; journal: WirePlumber của tài khoản greeter (uid 987) đăng ký endpoint A2DP lúc 8.1 s, loa nối vào đó lúc 8.4 s, greeter đóng phiên lúc 14.0 s và gỡ endpoint, WirePlumber của `gino` chạy lúc 14.4 s nhưng loa không nối lại. FIX: `wireplumber.profiles.main` tắt `monitor.bluez`, `monitor.bluez-midi` cho greeter, file trong `/var/lib/cosmic-greeter/.config/wireplumber/wireplumber.conf.d/` chủ `cosmic-greeter`. WHY: greeter không cần âm thanh Bluetooth; thiết bị phải thuộc phiên người dùng. Thử trên P50 (boot 09:21): greeter không đăng ký endpoint, loa nối vào phiên `gino` lúc 20.4 s, phát được. Dòng `hci0: Reading supported features failed (-16)` có cả trên kernel Ubuntu, không liên quan.
- 2026-12-01 OCHNA-N2: `login-test.sh` cho tiêu chí 1 bị ngắt hai lần vì anh reboot sang OchnaOS giữa lúc máy ảo chạy; bài thử máy ảo phải xong trước khi anh rời Ubuntu.
- 2026-12-01 OCHNA-N2 (`base/build.sh`, `desktop/greeter/ochna-greeter.tmpfiles`): BUG: bản đầu của bước cài file greeter (`67eabf9`) tạo `/var/lib/cosmic-greeter/.config/wireplumber/wireplumber.conf.d` lúc build bằng `install -d -o cosmic-greeter`; trong image các thư mục đó thuộc `root` (chưa rõ vì sao `-o` không giữ qua tar), greeter không ghi được `~/.config`, thoát ngay ("greeter exited without creating a session"), systemd dừng ở `start-limit-hit`. `login-test.sh` (image base run 46561124617) bắt được: FAIL greeter, FAIL cosmic-session. FIX: image chỉ chép file vào `/usr/share/ochna/greeter/` và một `tmpfiles.d`; lúc boot `systemd-tmpfiles` tạo các thư mục với chủ `cosmic-greeter` và symlink tới file. WHY: home của greeter cũng do tmpfiles tạo lúc boot (`/usr/lib/tmpfiles.d/cosmic-greeter.conf`), tạo cùng chỗ thì chủ sở hữu đúng; đã thử trong máy ảo: xoá home, `systemd-tmpfiles --create` tạo lại đúng chủ, greeter `active`.

- 2026-12-01 OCHNA-D6 (`docs/SPEC.md` giai đoạn 6, `HANDOFF.md` mục 14): anh chốt làm 4 vòng từ bật máy tới desktop (menu khởi động lấy ý tưởng từ Kali, màn chờ hoa mai có thanh tiến trình, greeter, desktop), bỏ màn firmware Lenovo; mọi chuyển cảnh mượt kiểu 3D. Phiên gaos soạn SPEC phác thảo, chưa duyệt, chi tiết anh cho sau. Đã kiểm trong repo: menu hiện là systemd-boot `timeout 3` (`base/build.sh:119`), cmdline không có `quiet splash` (`base/rootfs/etc/kernel/cmdline`), image không có Plymouth, chưa có logo hoa mai trong `docs/ASSETS.md`. Menu của Kali là GRUB có theme; systemd-boot không có theme đồ hoạ, chỉ `console-mode` (theo hiểu biết của agent, chưa đối chiếu tài liệu).

- 2026-12-01 OCHNA-D6: đã đối chiếu man page `loader.conf` và `systemd-boot` trên freedesktop.org (systemd 262): không có option theme, ảnh nền, font hay màu; `console-mode` nhận 0, 1, 2, auto, max, keep và chỉ đổi độ phân giải (cỡ chữ đổi gián tiếp); ảnh splash đồ hoạ thuộc `systemd-stub`, không phải menu.

- 2026-12-01 OCHNA-D6 (`docs/logo-prompt.md`, `~/Pictures/ochna-logo/chatgpt-v1.png`): đo bản logo ChatGPT v1: 1254x1254 RGBA nền trong suốt; 5 cánh tách rời; tâm `#1758a4` (gần `#1559a8`), nhị `#e46001`, cánh `#fccb21` chuyển cam `#e56200` gần tâm (gradient, không phẳng). Không đối xứng xoay: đầu cánh cách tâm 530, 526, 558, 557, 526 px, hai cánh dưới dài hơn 6% và đáy bị cắt phẳng (hàng 1089 còn 147 px sáng). 23,338 px bán trong suốt, có hạt vàng lẻ ở khe giữa cánh. Ở 16 px vẫn ra hình sao vàng năm cánh, trên nền sáng tương phản yếu (`~/Pictures/ochna-logo/chatgpt-v1-small-sizes.png`). Kết luận: dựng lại SVG từ cánh trên cùng, xoay 72 độ, thay vì tốn thêm lượt ChatGPT. Ảnh mẫu Kali anh gửi ghi "live menu (BIOS mode)", tức menu isolinux; ghi chú trước nói menu Kali là GRUB có theme chỉ đúng cho bản UEFI (chưa kiểm).

- 2026-12-01 OCHNA-D6 (`docs/logo-prompt.md`, `~/Pictures/ochna-logo/v2/`): anh gửi lại ảnh ChatGPT, trùng từng điểm ảnh với v1 (ImageChops.difference không có vùng khác). Đính chính ghi chú trước: đáy phẳng của hai cánh dưới không phải bị cắt, mà là cạnh bên của cánh khi 5 cánh xoay 72 độ (bản v2 đối xứng cũng có dáng này); lỗi thật của v1 là hai cánh dưới dài hơn khoảng 6%. Dựng v2: profile nửa bề rộng cánh trên của v1 (lệch trái phải tối đa 1 px, rộng nhất 185 px ở 300 px từ tâm), làm mượt 5 điểm, Catmull-Rom thành Bezier, 5 cánh xoay 72 độ, đầu cánh đều 410 px trên khung 1024; vòng lót `#F7B500` bán kính 121 dưới nhị để lấp khe giữa gốc cánh (bản đầu lộ ngôi sao nền ở giữa). Render bằng Chrome headless vì máy không có rsvg, inkscape. Ở cỡ nhỏ trên nền sáng `#dcebf8` tương phản vàng yếu hơn v1 vì cánh nhạt hơn (theo bảng màu `#F7B500` đến `#FFD24A`).

- 2026-12-01 OCHNA-D6 (`desktop/logo/`, `docs/ASSETS.md`): anh duyệt logo v2; đưa SVG và mã dựng vào `desktop/logo/`, `build.py` dựng lại ra đúng từng byte bản đã duyệt (`cmp`). Anh hỏi có trùng logo CaramOS (trái khế): tải `config/includes.chroot/usr/share/icons/hicolor/scalable/apps/caramos-logo.svg` từ `VN-Linux-Family/CaramOS` (chỉ đọc qua `gh api`), render bằng Chrome đặt cạnh logo OchnaOS: CaramOS là trái khế cắt ngang trắng, 5 múi liền một khối có khe trong, trên nền tròn `#f9a825`; chung họ 5 cánh tông vàng cam, khác hình bao, màu nhấn và hình ở cỡ 16. Giấy phép logo để GPL-2.0 như repo (agent chọn mặc định, anh đổi được).

- 2026-12-01 OCHNA-D6 (`tools/ochna-boot/src/bin/gop-bench.rs`, `out/gop-bench/result.txt`): đo GOP trên P50: chế độ hiện tại 3840x2160 Bgr, các chế độ khác chỉ 4:3 (640x480 tới 1920x1440), không có 1920x1080. Một khung đầy màn (33.2 MB): Blt của firmware 170.9 ms (194 MB/s, 5.9 khung/giây), chép thẳng vào framebuffer 330.6 ms (100 MB/s, 3 khung/giây), tô màu trong RAM 3.9 ms. Ngân sách 60 khung/giây là 16.7 ms: vẽ lại cả màn chậm hơn khoảng 10 lần. Suy luận (chưa kiểm): framebuffer đang được map uncached, nên mỗi lần ghi là một giao dịch bus; ước theo 194 MB/s: vùng 800x800 khoảng 13 ms, khung menu 2000x1400 khoảng 58 ms, một dòng 2000x112 khoảng 4.6 ms, vòng đếm ngược 160x160 khoảng 0.5 ms (Estimated). Chưa ghi lại: systemd-boot có quay về menu sau khi ứng dụng kết thúc hay không.

- 2026-12-01 OCHNA-D6 (`tools/ochna-boot/`, `base/rootfs/usr/lib/ochna/esp-sync`): anh xác nhận systemd-boot quay về menu khi ứng dụng UEFI kết thúc. mem-probe trong QEMU/OVMF: framebuffer `0x80000000` nằm dưới MTRR 0 kiểu UC, PAT không có mục WC, bảng trang chỉ đọc (CR0.WP=1); wc-bench đổi PAT slot 5 sang WC, tắt WP lúc sửa mục trang, đo rồi trả lại, chạy trọn trong QEMU (số đo không đại diện vì framebuffer ảo nằm trong RAM). Menu ochna-boot trong QEMU sau systemd-boot (`timeout 0`, mặc định `menu.conf`): hết 5 giây khởi động kernel 6.18.65 thật, `Command line` đúng, initrd qua LoadFile2 (`Freeing initrd memory: 296K`, file 300,544 byte); ổ Ubuntu giả (gop-bench làm `grubx64.efi`) được chainload; giữ Space lúc khởi động hiện menu systemd-boot gồm `OchnaOS boot menu`, hai mục kernel, `Reboot Into Firmware Interface`. BUG gặp: menu mở GOP độc quyền nên ứng dụng chainload mở GOP độc quyền bị panic và treo; FIX: đóng GOP trước `start_image`, mở lại nếu ảnh quay về. BUG: Roboto Condensed thiếu ▶ ↑ ↓ (hiện ô vuông); FIX: `build.rs` lấy glyph thiếu từ DejaVu Sans Mono. Ảnh: `out/ochna-boot-qemu/`. esp-sync: có `/usr/lib/ochna/ochna-boot.efi` thì chép lên ESP, ghi `menu.conf`, mặc định menu `timeout 0`; `base/esp-sync-test.sh` 8/8.

- 2026-12-01 OCHNA-D6 (`tools/ochna-boot/build-deb.sh`, `.github/workflows/desktop.yml`, `.github/workflows/apt.yml`): gói `ochna-boot` 0.1.0 gồm `/usr/lib/ochna/ochna-boot.efi` (6.4 MB) và `esp-sync` có nhánh menu ở `/usr/share/ochna-boot/esp-sync`; vì `esp-sync` nằm trong image chứ không thuộc gói nào, postinst chép đè bản đó rồi chạy, postrm chạy lại để gỡ menu và trả mặc định kernel. Build trên máy đạt, `sh -n` hai script đạt. CI: job `extras` cài rustup 1.100.1 kèm target `x86_64-unknown-uefi` (rustc của distro không có std UEFI), `apt.yml` bắt buộc có gói. Bước container chưa chạy thử vì máy không có docker.

- 2026-12-01 OCHNA-D6 (`tools/ochna-boot/src/bin/set-mode.rs`, `tools/ochna-boot/qemu-drive.py`): kiểm bố cục cỡ 2 trong QEMU. OVMF với `-device VGA,vgamem_mb=64,edid=on,xres=3840,yres=2160` có chế độ 3840x2160 (mode 33) nhưng vẫn khởi động ở 1280x800, nên menu tự chọn 1920x1080. `set-mode.efi` đặt 3840x2160 rồi nạp `\EFI\BOOT\menu.efi` theo device path của ESP; menu giữ chế độ đó và vẽ bộ chữ, logo, vòng đếm cỡ 2: sắc nét, đúng bố cục, menu chính, Other kernels, phím E đều đúng (ảnh `out/ochna-boot-qemu/4k-*.png`). Để vòng đếm chạy hết: kernel 6.18.65 nhận dòng lệnh, "Freeing initrd memory: 296K". Còn cần P50: tốc độ vẽ, bàn phím firmware, chainload Ubuntu thật, giao màn hình cho kernel.

- 2026-12-01 OCHNA-D6 (`tools/ochna-boot/src/main.rs`, `src/gfx.rs`, `docs/SPEC.md` tiêu chí 8): anh duyệt thanh chọn trượt và nổi kiểu 3D nhẹ ("cả 2, cứ làm, rồi đo sau"). Mũi tên lên xuống: thanh trượt 120 ms ease-out, chỉ vẽ lại các ô dòng mà thanh và bóng đi qua (lấy nền khung kính đã lưu bằng `Canvas::save`), rồi vẽ lại phần dưới khung (dòng lệnh, xoá vòng đếm). Thanh rộng hơn dòng 12 điểm logic, cao hơn 4 điểm, nằm trên bóng 3 lớp màu `#0b2a55`; dòng khác vẽ alpha 200; chữ dưới thanh đổi trắng theo từng pixel (`text_in`), nên lúc trượt qua giữa chữ không lệch màu. Trước đây mỗi lần bấm mũi tên vẽ lại cả vùng menu rộng 3840 px (khoảng 23 MB, Estimated 120 ms trên P50). Kiểm QEMU 4K và 1080p: đúng bố cục, không vết thanh cũ, Other kernels đúng; khung hình giữa lúc trượt chưa chụp được (monitor QEMU chậm hơn 120 ms), tốc độ thật đo trên P50.

- 2026-12-01 OCHNA-D6 (`tools/ochna-boot/src/gfx.rs` `glass_rim`, `sheen`; `src/main.rs` `draw_frame`, `draw_rows`): anh muốn viền kính như màn hình chính iPhone (ảnh trong chat) cho thanh chọn và khung menu; chỗ khác trên desktop vào backlog 17. Khung: nền trắng alpha 120, vệt sáng trên 37% chiều cao, viền 3 px ở 4K sáng trắng phía trên trái, tối xanh `#4f6f9a` phía dưới phải, ánh hồng dưới trái và xanh trên phải, thêm một đường mờ bên trong. Lần đầu chỉ có viền trắng thì viền khung gần như biến mất trên nền sáng; thêm mép tối thì đọc ra được. Thanh chọn: màu nhấn alpha 205 (chữ trắng ước khoảng 4.8:1, Estimated), vệt sáng nửa trên, viền sáng. Không làm mờ nền vì nền là dải màu trơn, mờ hay không nhìn như nhau. Ảnh QEMU 4K: `out/ochna-boot-qemu/4k-glass*.png`.

- 2026-12-01 OCHNA-D6 (`out/gop-bench/mem-probe.txt`, `wc-bench.txt`, ảnh anh chụp): đo trên P50 thật. Framebuffer `0xa0000000` (32 MB, 16 trang 2 MB) nằm dưới MTRR 1 kiểu UC, PAT mặc định không có WC, CR0.WP=0 và bảng trang ghi được. WC bench (PAT slot 5 = WC, trỏ 16 mục trang vào đó): chép thẳng framebuffer cả màn 330.4 ms xuống 3.0 ms mỗi khung (110 lần), Blt 163.6 ms xuống 4.9 ms (33 lần); PAT và mục trang trả lại như cũ, máy không treo. Kết luận: bật WC trong menu thì vẽ lại cả màn 4K khoảng 3 ms, đủ cho chuyển cảnh cả màn kiểu 3D (tiêu chí 5); chưa bật trong menu. Thử menu: bố cục, viền kính, vòng đếm, thanh chọn hiện đúng trên màn 4K; mục Ubuntu 26.04 vào được GRUB của Ubuntu. Góp ý của anh: (1) bỏ số giây ở dòng chữ đếm ngược vì vòng đã có số, đã sửa; (2) chọn dòng khác thì vòng đếm mất, đúng tiêu chí 3 (bấm phím bất kỳ là dừng), chờ anh chốt có giữ không. Menu chữ của systemd-boot hiện trước menu đồ hoạ vì máy chưa cài gói `ochna-boot` (`loader.conf` còn `timeout 3`); cài gói thì `timeout 0` và menu chữ ẩn.

- 2026-12-01 OCHNA-D6 (`tools/ochna-boot/src/wc.rs`, `src/main.rs`): anh duyệt bật write-combining trong menu và giữ cách vòng đếm dừng khi bấm phím. `Wc::on` chỉ bật khi PAT slot 5 và slot 1 cùng là WT (bản sao dư của firmware) và mọi trang của framebuffer đều có mục trang; không đúng thì để nguyên trạng thái firmware. `Wc::off` trả PAT và các mục trang trước khi nạp kernel, chainload Ubuntu, vào firmware, reboot, tắt máy; bật lại nếu ảnh nạp quay về. Kiểm QEMU/OVMF (cùng PAT `0x0007040600070406`): menu vẽ đúng, trượt đúng, Enter vào kernel 6.18.65 ("Freeing initrd memory: 296K"). Chưa thử trên P50.

- 2026-12-02 OCHNA-D6 (`tools/ochna-boot/src/main.rs`, `docs/SPEC.md`): anh thấy dòng `> linux ...` dưới khung chỉ hiện khi chọn mục OchnaOS và thấy không cần; bỏ dòng đó (cùng hàm `Menu::cmdline`), dòng dưới khung chỉ còn dùng cho chế độ sửa của phím E và thông báo lỗi. SPEC bố cục và dòng duyệt ghi lại thay đổi. Kiểm QEMU: không có dòng lệnh khi chọn mục, bấm E hiện dòng lệnh để sửa.

- 2026-12-02 OCHNA-D6 (`docs/SPEC.md` tiêu chí 5): video quay chậm 1080p 120 khung/giây (`~/Downloads/IMG_0022.MOV`, 74 MB, anh chuyển qua máy vì app iPhone chặn file trên 30 MB) của bản có WC: từ lúc bấm Enter, logo bắt đầu bay sau khoảng 0.13 giây, tới giữa màn ở khoảng 0.40 giây, vị trí đổi gần như mỗi khung 8 ms, menu mờ dần, không khung đen hay khung đứng; sau đó logo đứng giữa khoảng 1.2 giây (nạp kernel và initrd) rồi màn log chữ của kernel (vòng 2). Phần "khung menu lùi" chưa có: khung chỉ mờ, không thu nhỏ.

- 2026-12-02 OCHNA-D6 (`tools/ochna-boot/src/gfx.rs` `Layer`, `Canvas::solid`, `Canvas::layer`; `src/main.rs` `transition`): thêm phần "khung menu lùi" của tiêu chí 5. Menu được vẽ một lần lên hai canvas nền đen và nền trắng; hiệu hai bản cho ra độ phủ và màu đã nhân sẵn của từng pixel (lớp trong suốt); mỗi khung chuyển cảnh chỉ thu nhỏ lớp đó về tâm khung kính (tới 840/1024) và làm mờ, không vẽ lại kính và chữ. Kiểm QEMU bằng bản sao kéo chuyển cảnh lên 4 giây (`target-slow`, không đổi mã thật): khung thu nhỏ và mờ dần, mép sạch; bản 400 ms vào kernel bình thường. Anh duyệt xoá video `IMG_0022.MOV` đã xử lý.
