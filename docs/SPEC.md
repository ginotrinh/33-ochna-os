# SPEC OchnaOS

Duyệt: giai đoạn 1, 2026-11-27; giai đoạn 2, 2026-11-28 (sửa: thêm dựng image trên CI, cùng ngày); giai đoạn 3 vòng 1 và 4a, 2026-11-28 (sửa: bỏ xem trước cửa sổ của dock); giai đoạn 4b, 2026-11-30; giai đoạn 4c vòng 1, 2026-11-30 (sửa cùng ngày: trình cài chạy được từ một Linux đang chạy, vòng 2 cài từ Ubuntu); giai đoạn 4c vòng 2, 2026-11-30; giai đoạn 5 vòng 1, 2026-11-30 (tên gói `ochna-p50-nvidia`); giai đoạn 5 vòng 2, 2026-12-01; giai đoạn 6 vòng 1, 2026-12-01 (chữ 28 điểm logic, chuyển cảnh 400 ms; tiêu chí 6 đường dự phòng, tiêu chí 7 phím E ở vòng 1 và L ở vòng 2, rustup, crate `uefi`, `resvg`, ba font, cùng ngày; sửa cùng ngày: thêm tiêu chí 8, thanh chọn trượt và nổi kiểu 3D nhẹ, anh duyệt "cả 2, cứ làm, rồi đo sau"; sửa 2026-12-02: bỏ dòng lệnh của mục đang chọn dưới khung, giữ khi bấm E); giai đoạn 6 vòng 2, 2026-12-03 (màn chờ tự viết bằng Rust, thanh đứng yên tối đa 1 giây, chậm hơn số nền tối đa 1 giây; hai mức này anh có thể nới sau khi đo; sửa cùng ngày, anh duyệt: số nền của tiêu chí 6 từ 10.6 thành 11.35 giây sau khi đo lại clip ở 4 khung/giây).

## Thứ tự làm

Giai đoạn 7, rồi giai đoạn 8, rồi giai đoạn 6 vòng 4.

## Kiến trúc

| Lớp | Cách làm | Giai đoạn |
|---|---|---|
| Kernel | kernel.org LTS, đóng gói `.deb` | 1 |
| Nền | Ubuntu 26.04 tối giản bằng `mmdebstrap`, cập nhật qua `apt` | 2 |
| Desktop | anh tự thiết kế | 3 |
| Đóng gói | ISO hoặc image, trình cài, kho `apt` có ký | 4 |

## Giai đoạn 1: kernel và CI

**Cái gì:**
1. `kernel/`: bản kernel đang theo, cấu hình (khởi đầu từ Ubuntu 26.04, chỉnh cho P50), bản vá, script build một lệnh dùng chung cho máy anh và CI.
2. Workflow GitHub Actions chạy mỗi tuần và chạy tay: có bản vá LTS mới thì build kernel, build thử driver NVIDIA nhánh 580, phát hành lên GitHub Releases; không có thì cập nhật file trạng thái.
3. CI chỉ build; kiểm trong máy ảo làm ở máy anh.

**Done when:**
- [x] 1. Một lệnh build ra `linux-image` và `linux-headers` OchnaOS từ bản kernel ghi trong repo, ở máy anh và trên CI. — bằng chứng: máy anh `kernel/build.sh` exit 0 (2026-11-28, 1:46:13); CI run `46082094150` job build đạt (1:25:47).
- [x] 2. Máy ảo Ubuntu 26.04 cài gói đó khởi động được; `uname -r` ra bản OchnaOS; mạng và ổ đĩa chạy. — bằng chứng: `kernel/vm-test.sh` 2026-11-27, 4 PASS (`uname -r` 6.18.65-ochna, https kernel.org, ghi đọc 256 MiB, `CONFIG_RUST=y`), exit 0.
- [x] 3. Driver NVIDIA nhánh 580 build được với kernel đó trên CI; build hỏng thì không phát hành. — bằng chứng: run `46082094150` job nvidia đạt (`nvidia.ko` build với `6.18.65-ochna`); run `46069444033` nvidia hỏng thì job release bị bỏ qua.
- [x] 4. Workflow chạy mỗi tuần và chạy tay, mỗi lần dưới 6 giờ, log ghi bản kernel và kết quả; tuần không có bản vá mới thì cập nhật file trạng thái (bản kernel đã kiểm, ngày kiểm). — bằng chứng: chạy theo lịch run 47811777712 (2026-12-07, 1h31m, build và phát hành 6.18.67); chạy tay run 47564505241 (2026-12-05, 2h10m) và run 47950798001 (2026-12-08, 20 s, không force): log `series 6.18, latest 6.18.67, built 6.18.67, build false`, các job build, nvidia, release bị bỏ qua, commit `f8cee27` "kernel check 2026-12-08, no new release" đổi `kernel/status` thành `checked=2026-12-08`.
- [x] 5. Gói đạt được phát hành lên GitHub Releases, tên release có bản kernel, kèm file checksum. — bằng chứng: Release `v6.18.65-ochna` (2026-11-28) có `linux-image`, `linux-headers`, `SHA256SUMS`.
- [x] 6. `git ls-files` không có file bản quyền riêng, bí mật, file build ra. — bằng chứng: `git ls-files` 17 file, 396 KB, không file build, bí mật hay bản quyền riêng (2026-11-28).

**Ngoài phạm vi:** nền, desktop, ISO, cài lên P50, ký Secure Boot.

## Giai đoạn 2: nền

**Cái gì:**
1. `base/`: danh sách gói, cấu hình hệ thống, script dựng một lệnh ra image đĩa UEFI từ kho Ubuntu 26.04 bằng `mmdebstrap`, không cần `sudo`.
2. Image gồm: kernel OchnaOS từ GitHub Releases, `systemd-boot`, systemd, `apt`, NetworkManager, `openssh-server`, `sudo`, firmware Wi-Fi Intel, microcode Intel. Chỉ console.
3. Script thử: boot image trong máy ảo UEFI ở máy anh, kiểm các tiêu chí dưới.
4. Workflow chạy tay `base` trên GitHub Actions dựng image và tải lên artifact, để thử khi máy anh chưa có `mmdebstrap`.

**Done when:**
- [x] 1. Một lệnh ở máy anh dựng ra image đĩa từ danh sách gói trong repo, không cần `sudo`; ghi thời gian dựng và kích thước image. — bằng chứng: `base/build.sh` ở máy anh, user thường, không `sudo` (2026-11-28, `mmdebstrap` 1.5.7 chế độ `unshare`): exit 0, 1:51.85, qcow2 1.33 GB, 205 gói.
- [x] 2. Máy ảo UEFI boot image qua `systemd-boot` vào kernel OchnaOS; `uname -r` ra bản OchnaOS; đăng nhập console được. — bằng chứng: `base/vm-test.sh` 2026-11-28, image từ run `46117066579`: `uname -r` 6.18.65-ochna, biến EFI `LoaderInfo` có (systemd-boot), serial hiện `ochna login:`, đăng nhập `ssh` root bằng khoá thử.
- [x] 3. NetworkManager có địa chỉ và ra internet; `ssh` vào được; ổ đĩa ghi đọc được. — bằng chứng: cùng lần thử: `nmcli` báo `connected`, https kernel.org đạt, ghi đọc 256 MiB đạt.
- [x] 4. `apt update` và `apt upgrade` chạy được; image không có gói kernel của Ubuntu, `apt upgrade` không cài kernel Ubuntu. — bằng chứng: cùng lần thử: `apt-get update` và `upgrade` đạt; chỉ có `linux-image-6.18.65-ochna`; `apt-get -s install linux-generic` bị từ chối.
- [x] 5. `nvidia-dkms-580` cài được trong image và build module cho kernel OchnaOS. — bằng chứng: cùng lần thử: `nvidia-dkms-580` cài và `dkms status` báo installed cho 6.18.65-ochna.
- [x] 6. Repo và image không có mật khẩu hay khoá viết cứng; tài khoản và khoá dùng để thử tạo lúc chạy script thử. — bằng chứng: `base/build.sh` kiểm tar không có `ssh_host_*`, `authorized_keys`, root khoá mật khẩu (run `46117066579` đạt); `git grep` khoá hay mật khẩu trong repo: không có (2026-11-28).

**Ngoài phạm vi:** desktop, trình cài, cài lên P50, ISO live, ký Secure Boot, kho `apt` có ký, phát hành image.

## Giai đoạn 3, vòng 1: desktop ochna-aero

**Cái gì:**
1. Desktop dựa trên COSMIC, tên hiển thị với người dùng là `ochna-aero` (màn đăng nhập, phiên, Settings, About); tên gói và mã nguồn upstream giữ nguyên.
2. Theme mặc định sáng theo token của `0-gaos/apps/assets/gino-style.css`: nền xanh có vệt màu, kính mờ, bóng giọt nước, viền sáng, màu nhấn, bo góc, chữ Roboto Condensed và Lora.
3. Nút cửa sổ bên trái, tròn, màu theo ochna-aero, cho cả app COSMIC lẫn app GTK.
4. Dock ở dưới kiểu macOS; màu và hành vi kiểu Windows 7: đèn sáng dưới app đang chạy.
5. Kính mờ sau panel, dock và cửa sổ (bản vá blur của cosmic-comp, tự đóng gói).
6. Module theme: một thư mục cho mỗi theme gồm màu, icon, wallpaper, con trỏ; đặt bộ icon hay wallpaper vào thư mục quy ước thì Settings liệt kê để chọn. Bộ icon mặc định kiểu Windows, giấy phép tự do.

**Done when:**
- [x] 1. Image nền cộng desktop boot trong máy ảo vào màn đăng nhập ochna-aero, đăng nhập vào desktop; không chỗ nào người dùng thấy chữ COSMIC. — bằng chứng: base run 46227143000 (desktop run 46225512847): boot vào greeter, đăng nhập vào desktop; session `ochna-aero`, tên app `ochna-aero Files/Terminal/Settings`; quét mọi ELF trong /usr/bin, /usr/libexec, plugin pop-launcher: 0 chuỗi văn bản còn COSMIC (kể cả `--help`), 2026-11-29.
- [x] 2. Theme mặc định khớp token gino-style (bảng đối chiếu màu, bo góc, font kèm ảnh chụp); anh duyệt bằng mắt. — bằng chứng: `desktop/theme/ochna-aero/theme.ron` (accent #1559a8, bg #dcebf8, radius_m 20, radius_l 26, Roboto Condensed); máy ảo `build/desktop-app.png`, `build/greeter-user.png`; anh duyệt ảnh 2026-11-28.
- [x] 3. Nút cửa sổ bên trái, tròn, đúng màu ở một app COSMIC và một app GTK. — bằng chứng: bản vá `desktop/patches/libcosmic/0001-round-window-controls-left.patch`, `desktop/patches/cosmic-settings-daemon/0002-button-layout-left.patch`; image base run 46249434650: app COSMIC (Settings), GTK4 (gnome-text-editor), GTK3 (nm-connection-editor) `build/c3-*.png`; anh duyệt 2026-11-29.
- [x] 4. Dock ở dưới, có đèn sáng dưới app đang chạy. — bằng chứng: bản vá `desktop/patches/cosmic-applets/0001-dock-running-glow.patch` (bong bóng kính trắng, viền sáng, vạch sáng dưới icon); image base run 46271197390 cộng gói theme và icon build tại máy: `build/c4-dock2.png`; anh duyệt 2026-11-29.
- [x] 5. Kính mờ hiện sau panel, dock và ít nhất một cửa sổ. — bằng chứng: cosmic-comp ghim có blur (`src/backend/render/wayland/blur_effect.rs`); gói theme bật `frosted_windows`, `frosted_panel`, `frosted_applets`; máy ảo GPU virgl, hình nền sọc: `build/gl-blur-default.png` (panel, dock, cửa sổ Settings mờ đồng màu, 2026-11-29).
- [x] 6. Chép một bộ icon và một wallpaper mới vào thư mục quy ước thì chúng hiện trong danh sách chọn, chọn xong áp ngay; tài liệu ngắn trong repo chỉ chỗ đặt. — bằng chứng: Settings quét `~/.local/share/icons`, `$XDG_DATA_DIRS/icons` (cosmic-settings `appearance/icon_themes.rs`) và `/usr/share/backgrounds` sâu 3 cấp (`pages/wallpapers/src/lib.rs`, `WalkDir::max_depth(3)`); máy ảo: chép bộ icon `Ochna-Test` và hình nền vào đúng chỗ, ghi khoá như Settings ghi khi chọn, áp ngay (`build/c6-before.png`, `build/c6-after.png`); tài liệu `desktop/theme/README.md`; danh sách trong Settings chưa xem bằng mắt (anh kiểm tay trên máy ảo, lỗi ghi vào backlog), 2026-11-29.
- [x] 7. Mọi file icon, wallpaper, font trong repo hay image có giấy phép tự do, ghi nguồn. — bằng chứng: image base run 46281809720 (desktop run 46279939879): mọi gói cài vào `/usr/share/{icons,backgrounds,fonts,sounds}` có giấy phép tự do, bảng nguồn ở `docs/ASSETS.md`; 4 hình nền logo COSMIC bỏ qua `desktop/remove.txt`; repo không chứa file ảnh, font (hình nền vẽ từ `theme.ron`); 3 gói upstream thiếu file copyright (cosmic-wallpapers, cosmic-workspaces, xdg-desktop-portal-cosmic), nguồn ghi ở `docs/ASSETS.md`, 2026-11-29.

**Ngoài phạm vi:** thanh menu toàn cục, hiệu ứng động riêng, trình cài, cài lên P50.

### Đối chiếu SPEC giai đoạn 3 vòng 1

- Done when: 7/7 đạt, bằng chứng ở từng dòng trên. Tiêu chí 6: danh sách chọn trong Settings có bằng chứng từ mã nguồn, chưa xem bằng mắt (chuột ảo không chạy với virgl); anh kiểm tay trên máy ảo (backlog).
- Plan khác dự kiến: kính mờ (5) có sẵn trong cosmic-comp, không cần vá; đổi tên COSMIC (1) làm lúc build cho cả crate git qua checkout của cargo; nút cửa sổ (3) cần thêm bản vá cosmic-settings-daemon và gói `xdg-desktop-portal-gtk`, `libglib2.0-bin`; bộ icon (6) đóng gói WhiteSur.
- Quyết định giữa chừng (anh): sạch COSMIC tuyệt đối, kể cả `--help`; dock kính trắng thay ánh màu nhấn; WhiteSur làm bộ icon mặc định thay icon kiểu Windows; kiểm tiêu chí 6 không bấm chuột; viền khúc xạ kiểu Liquid Glass, global menu và bộ icon riêng để sau khi cài lên máy.

## Giai đoạn 4a: kernel vào ESP khi cập nhật

**Cái gì:**
1. Cài gói `linux-image-*-ochna` bằng `apt` thì kernel và initrd tự chép vào ESP, có mục `systemd-boot` riêng, bản mới là mặc định.
2. Giữ bản cũ để chọn ở menu boot khi bản mới hỏng; gỡ gói thì mục và file trên ESP được xoá.

**Done when:**
- [x] 1. Trong máy ảo chạy image nền: cài một bản kernel OchnaOS khác bằng `apt`, khởi động lại thì vào bản mới. — bằng chứng: `base/update-test.sh 6.18.65` 2026-11-28 trên image chạy 6.18.64 (base run `46135786570`, kernel thử run `46128860981`): `apt` cài 6.18.65, ESP có 2 mục, mặc định 6.18.65, khởi động lại vào 6.18.65.
- [x] 2. Menu boot còn bản cũ, chọn bản cũ thì boot được. — bằng chứng: cùng lần thử: `systemctl reboot --boot-loader-entry=ochna-6.18.64-ochna.conf` vào 6.18.64; khởi động lại thường về 6.18.65.
- [x] 3. Gỡ gói một bản thì mục boot và file của bản đó trên ESP mất; ESP không đầy sau 3 lần cập nhật liên tiếp. — bằng chứng: cùng lần thử: gỡ gói 6.18.64 thì mục và thư mục của nó trên ESP mất; ESP 78 MiB / 511 MiB với một bản, mỗi bản 78 MiB, `esp-sync` giữ tối đa 3 bản (234 MiB).
- [x] 4. Image nền dựng mới vẫn qua `base/vm-test.sh`. — bằng chứng: base run `46136850053` (ESP theo layout mới) + `base/vm-test.sh`: 10 PASS, dmesg 0 lỗi.

**Ngoài phạm vi:** kho `apt` có ký (4b), lệnh `ochna-update`, Secure Boot.

## Giai đoạn 4b: kho apt có ký và lệnh `ochna-update`

Cái gì: CI dựng một kho `apt` có ký cho các gói OchnaOS (kernel, desktop, theme, icon); image tin khoá của kho; lệnh `ochna-update` cập nhật máy từ kho đó.

Vì sao: hiện máy chỉ nhận bản mới bằng cách dựng lại image; gói desktop build lại vẫn mang version upstream nên `apt` không thấy bản mới.

Done when:
- [x] 1. CI xuất bản kho `apt` có `InRelease` ký bằng khoá OchnaOS, chứa đủ gói kernel, desktop, theme, icon; gói desktop mang revision OchnaOS (vd `1.11.0-1ochnaN`), lần build sau có version cao hơn lần trước. — bằng chứng: run `apt` 46295083187 (desktop run 20, kernel 6.18.65) xuất bản 33 gói, `gpgv: Good signature from "OchnaOS Archive Signing Key"` cho `InRelease` và `Release.gpg`; `apt update --error-on=any` từ máy với keyring tải từ kho thật thoát 0, candidate `linux-ochna 6.18.65-1ochna`, `ochna-update 0.1.0+ochna20`, `cosmic-comp 0.1+ochna20`, `ochna-aero-theme 0.1.0+ochna20`; run 19 ra `+ochna19`, run 20 ra `+ochna20` (`dpkg --compare-versions` tăng dần).
- [x] 2. Image có sẵn khoá công khai (gói `ochna-archive-keyring`) và nguồn kho; `apt update` đạt với kho thật, báo lỗi khi `InRelease` bị sửa hoặc ký sai khoá. — bằng chứng: image base run 46295432142 (kernel 6.18.64, desktop run 20) có `ochna-archive-keyring 2026.11.30`, `/usr/share/keyrings/ochna-archive-keyring.asc`, `ochna.sources` trỏ `https://ginotrinh.github.io/33-ochna-os/`; trong VM `apt-get update --error-on=any` với kho thật thoát 0; bản chép của kho với `InRelease` bị sửa: BADSIG 3C59F1F0D8569BBB, exit 100; ký bằng khoá khác: NO_PUBKEY 576C86AF508F6BFC, exit 100.
- [x] 3. `ochna-update` (Rust) chạy `apt update` rồi `full-upgrade`, in danh sách gói sẽ đổi, mã thoát phân biệt đạt, không có gì mới, lỗi; máy ảo dựng từ bản N cập nhật lên bản N+1 (một gói desktop và kernel), khởi động lại vào kernel mới và desktop chạy. — bằng chứng: VM image N, kho thật bản N+1 (run `apt` 46297527774, desktop run 21): `ochna-update --check` exit 0 liệt kê `linux-image-6.18.65-ochna`, `linux-headers-6.18.65-ochna`, `linux-ochna 6.18.64-1ochna → 6.18.65-1ochna`; `ochna-update` exit 0, mục boot mặc định `ochna-6.18.65-ochna.conf`, bản 6.18.64 còn; chạy lại exit 3; reboot: `uname -r` 6.18.65-ochna, `cosmic-greeter` active, `cosmic-comp` chạy. Gói desktop: `cosmic-randr 1.11.0+ochna20` → `ochna-update` exit 0 → `1.11.0+ochna21`, chạy lại exit 3; người dùng thường exit 1, `InRelease` bị sửa exit 1 (thử trước bằng kho khoá dùng một lần).
- [x] 4. Khoá riêng chỉ nằm trong secret của CI, không có trong repo hay log; tài liệu ngắn cách xoay khoá. — bằng chứng: khoá tạo ngoài repo, khoá riêng pipe thẳng vào secret `APT_SIGNING_KEY` rồi xoá khỏi đĩa; `git log --all -p` không có `BEGIN PGP PRIVATE` (0), log 5 run `apt` (46293661258, 46294923087, 46295083187, 46295311134, 46297527774) không có `PRIVATE KEY` (0 ở cả 5); cách xoay khoá ở `packaging/README.md`.
- [x] 5. Một lần xuất bản hỏng giữa chừng không để kho ở trạng thái nửa cũ nửa mới (kho cũ vẫn dùng được). — bằng chứng: run 46295311134 (`kernel_release=0.0.0`) build failure, deploy skipped; sha256 `InRelease` trên Pages trước và sau giống nhau (`64f35beb…90b3dd`), gói `ochna-update_0.1.0+ochna20` vẫn HTTP 200. Deploy Pages thay cả site một lần và là bước cuối.

Ngoài phạm vi: ISO và trình cài (4c), tự cập nhật theo lịch, delta update, nhiều kênh (stable, testing).

Anh chốt: kho đặt ở GitHub Pages của repo này; agent tạo cặp khoá và đặt khoá riêng vào secret của repo.

### Đối chiếu SPEC giai đoạn 4b

- Done when: 5/5 đạt, bằng chứng ở từng dòng trên. Tiêu chí 1 ghi ví dụ version `-1ochnaN`; thực tế dùng `<upstream>+ochna<run>` (vẫn là revision OchnaOS và tăng theo mỗi lần build).
- Plan khác dự kiến: khoá công khai ship dạng `.asc` thay vì `.gpg` nhị phân; `ochna-update` dùng `apt-get update --error-on=any` vì chữ ký hỏng chỉ là cảnh báo; cổng đủ gói kiểm theo artifact của từng thành phần (`cosmic-workspaces-epoch` build ra gói `cosmic-workspaces`); hai lần chạy `apt` đầu hỏng trước khi deploy (tên gói, đường dẫn tương đối của khoá), kho chưa từng xuất bản dở. Phần desktop của tiêu chí 3 thử bằng cách hạ `cosmic-randr` về bản N, vì `base/vm-test.sh` chạy `apt upgrade` và đã kéo desktop bản N+1 từ kho trước khi `ochna-update` chạy.
- Quyết định giữa chừng (anh): kho ở GitHub Pages; agent tạo khoá và đặt secret. Agent: hạn khoá 2029-11-30, ed25519, `ochna-update` liệt kê cả dòng `Remv`.

## Giai đoạn 4c, vòng 1: image cài và trình cài (máy ảo)

Cái gì: một image USB khởi động được (UEFI) chạy OchnaOS live kèm trình cài dạng chữ `ochna-install`; trình cài ghi OchnaOS (nền, desktop, `ochna-update`) lên một ổ đích, tạo tài khoản và hostname.

Vì sao: hiện OchnaOS chỉ chạy trong máy ảo từ image dựng sẵn; chưa có cách đưa lên ổ thật của P50.

Đích trên P50 (anh chốt): thay Windows trên ổ SATA 512 GB (`sdb`, Samsung MZNLN512HAJQ), xoá cả ổ; ổ NVMe đang chạy Ubuntu và ổ HDD dữ liệu giữ nguyên; chọn hệ điều hành bằng menu boot của firmware. Không mã hoá ổ.

Done when (agent kiểm trong QEMU, không chạy trình cài trên máy thật):
- [x] 1. CI dựng image cài từ cùng bộ gói với kho `apt` (một run desktop, một bản kernel); image boot UEFI trong máy ảo vào môi trường live có `ochna-install`; image không có mật khẩu, khoá SSH hay `authorized_keys`. — bằng chứng: base run 46354544731 (desktop run 22, kernel 6.18.65; kho `apt` run 46354548889 từ cùng desktop run) ra `ochna-base.qcow2` và `ochna-base.img.zst` (871 MB, sha256 OK); boot UEFI trong QEMU: cmdline `root=PARTUUID=d969045d-… ochna.live`, `getty@tty2` tự đăng nhập root (phiên root tty2), greeter ở tty1, `ochna-install` có sẵn; `/etc/shadow` không tài khoản nào có mật khẩu; kiểm của `base/build.sh` (khoá SSH, `authorized_keys`, mật khẩu root, chỗ PARTUUID chưa điền) đạt; `base/vm-test.sh` 10 PASS.
- [x] 2. `ochna-install` chạy được từ môi trường live và từ một Linux đang chạy; chọn ổ bằng `/dev/disk/by-id`, hiện dung lượng, model, serial; từ chối ổ chứa hệ thống đang chạy và ổ có phân vùng đang mount; chỉ ghi khi người dùng gõ lại đúng tên ổ; hỏi tên tài khoản, mật khẩu, hostname. — bằng chứng: `base/install-test.sh`: danh sách ổ ghi `virtio-ochnalive … REFUSED: in use` và `virtio-ochnatarget … can be erased`; chọn ổ live exit 2; gõ sai tên exit 2; ổ đích không có chữ ký nào sau hai lần từ chối (`blkid -p`); cài qua prompt chọn ổ theo by-id, gõ lại tên, tài khoản, mật khẩu hai lần, hostname. `base/install-ubuntu-test.sh`: chạy từ Ubuntu 26.04 đang chạy, ổ hệ thống ghi REFUSED: in use. Test đơn vị `tools/ochna-install`: 3/3.
- [x] 3. Cài lên một ổ ảo trống: ESP và root chiếm hết ổ; tháo USB ảo rồi boot vào hệ thống đã cài, greeter chạy, đăng nhập được bằng tài khoản vừa tạo, `sudo` được, mạng có. — bằng chứng: `base/install-test.sh` boot riêng ổ đích: root là `/dev/vda2` với PARTUUID mới, không còn `ochna.live`, hostname `ochna-vm`, `ochna` thuộc nhóm `sudo`, root trên 35 GB (ổ 40 GB), `fstab` và mục boot dùng PARTUUID mới, greeter active; `DISK=… LOGIN_PW=… desktop/login-test.sh` đăng nhập qua greeter bằng mật khẩu đặt lúc cài: phiên `ochna` seat0 tty1, `cosmic-session` chạy, ảnh `build/desktop-first.png`; mạng: `ochna-update` tải được kho trên Pages (tiêu chí 5).
- [x] 4. Còn cắm USB ảo, boot từ ổ đã cài vẫn vào đúng root của ổ đã cài, không lẫn với USB. — bằng chứng: boot với ổ đích bootindex 0 và ổ live gắn kèm: root là partition 2 của `virtio-ochnatarget` với PARTUUID mới. Image cũ (fstab theo nhãn) cùng phép thử rơi vào emergency mode vì `/boot/efi` hai ổ cùng nhãn `OCHNA-ESP`.
- [x] 5. Hệ thống đã cài nhận nguồn kho OchnaOS: `ochna-update` chạy được (thoát 0 hoặc 3). — bằng chứng: trên ổ đã cài `ochna-update` exit 3 (kho thật, không có gì mới vì image dựng từ cùng desktop run với kho).
- [x] 6. ESP không đầy theo thời gian: chỉ giữ số kernel giới hạn (kernel đang chạy và các bản mới nhất), bản cũ hơn tự gỡ khỏi ESP khi cập nhật. — bằng chứng: `esp-sync` giữ `KEEP` bản mới nhất cộng kernel đang chạy; thử với 4 kernel giả mới hơn: ESP còn `6.18.65` (đang chạy), `9.9.2`, `9.9.3`, `9.9.4`, mặc định `9.9.4`; gỡ kernel giả thì ESP chỉ còn `6.18.65`; mỗi kernel 77 MB, 4 bản dùng 307 của 511 MB.
- [x] 7. Chạy `ochna-install` từ một máy ảo Ubuntu 26.04 đang chạy, cài lên ổ ảo thứ hai: ổ hệ thống của máy ảo không đổi, ổ đích boot được như tiêu chí 3. — bằng chứng: `base/install-ubuntu-test.sh` trên image mới: exit 0, bảng phân vùng và ID filesystem của ổ Ubuntu trước và sau giống nhau (`sfdisk -d`, `blkid`), Ubuntu vẫn `running`; ổ đích boot trong máy ảo UEFI mới: root PARTUUID khớp, hostname `ochna-from-ubuntu`, `ochna` thuộc `sudo`, không `ochna.live`.

Ngoài phạm vi vòng 1: mã hoá ổ, cài chung ổ với hệ điều hành khác, trình cài đồ hoạ, ký Secure Boot (P50 đang tắt Secure Boot), gói build ở máy bị kho đè (backlog 4), build lại cùng version kernel (backlog 6), xuất bản kho tự động (backlog 8).

### Đối chiếu SPEC giai đoạn 4c vòng 1

- Done when: 7/7 đạt, bằng chứng ở từng dòng trên.
- Plan khác dự kiến: tiêu chí 6 phần lớn đã có từ 4a (`esp-sync` giữ 3 kernel), chỉ thêm giữ kernel đang chạy; tự đăng nhập live ở tty2 vì greeter giữ tty1; `desktop/login-test.sh` thêm `DISK`, `LOGIN_PW` để đăng nhập tài khoản do trình cài tạo; image ra thêm bản raw nén zstd làm nguồn cài.
- Quyết định giữa chừng (anh): cài thay Windows trên `sdb`, không mã hoá; trình cài chạy được từ Ubuntu đang chạy, vòng 2 cài từ Ubuntu. Agent: Rust không thêm thư viện, chọn ổ bằng by-id và `O_EXCL`, đổi disk GUID, PARTUUID, UUID ext4 khi cài.

Vòng 2: mục "Giai đoạn 4c, vòng 2" bên dưới. USB live là đường dự phòng. Trước vòng 2 anh kiểm tay desktop trên máy ảo (backlog 3).

## Giai đoạn 4c, vòng 2: cài lên P50

Cái gì: cài OchnaOS lên ổ SATA `sdb` của P50 bằng `ochna-install` chạy từ Ubuntu đang chạy; boot OchnaOS bằng menu F12; agent theo dõi lúc cài và đọc journal của lần boot đầu từ Ubuntu.

Vì sao: vòng 1 chỉ chứng minh trong máy ảo; vòng này đưa OchnaOS lên máy thật mà không đụng Ubuntu đang làm việc.

Anh chốt: SSH tắt trên hệ thống đã cài; dùng image base run 46354544731 đang có ở `out/` (đã kiểm sha256, `install-test.sh` 22/22); không kiểm tay trong máy ảo trước; lần đầu chưa cài driver NVIDIA, chạy bằng GPU Intel. Anh tự sao lưu dữ liệu cần giữ trên Windows (`sdb`) trước khi cài.

Done when:
- [x] 1. Trước khi ghi: `fstab`, `crypttab`, cấu hình resume và swap của Ubuntu trên P50 không trỏ tới `sdb`. — bằng chứng (2026-11-30, đọc trên P50): 6 UUID và PARTUUID của `sdb` xuất hiện 0 lần trong `/etc/fstab` và `/proc/cmdline`; không có `/etc/crypttab` và `conf.d/resume`; swap là file `/swap.img` trên NVMe; không gì của `sdb` đang mount. Dữ liệu `Users` của Windows đã chép sang `/mnt/devops/backup-win11-2026-11-30/` (163 GB, rsync exit 0, checksum 6 thư mục chính 0 khác biệt).
- [x] 2. `ochna-install` cài image trên lên `sdb` từ Ubuntu đang chạy, exit 0; bảng phân vùng và ID filesystem của ổ NVMe và ổ HDD trước và sau giống nhau; Ubuntu boot lại bình thường. — bằng chứng: 2026-11-30 22:00 (giờ VN) `ochna-install` (`5f813ea`) qua `script`, `COMMAND_EXIT_CODE="0"` (`build/install-p50.log`), ghi 12819 MiB lên `sdb`, root PARTUUID `38adf78e-…`; `lsblk` (kích thước, PTUUID, PARTUUID, UUID, nhãn, sector đầu) của `nvme0n1` và `sda` giống hệt trước khi cài và sau reboot; Ubuntu boot lại 22:03, root `/dev/nvme0n1p2`. Trạng thái `degraded` do `lxc-net.service` hỏng, đã hỏng từ các lần boot 2026-11-13 và 2026-11-15, không liên quan.
- [x] 3. Chọn `sdb` ở menu F12: OchnaOS vào greeter trên màn hình laptop, đăng nhập được bằng tài khoản vừa tạo, Wi-Fi kết nối được, `ochna-update` thoát 0 hoặc 3. — bằng chứng: lần cài thứ hai (2026-11-30 22:49, image base run 46448518386, có `polkitd`): boot `377e96c6…` từ menu F12, greeter và đăng nhập `gino` (anh làm); journal: `wlp4s0` `CTRL-EVENT-CONNECTED`, DHCP `192.168.1.221`, "Activation: successful"; ảnh màn hình: `ochna-update` tải `InRelease` và `Packages` từ `ginotrinh.github.io/33-ochna-os`, in "nothing new", exit 3. Lần cài thứ nhất (image không có `polkitd`) hỏng tiêu chí này: NetworkManager từ chối "Not authorized to control networking".
- [x] 4. Hệ thống đã cài không nghe SSH (cổng 22 đóng, `ssh.socket` không bật). — bằng chứng: trình cài in "SSH disabled on the installed system"; trên P50 `ss -ltn` không có socket TCP nào đang nghe (ảnh màn hình); journal không có `ssh.socket`, `ssh.service`, chỉ có `sshd-unix-local.socket` (AF_UNIX, chỉ trong máy, do `systemd-ssh-generator`).
- [x] 5. Boot lại Ubuntu: agent đọc journal của lần boot OchnaOS từ `sdb` (mount chỉ đọc); lỗi gặp được ghi thành backlog kèm dòng log. — bằng chứng: từ Ubuntu, `mount -o ro,noload` root của `sdb`, `journalctl -D` (`build/ochna-journal.log` lần boot 1, `build/ochna-journal-2.log` lần boot 2, 2459 dòng); lần boot 2 kết thúc bằng Restart ("Syncing filesystems", "Journal stopped"); lỗi còn lại ghi vào backlog HANDOFF (mục 10 tới 13).

### Đối chiếu SPEC giai đoạn 4c vòng 2

- Done when: 5/5 đạt, bằng chứng ở từng dòng trên.
- Plan khác dự kiến: lần cài đầu thiếu `polkitd` (gói Recommends, image cài không Recommends) nên Wi-Fi, Restart, Shut down hỏng; thêm `polkitd`, pipewire, upower, bluez và các gói khác vào `desktop/packages.txt`, dựng lại image, cài lại `sdb`. `login-test.sh` thêm kiểm quyền polkit của phiên đăng nhập, vì bài thử chạy bằng root không thấy lỗi này. `sudo init 6` không chạy trên Ubuntu 26.04 (không có `telinit`), không phải lỗi của OchnaOS.
- Quyết định giữa chừng (anh): tắt SSH; image đang có ở `out/`; bỏ kiểm tay trong VM; chưa cài NVIDIA; cài lại thay vì vá tại chỗ. Agent: thêm các gói laptop cùng lúc với `polkitd`.

Ngoài phạm vi vòng 2: driver NVIDIA (Quadro M2000M, Maxwell; Ubuntu đề xuất `nvidia-driver-580`), xoá mục Windows trong firmware và GRUB, cài kho OchnaOS lên Ubuntu.

## Giai đoạn 5, vòng 1: driver NVIDIA trên P50

Cái gì: OchnaOS trên `sdb` chạy driver NVIDIA 580 (DKMS, build cho kernel OchnaOS) cho GPU rời Quadro M2000M; màn hình laptop vẫn do GPU Intel vẽ, GPU rời dùng để chạy ứng dụng nặng (render offload) và cho các cổng DP nối vào nó. Đường cài là một gói tuỳ chọn trong kho OchnaOS, image không chứa driver.

Vì sao: `nouveau` không chạy được ứng dụng 3D và CUDA trên GPU rời; Ubuntu trên cùng máy đã chạy `nvidia-driver-580` (580.178.04), nên phần cứng và bản driver đã có tiền lệ, còn đường DKMS trên kernel OchnaOS thì chưa.

Done when:
- [x] 1. Kho OchnaOS có gói `ochna-p50-nvidia` chỉ khai báo phụ thuộc vào gói NVIDIA của Ubuntu, không chứa file nhị phân NVIDIA; image base không đổi. — bằng chứng: apt run 46463181706 (2026-11-30 23:33, desktop run 46350313900) build và deploy đạt; `dists/stable/main/binary-amd64/Packages` trên Pages có `ochna-p50-nvidia` 2026.11.30, `Depends: nvidia-driver-580, linux-ochna, mesa-utils`, sha256 `8f86525f…` khớp file tải về; gói chỉ có `/usr/bin/ochna-p50-nvidia-check` (sha256 trùng bản trong repo) và `copyright`; `git diff a294a5a^..HEAD` của `base/build.sh`, `base/rootfs`, `desktop/packages.txt`, `base.yml` rỗng.
- [x] 2. Trong máy ảo của `install-test.sh`: cài `ochna-p50-nvidia` thoát 0, `dkms status` báo `installed` cho kernel OchnaOS, initrd trên ESP được dựng lại sau khi cài, ESP còn trống ít nhất 100 MB. — bằng chứng: 2026-11-30 23:30 `base/nvidia-vm-test.sh` 10/10 (`build/nvidia-vm-test.log`), gói `ochna-p50-nvidia_2026.11.30_all.deb` sha256 `aca06c9d…`, image base run 46448518386: `apt-get install` exit 0, `nvidia-driver-580` 580.178.04, `dkms status` installed cho 6.18.65-ochna, initrd `/boot/efi/ochna/6.18.65-ochna/initrd.img` mới hơn lúc cài và có `modprobe.d/nvidia-graphics-drivers.conf`, ESP còn 434 MB; reboot: module `nvidia` có cho kernel đang chạy, `cosmic-greeter` active. Máy ảo không có GPU NVIDIA nên chưa chứng minh driver chạy trên phần cứng (tiêu chí 4).
- [x] 3. Trước khi cài trên P50: có cách boot OchnaOS không nạp module NVIDIA, và anh đã boot thử bằng cách đó một lần. — bằng chứng: menu systemd-boot `e`, thêm `module_blacklist=nvidia,nvidia_drm,nvidia_modeset,nvidia_uvm`; `~/ochna-blacklist-boot.txt` (2026-11-30 23:43) có đúng chuỗi đó trong `/proc/cmdline`; journal: hai lần boot 23:40 và 23:55 có `module_blacklist`, cả hai kết thúc "Journal stopped".
- [x] 4. Trên P50 sau khi cài và reboot: `nouveau` không nạp, `nvidia_drm` có `modeset` bằng `Y`, `nvidia-smi` thấy Quadro M2000M; greeter hiện trên màn hình laptop, đăng nhập được, Wi-Fi và Restart vẫn chạy. Bằng chứng do một script anh chạy trong phiên đăng nhập ghi ra file, agent đọc từ Ubuntu. — bằng chứng: `~/ochna-nvidia-install.log`: cài `ochna-p50-nvidia` trong lần boot có chặn NVIDIA, `update-initramfs` dựng `/boot/initrd.img-6.18.65-ochna`, `ochna-esp-sync` chép lên ESP, `COMMAND_EXIT_CODE="0"` (23:58:54); `sudo reboot` dừng sạch ("Journal stopped" 23:59:08). Lần boot 23:59:30 không có `module_blacklist`: journal có "NVRM: loading … 580.178.04", `wlp4s0` `CTRL-EVENT-CONNECTED`, `cosmic-greeter` mở phiên cho `gino`; `~/ochna-nvidia-check.log` (2026-12-01 00:00, session wayland): `nouveau` không nạp, `nvidia_drm` modeset `Y`, `nvidia-smi` "Quadro M2000M, 580.178.04, P8", `dkms status` installed cho 6.18.65-ochna, NetworkManager connected, polkit network-control và reboot đạt, "all checks passed".
- [x] 5. Từ phiên đăng nhập của anh, một ứng dụng chạy bằng GPU rời (render offload) báo renderer là NVIDIA; chạy không offload thì renderer là Intel. — bằng chứng: cùng `~/ochna-nvidia-check.log`: không offload `glxinfo -B` renderer "Mesa Intel(R) HD Graphics P530"; `__NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia` renderer "Quadro M2000M/PCIe/SSE2"; EGL Wayland (`__EGL_VENDOR_LIBRARY_FILENAMES=…/10_nvidia.json eglinfo -p wayland`) vendor NVIDIA, renderer Quadro M2000M.

### Đối chiếu SPEC giai đoạn 5 vòng 1

- Done when: 5/5 đạt, bằng chứng ở từng dòng trên.
- Plan khác dự kiến: gói thêm `mesa-utils` vào `Depends` và chứa `ochna-p50-nvidia-check` thay cho script trong `tools/`; máy ảo chạy hai lần, lần hai với đúng bản gói phát hành. Trên P50, image không có lệnh `script` (gói `bsdutils`), anh cài `bsdutils` trước bước cài gói; thêm `bsdutils` vào `desktop/packages.txt` cho image sau.
- Quyết định giữa chừng (anh): gói tuỳ chọn thay vì đưa vào image; tên `ochna-p50-nvidia`, gói chỉ cho P50 có `p50` trong tên.

Ngoài phạm vi vòng 1: tiết kiệm pin (GPU này không có Runtime D3, cả `nouveau` lẫn driver NVIDIA đều giữ GPU bật); âm thanh qua cổng của GPU rời (`01:00.1` lỗi -22 do kernel OchnaOS không cấp được BAR, trên kernel Ubuntu chạy bình thường); DKMS build lại khi có kernel mới (sớm nhất lượt kernel 2026-12-07, vòng sau); màn hình ngoài.

## Giai đoạn 5, vòng 2: âm thanh Bluetooth

Cái gì: tai nghe hoặc loa Bluetooth của anh ghép, kết nối và phát âm thanh trên OchnaOS ở P50; image sau có sẵn plugin Bluetooth của PipeWire.

Vì sao: journal OchnaOS (boot 2026-11-30 23:59) có `wireplumber`: "PipeWire's BlueZ SPA plugin is missing or broken. Bluetooth devices will not be supported."; image không có `libspa-0.2-bluetooth`, Ubuntu trên cùng máy có (1.6.2). Dòng `hci0: Reading supported features failed (-16)` cũng có trên kernel Ubuntu, không phải nguyên nhân.

Done when:
- [x] 1. `desktop/packages.txt` có `libspa-0.2-bluetooth`; image base dựng trên CI sau thay đổi này có gói đó, và trong máy ảo phiên đăng nhập qua greeter không có dòng "BlueZ SPA plugin is missing". — bằng chứng: image base run 46563845057 (`87f1eb2`, 536 gói), `desktop/login-test.sh` 2026-12-01 10:06 (`build/bt-login-test.log`): đăng nhập qua greeter tạo phiên `ochna` trên seat0, "PASS wireplumber BlueZ SPA plugin" (WirePlumber của `ochna` chạy, journal không có "BlueZ SPA plugin is missing"), "PASS greeter WirePlumber Bluetooth off", polkit 4/4, ảnh `build/desktop-first.png`.
- [x] 2. Trên P50 sau khi cài `libspa-0.2-bluetooth` và đăng nhập lại: journal của phiên không còn dòng "BlueZ SPA plugin is missing"; `wpctl status` có thiết bị Bluetooth. — bằng chứng: `~/ochna-bt-install.log` cài `libspa-0.2-bluetooth` 1.6.2-1ubuntu1.3, `COMMAND_EXIT_CODE="0"` (2026-12-01 09:05); journal các lần boot sau (09:11, 09:21): WirePlumber của `gino` không còn dòng "BlueZ SPA plugin is missing"; `~/ochna-bt-1.log` `wpctl status` có `LES-105 [bluez5]`.
- [x] 3. Thiết bị Bluetooth của anh ghép và kết nối được từ applet Bluetooth của COSMIC, hiện thành đầu ra âm thanh với profile A2DP, anh nghe được âm thanh phát ra. — bằng chứng: loa LES-105 ghép bằng applet; `~/ochna-bt-2.log` (09:09): `bluetoothctl devices Connected` có LES-105, sink mặc định `bluez_output.0A:5D:F9:35:89:54`; anh nghe được `pw-play Front_Left.wav`; `~/ochna-bt-4.log`: `api.bluez5.profile` `a2dp-sink`, codec `sbc`.
- [x] 4. Sau khi reboot, thiết bị tự kết nối lại (hoặc kết nối bằng một lần bấm trong applet) và vẫn phát được. — bằng chứng: lần đầu hỏng: sau reboot loa nối vào WirePlumber của greeter (journal 09:11: endpoint của greeter đăng ký 8.1 s, loa nối 8.4 s, greeter gỡ endpoint 14.0 s), không có tiếng tới khi ngắt và nối lại. Sau khi tắt `monitor.bluez` cho greeter: journal boot 09:21: greeter không đăng ký endpoint, WirePlumber của `gino` đăng ký 17.5 s, loa tự nối 20.4 s ("fd(31) ready"); `~/ochna-bt-4.log` `Connected: yes`, `Trusted: yes`, `a2dp-sink`; anh nghe được mà không bấm gì. Lần phát đầu mất vài trăm ms đầu câu (backlog 16).

### Đối chiếu SPEC giai đoạn 5 vòng 2

- Done when: 4/4 đạt, bằng chứng ở từng dòng trên.
- Plan khác dự kiến: tiêu chí 4 hỏng lần đầu vì WirePlumber của greeter giữ loa lúc boot; thêm cấu hình tắt Bluetooth cho greeter (`desktop/greeter/`). Bản đầu tạo thư mục lúc build (`67eabf9`) làm thư mục thuộc `root`, greeter không chạy, `login-test.sh` bắt được ở image base run 46561124617 trước khi lên máy thật; bản sửa dùng `tmpfiles.d` (`87f1eb2`). `login-test.sh` bị ngắt hai lần vì máy reboot giữa chừng.
- Quyết định giữa chừng (anh): thử bằng loa Bluetooth LES-105 (tai nghe Logitech đi qua bộ chuyển USB, không phải Bluetooth); lỗi mất đầu câu ở lần phát đầu để vào backlog 16. Agent: tắt Bluetooth cho greeter thay vì tắt greeter khỏi âm thanh hẳn.

Ngoài phạm vi vòng 2: micro của tai nghe (profile HFP); hệ thống đã cài tự nhận gói mới thêm vào image qua `ochna-update` (hiện chỉ image mới có).

## Giai đoạn 6: từ bật máy tới desktop (vòng 1, 2, 3 đã duyệt; vòng 3b đã duyệt; vòng 4 phác thảo)

Cái gì: mỗi màn hình từ lúc thoát firmware Lenovo tới desktop mang giao diện OchnaOS, và mỗi lần chuyển cảnh giữa hai màn là một hiệu ứng mượt có chiều sâu (phóng, xoay, mờ dần kiểu 3D), không chớp đen, không lộ chữ log.

Vì sao: hiện menu systemd-boot là chữ nhỏ, kernel và systemd in log chữ (cmdline không có `quiet splash`, image không có Plymouth), chỉ greeter và desktop có giao diện ochna-aero.

Ràng buộc chung cho mọi vòng:
- Mỗi chuyển cảnh không có khung hình đen hoặc khung hình chữ log; quay màn hình P50 ở 60 khung hình/giây để kiểm.
- Chạy trên P50 với màn hình Intel, cả khi cài `ochna-p50-nvidia`.
- Logo hoa mai là một tài sản chung cho các vòng, có giấy phép tự do, ghi vào `docs/ASSETS.md`; tiêu chí và prompt tạo ảnh ở `docs/logo-prompt.md`.
- Chữ trên mọi màn hình là tiếng Anh; màu theo `gino-style.css` của gaos (nền `--page-bg` phủ toàn màn hình, kính `--surface`, chữ `--text`, nhấn `--accent` `#1559a8`).

Ngoài phạm vi: màn logo Lenovo của firmware; mã hoá ổ đĩa và màn mở khoá trước kernel.

Câu hỏi mở (trả lời khi duyệt từng vòng):
- "Mượt như 3D" đo bằng gì ngoài 60 khung hình/giây: thời lượng mỗi chuyển cảnh, kiểu hiệu ứng cho từng chỗ.

### Vòng 1: menu khởi động

Cái gì: menu chọn hệ điều hành và kernel có giao diện đồ hoạ thân thiện, chữ lớn đọc được trên màn hình P50, lấy ý tưởng từ menu khởi động của Kali Linux.

Done when:
- [x] 1. Menu hiện trên P50 đúng bố cục dưới: nền `--page-bg` phủ toàn màn, khung kính, chữ tiếng Anh cao 28 điểm logic (56 px thật), dòng cao 56 điểm logic. — bằng chứng: ảnh anh chụp màn P50 4K 2026-12-01 (nền, khung kính, chữ 28 điểm logic, logo, dòng lệnh, phím), gói `ochna-boot_0.1.0+ochna24` từ apt run `46693385504`.
- [x] 2. Đủ 6 mục theo thứ tự dưới; mỗi mục chạy đúng việc của nó bằng bàn phím: OchnaOS (kernel mới nhất), Other kernels (danh sách con, chọn kernel cũ còn trên ESP), UEFI firmware settings, Ubuntu 26.04 trên ổ kia, Reboot, Power off. — bằng chứng: OchnaOS, Ubuntu 26.04, UEFI firmware settings trên P50 2026-12-02; Reboot và Power off trên P50 2026-12-04 (anh báo trong chat); Other kernels 2026-12-07: menu và danh sách con có `6.18.67` (default) và `6.18.65` (clip #80, #81), chọn bản cũ thì boot vào `Linux version 6.18.65-ochna` (`build/p50-run35-kernel.log`, clip #81 `uname -r` ra `6.18.65-ochna`).
- [x] 3. Đếm ngược 5 giây bằng vòng tròn rồi tự vào OchnaOS; bấm phím bất kỳ thì dừng. — bằng chứng: video P50 2026-12-02 (`IMG_0016.mov`, anh gửi trong chat): menu hiện ngay sau logo Lenovo, vòng 5 giây chạy hết rồi tự vào OchnaOS; bấm phím thì vòng dừng (anh thử 2026-12-01).
- [x] 4. Cập nhật kernel qua `ochna-update` vẫn tự thêm mục mới vào menu như 4a. — bằng chứng: P50 2026-12-07 lần thử 35, `ochna-update` cài `linux-ochna 6.18.67-1ochna+ochna15` thoát `exit=0`, log có `ochna-esp-sync: default boot menu; on ESP: 6.18.67-ochna 6.18.65-ochna`, ESP có `ochna-6.18.67-ochna.conf` và `ochna-6.18.65-ochna.conf`; clip #80 (`IMG_0080.MOV`) menu ghi mục mặc định `6.18.67-ochna`.
- [x] 5. Chọn một mục Linux thì chạy chuyển cảnh 400 ms: logo phóng vào giữa màn, khung menu lùi và mờ dần, không giật (quay màn hình P50, không có khung hình đứng hoặc nhảy), kết thúc bằng khung chỉ còn logo giữa màn trên nền `--page-bg`, là khung đầu của màn chờ vòng 2. — bằng chứng: video quay chậm 120 khung/giây trên P50 2026-12-03 (`IMG_0025.MOV`, gói `ochna-boot 0.1.0+ochna25` cài qua `apt upgrade`, theo `/var/log/apt/history.log` của OchnaOS), mục OchnaOS mặc định: từ 11.90 giây menu bắt đầu đổi, khung menu thu dần vào trong (cắt khung gốc: mép trái từ x≈155 sang 225, mép phải từ x≈890 sang 835, khoảng dòng 55 xuống 47 px trong 0.17 giây) và mờ dần, logo bay vào giữa và to dần, không khung đen, không nhảy, khoảng 12.10 giây chỉ còn logo giữa màn. Bóng đôi ở mép chữ là màn LCD chuyển chậm khi quay bằng điện thoại, không phải khung hỏng.
- [x] 6. Menu lỗi hoặc không chạy được thì máy vẫn vào được OchnaOS mà không cần ổ USB. — bằng chứng: anh giữ Space lúc bật P50 2026-12-02 thì menu chữ của systemd-boot hiện và vào được OchnaOS; `loader.conf` có `default menu.conf`, `timeout 0` sau khi cài gói.
- [x] 7. Phím E mở dòng lệnh của mục Linux đang chọn để sửa trước khi vào; phím L (xem log chữ) thuộc vòng 2, vòng 1 không hiện L ở dòng phím. — bằng chứng: anh thử trên P50 2026-12-02, bấm E rồi Enter thì vào OchnaOS ("E ổn").
- [x] 8. Mũi tên lên xuống: thanh chọn trượt sang dòng mới trong khoảng 120 ms, chậm dần về cuối, không nhảy; dòng đang chọn nổi lên kiểu 3D nhẹ (bóng đổ dưới thanh, thanh to hơn dòng vài phần trăm), các dòng khác hơi mờ. Kiểm trong QEMU trước, đo trên P50 sau (quay màn hình, không có khung hình nhảy cóc). — bằng chứng: video P50 2026-12-02 (`IMG_0019.mov`, 30 khung/giây, bản có WC qua mục test): mỗi lần bấm, thanh qua 1 đến 3 khung trung gian có vệt chuyển động giữa hai dòng rồi dừng đúng dòng, không nhảy cóc, không để vết; bóng đổ và các dòng mờ hiện đúng.

Quyết định (anh, 2026-12-01): tự viết ứng dụng UEFI bằng Rust thay cho menu của systemd-boot; bố cục dưới anh đã duyệt, chi tiết từng phần anh cho sau.

Bố cục (theo khung menu live của Kali, ảnh mẫu `~/Pictures/ochna-logo/kali-live-menu-reference.png`), màn 3840x2160, scale 2, số đo theo điểm logic:

```
┌──────────────────────────────────────────────────────────────────┐
│ nền --page-bg phủ toàn màn: #4a90d6 ở trên nhạt dần tới #eef6fd,  │
│ ba đốm màu loang                                                 │
│                      [logo hoa mai 160]                          │
│                           OchnaOS                                │
│      ┌──────────────────────────────────────────────────┐        │
│      │               OchnaOS boot menu                  │        │
│      │ ▶ OchnaOS                  6.18.65    (default)  │        │
│      │   Other kernels                              ›   │        │
│      │   UEFI firmware settings                         │        │
│      │   Ubuntu 26.04                                   │        │
│      │   Reboot                                         │        │
│      │   Power off                                      │        │
│      └──────────────────────────────────────────────────┘        │
│   > linux /ochna/6.18.65/vmlinuz root=PARTUUID=… quiet splash     │
│                (5) Booting OchnaOS in 5 s                        │
│   ↑↓ Select   Enter Boot   E Edit   Esc Stop   (L Show boot log: vòng 2) │
└──────────────────────────────────────────────────────────────────┘
```

- Khung menu: kính `--surface`, viền `--border`, bo góc 20, dòng cao 56, chữ 28 Roboto Condensed màu `--text`; dòng đang chọn nền `--accent`, chữ trắng.
- Tiêu đề "OchnaOS" dùng Lora màu `--heading`.
- Dòng dưới khung để trống; chỉ hiện dòng lệnh khi bấm E để sửa (chữ đơn cách) hoặc thông báo lỗi (anh chốt 2026-12-02, bỏ dòng lệnh của mục đang chọn vì không cần).
- Thứ tự mục (anh chốt 2026-12-01): OchnaOS (kernel mới nhất), Other kernels, UEFI firmware settings, Ubuntu 26.04, Reboot, Power off.
- Other kernels: Enter mở danh sách con các kernel còn trên ESP, Esc quay lại; chỉ hiện khi ESP có từ 2 kernel.
- UEFI firmware settings (anh chốt giữ 2026-12-01): khởi động lại thẳng vào màn cài đặt BIOS của P50.
- Ubuntu 26.04: nạp bộ khởi động của Ubuntu trên ổ kia, không cần F12.
- Đếm ngược 5 giây bằng vòng tròn giống vòng context của Beauty Chat: cung ngắn dần, số giây còn lại ở giữa vòng; bấm phím bất kỳ thì dừng đếm ngược và vòng biến mất.
- Chuyển sang vòng 2: logo phóng vào giữa màn, khung menu lùi và mờ dần; màn chờ bắt đầu với logo ở đúng chỗ đó.

### Vòng 2: màn chờ hoa mai

Cái gì: từ lúc kernel nạp tới lúc greeter sẵn sàng, màn hình chỉ có logo hoa mai và một thanh tiến trình chạy mượt, không có chữ log, không có màn đen.

Vì sao: số đo nền trên P50 (gói ochna25, `IMG_0025.MOV` đo 4 khung/giây, sai số khoảng 0.25 giây): từ Enter ở menu tới khung đăng nhập 11.35 giây, gồm 1.5 giây chỉ có logo, 5.1 giây log chữ, 1.3 giây đen khi kernel đổi từ simpledrm sang i915, 1.9 giây đen cộng 0.5 giây xám từ lúc greeter khởi động tới khung đầu của cosmic-comp, 0.25 giây hình nền trước khung đăng nhập. Cmdline đang dùng không có `quiet`, image không có màn chờ.

Done when:
- [x] 1. Từ khung cuối của vòng 1 (logo giữa màn) tới greeter, không khung nào có chữ log hay con trỏ; quay P50 120 khung/giây để kiểm. Log vẫn đọc được bằng `journalctl -b`. — bằng chứng: lần thử 31 trên P50 (2026-12-06, clip #71 120 khung/giây, `build/p50-run31-*`): xem khung mỗi 0.5 s từ 47.5 s (Enter) tới 58.5 s (khung đăng nhập), chỉ có logo, thanh và khung đăng nhập, không chữ log, không con trỏ; log của lần boot vẫn đọc được bằng `journalctl -b` (`build/p50-run31-journal.log`).
- [x] 2. Màn chờ: nền `--page-bg` phủ toàn màn, logo hoa mai đúng vị trí và cỡ của khung cuối vòng 1 (không nhảy khi chuyển), thanh tiến trình dưới logo theo màu `--accent`. — bằng chứng: lần thử 31 trên P50 (2026-12-06, clip #71 120 khung/giây, `build/p50-run31-*`): nền phủ toàn màn, logo giữa màn, thanh xanh `--accent` ngay dưới logo; logo không nhảy lúc đổi từ simpledrm sang i915 (52 đến 54 s) và lúc compositor tiếp quản (57.0 s).
- [x] 3. Thanh đi từ rỗng tới đầy theo tiến độ khởi động thật, không đứng yên quá 1 giây, đầy khi greeter sẵn sàng. — bằng chứng: lần thử 32 trên P50 (2026-12-06, clip #72 120 khung/giây, `build/p50-run32-*`): thanh hiện từ 74.75 s, leo theo dốc (nửa giây nào cũng tăng không quá khoảng 14 %), tới 99 % ở khoảng 80.5 s rồi đứng ở đó tới lúc compositor tiếp quản và thanh biến mất ở 82.5 s, khung đăng nhập khoảng 84.0 s; chỗ đứng yên dài nhất là 0.6 đến 0.75 s lúc simpledrm đổi sang i915 (clip 78.25 đến 78.75 s), dưới 1 s; anh chốt 2026-12-06 rằng 99 % tính là đầy (em nêu hai lựa chọn, anh chọn tính là đầy); log có `bar 99.0 %` ở 7.889 s, sau lúc nhả master 7.157 s.
- [x] 4. Từ Enter ở menu tới khung đăng nhập, panel không tắt nguồn lần nào và không có khung đen hay xám: khung logo nằm yên tới khi compositor vẽ khung đầu (vòng 3 tiêu chí 1). Kiểm bằng clip 120 khung/giây và log `drm.debug=0x04` không có dòng `forcing full modeset` hay `turn panel power off` trên eDP trước khi đăng nhập. Đúng cả khi cài `ochna-p50-nvidia`. — bằng chứng: lần thử 31 trên P50 (2026-12-06, clip #71 120 khung/giây, `build/p50-run31-*`): log `drm.debug=0x04` có `forcing full modeset` 0, `turn panel power off` 0, `WARNING:` 0, `kept firmware eDP link` 5; lệnh `set_plane` đầu tiên trên i915 (5.698 s theo đồng hồ của màn chờ) ra `[CRTC:56:pipe A] enable: yes [fastset]`; độ sáng clip quét 60 khung/giây từ 46.5 s tới 60 s nằm trong 106.8 đến 110.8, không khung tối hay xám; máy có `nvidia-drm` nạp.
- [x] 5. Xem log chữ khi cần: Esc trong màn chờ hiện log của journal do màn chờ tự vẽ; phím L ở menu vòng 1 vào OchnaOS có console chữ và log thay màn chờ (bỏ `quiet`, bật lại fbdev; dòng phím của menu hiện L). — bằng chứng: P50, gói ochna30. Phím L (2026-12-06, `build/p50-run34-splash-test-report.txt`, clip #74): boot không `quiet`, có `ochna.splash=0` và `/dev/fb0`, 0 dòng `ochna-splash:`. Phím Esc (2026-12-07, `build/p50-run35-splash-test-report.txt`): 2 lần bấm giả cho đúng 1 mở (6.609 s) và 1 đóng (8.107 s), `RESULT Esc key: PASS`; log journal hiện trên panel thật và màn chờ trở lại (clip #75, 2026-12-07). Chuyện lạ đã biết: lần thử 34b có thêm 3 lần đổi trạng thái không có phím giả tương ứng, chưa rõ nguyên nhân, không lặp lại ở lần sau; anh chọn tính là đạt ngày 2026-12-07 và sẽ báo nếu còn gặp.
- [x] 6. Từ Enter tới khung đăng nhập không dài hơn số nền 11.35 giây quá 1 giây. — bằng chứng: lần thử 31 trên P50 (2026-12-06, clip #71 120 khung/giây, `build/p50-run31-*`): Enter khoảng 47.3 s, khung đăng nhập 58.5 s, tức khoảng 11.2 s, đo khi `drm.debug` bật (số nền 11.35 s đo khi tắt).
- [x] 7. Màn chờ hỏng (thiếu theme, GPU không nhận) thì máy vẫn vào greeter, không treo. Log đọc bằng phím L ở menu hoặc `journalctl -b -1` ở lần boot sau. — bằng chứng: QEMU với gói đã phát hành `ochna-splash 0.1.0+ochna31` và `ochna-boot 0.1.0+ochna31` (desktop run 47872679717, apt run 47877968934), dòng lệnh boot thật, `tools/ochna-splash/vm-broken-test.sh` ALL PASS (`build/vm-broken-ochna31.txt`, ảnh `build/splash-broken-*.png` có màn đăng nhập). `cosmic-greeter` active lúc: bình thường 4.6 s; binary chết ngay 4.5 s; màn chờ treo (SIGSTOP) 7.6 s, có dòng `--release: no answer ... killing it`; thiếu backdrop 4.9 s (ứng với "thiếu theme" vì hình nằm trong binary); `nomodeset` 4.4 s (ứng với "GPU không nhận"; không có card nào thì greeter cũng không chạy được nên không thử). Log các boot hỏng đọc được bằng `journalctl -b -N`; phím L đã đạt ở tiêu chí 5. Bản `ochna30` trước đó trượt ca treo (`greeter=failed`, `build/vm-broken-old-ochna30.txt`). P50 chưa chạy gói này.
- [x] 8. Máy đã cài nhận màn chờ qua `apt upgrade`, không cần cài lại image. — bằng chứng: lần thử 33 trên P50 (2026-12-06, clip #73, `build/p50-run33-*`): `sudo ochna-update` thoát `exit=0`, danh sách thay đổi (33 thay đổi) có `Inst ochna-splash (0.1.0+ochna28)` và `Inst linux-ochna [6.18.65-2ochna] (6.18.65-2ochna+ochna13)`; sau đó `dpkg` ghi `ochna-splash` và `linux-ochna` ở trạng thái `ii`, `/etc/initramfs-tools/hooks/ochna-splash` và `/usr/local/bin/ochna-splash` không còn (bản cài tay đã bị gói thay), `/usr/bin/ochna-splash` có mặt, `lsinitramfs` đếm 3 mục màn chờ, initrd trên ESP giống `/boot`; lần boot sau đó: `set_plane` trên i915 ở 5.62 s là `[fastset]`, `forcing full modeset` 0, `turn panel power off` 0, thanh hiện từ 108.0 s tới 115.25 s trong clip rồi biến mất, logo tới khung đăng nhập 117.0 s, độ sáng quét 60 khung/giây chỉ 111.2 đến 115.6; không cần cài lại image.

Ngoài phạm vi: giao diện greeter (vòng 3); màn tắt máy và khởi động lại.

Đối chiếu SPEC (2026-12-08):
- Done when: 8/8 đạt, bằng chứng ghi trên từng dòng. Tiêu chí 1 tới 6 và 8 đo trên P50; tiêu chí 7 đo ở QEMU với gói đã phát hành (`ochna31`), P50 chưa chạy gói này.
- Khác kế hoạch: tiêu chí 7 làm lộ một lỗi thật (màn chờ treo thì không có màn đăng nhập) nên thêm bản sửa `--release` và dòng log nguồn phím Esc; bài thử trên P50 chuyển sang tự động (`ochna-splash-test`).
- Còn nợ: lần thử 34b có 3 lần log nháy chưa rõ nguyên nhân (anh chọn tính đạt, sẽ báo nếu gặp lại); đoạn thanh đứng khoảng 0.6 s lúc simpledrm đổi sang i915 chưa sửa.
- Quyết định giữa chừng: anh chọn tính tiêu chí 5 đạt (2026-12-07) và chọn phát hành bản sửa (2026-12-07); em chọn thời gian chờ 3 s trước khi tắt cưỡng bức màn chờ.

Quyết định (anh, 2026-12-03):
- Màn chờ tự viết bằng Rust (luật 11), không dùng Plymouth, để tự bảo trì và ít phụ thuộc. Phần giữ hình khi kernel đổi chế độ màn hình và phần trao màn hình cho greeter thuộc phạm vi vòng này.
- Thanh đứng yên tối đa 1 giây (tiêu chí 3) và chậm hơn số nền tối đa 1 giây (tiêu chí 6) là mức mặc định; anh nới sau khi đo nếu cần.

Quyết định (anh, 2026-12-04):
- Cmdline của OchnaOS có `drm_kms_helper.fbdev_emulation=0`: client fbdev của kernel không đặt mode lúc driver GPU lên. Màn hình không còn console chữ. Tắt fbdev một mình chưa giữ được logo: i915 còn bỏ framebuffer firmware lớn hơn nửa vùng nhớ dành riêng và tắt plane chính lúc probe, nên cần thêm bản vá `kernel/patches/0002`.
- Vá i915 để chuyển cấu hình firmware không tắt panel: mở ngày 2026-12-05 (quyết định dưới).

Duyệt: tiêu chí 4, 5, 7 sửa theo quyết định tắt fbdev, ngày 2026-12-04.

Duyệt: tiêu chí 4 sửa (không tắt panel, không khung đen hay xám tới khung đăng nhập), ngày 2026-12-05.

Quyết định (anh, 2026-12-05):
- Làm xong đoạn từ menu tới màn đăng nhập cho mượt rồi mới làm việc khác; thứ tự: vá i915 trước (tiêu chí 4b), rồi vòng 3.
- Mở backlog 20: vá kernel OchnaOS để i915 giữ cấu hình đường hình firmware đã đặt khi compositor xin đúng mode đó. Nguyên nhân đo trên P50 (`logs/notes.2026.12.md`, 2026-12-05): firmware bật SSC cho PLL của eDP (`DPLL_CTRL1` 0x11) và đặt M/N theo xung nhịp đã trải phổ; i915 Skylake không bao giờ bật SSC (0x1; upstream master đọc 2026-12-05 cũng vậy), nên so sánh fastset trượt ở `dpll_hw_state`, `dp_m_n`, `crtc_clock` và i915 tắt panel để đặt lại.

### Vòng 3: màn đăng nhập

Cái gì: từ khung đầu của compositor tới khung đăng nhập là một cảnh liền: compositor mở đầu bằng đúng khung logo của màn chờ, rồi logo mờ đi và khung đăng nhập hiện dần trên cùng nền.

Vì sao: clip P50 lần thử thứ 6 (`IMG_0044.MOV`, 2026-12-04): sau logo có nháy đen khoảng 40 ms (panel tắt nguồn), nền tối 4.35 giây, màn xám khoảng 1.15 giây, rồi khung đăng nhập bật lên không hiệu ứng.

Done when:
- [x] 1. Khung đầu tiên compositor đưa lên màn giống khung cuối màn chờ: nền `--page-bg`, logo cùng vị trí và cỡ; không khung tối hay xám nào trước nó (clip 120 khung/giây). — bằng chứng: lần thử 25 (`IMG_0063.MOV`): vùng logo trước và sau lúc compositor khởi động (clip 63.0, 64.9, 65.3, 66.0 s; compositor bắt đầu ở khoảng 65.1 s) chênh trung bình dưới 1/255, 0 điểm ảnh chênh quá 20; mức sáng toàn khung 119-122 từ 55.5 tới 66.3 s, không khung tối hay xám.
- [x] 2. Sau khung đó, logo mờ đi và khung đăng nhập hiện dần trong 500 ms, đường cong chậm ở hai đầu, nền đứng yên. Log compositor: mỗi khung tăng không quá 0.1; khung bị chậm thì hiệu ứng chậm theo chứ không nhảy. Clip 120 khung/giây không có khung nhảy hay đứng. — bằng chứng: lần thử 27 log `greeter in` 29 bước trong 517 ms, bước không quá 0.05 (giới hạn 25 ms mỗi khung); clip 63 vùng khung đăng nhập sáng dần đều 160 tới 170 trong khoảng 400 ms (40 mẫu/giây), không nhảy, không đứng.
- [x] 3. Từ Enter ở menu tới lúc gõ được mật khẩu không dài hơn số nền 11.35 giây. — bằng chứng: lần thử 28 (`IMG_0067.MOV`, boot không bấm E, menu không hiện dòng lệnh, tự boot hết đếm ngược): menu bắt đầu mờ sang logo ở 129.725 s (đo vùng menu ở 120 khung/giây, mốc tương đương Enter), khung đăng nhập bắt đầu hiện ở 140.90 s, tức 11.18 s, dưới số nền 11.35 s đo cùng mốc "khung đăng nhập xuất hiện"; hiện đủ ở khoảng 141.3 s (11.58 s) vì hiệu ứng hiện dần 500 ms của tiêu chí 2. Greeter nhận phím từ lúc surface có nội dung, trước khi hiện dần.
- [x] 4. Bản vá compositor hay greeter hỏng (thiếu ảnh, lỗi vẽ, compositor không làm hiệu ứng) thì vẫn hiện màn đăng nhập thường và vẫn vào được desktop, không treo; greeter thoát chậm nhất 0.6 giây sau khi đăng nhập thành công. — bằng chứng: `desktop/fallback-test.sh` trên QEMU 2026-12-06, 4/4 ca PASS (`build/fallback-test.txt`): thiếu ảnh nền và hình nền, compositor của image chưa có bản vá chuyển cảnh, greeter của image chưa vá, `transitions.conf` toàn khoá và giá trị sai; ca nào cũng có màn đăng nhập, vào desktop (panel lên sau 0.7-1.2 s), Log Out quay về màn đăng nhập; greeter thoát 0.09-0.12 s sau khi `cosmic-session` có mặt, và luôn chờ đúng 600 ms sau đăng nhập rồi thoát dù compositor có làm hiệu ứng hay không (`cosmic-greeter` `EXIT_DELAY`). Mốc "đăng nhập thành công" không đo trực tiếp, chỉ chặn trên bằng hằng số đó.
- [x] 5. Máy đã cài nhận kernel, cosmic-comp, cosmic-greeter mới qua `apt upgrade`. — bằng chứng: lần thử 30 trên P50 (2026-12-06, clip #69), `sudo ochna-update` thoát `exit=0` và cài 52 gói (`build/p50-run30-ochna-update.log`); sau reboot `uname -v` là `#2ochna ... Sat Dec 5 21:58:19 UTC 2026`, `dpkg` ghi `linux-image-6.18.65-ochna 6.18.65-2ochna` và `cosmic-comp`, `cosmic-greeter`, `cosmic-session` `+ochna27` (`build/p50-run30-apt.txt`); mục ESP còn 1, cmdline còn `fbdev_emulation=0`; không chạy `p50-login.sh remove`.
- [x] 6. Từ lúc đăng nhập tới desktop không có khung tối: compositor của phiên người dùng mở đầu bằng hình nền của người dùng (clip 120 khung/giây). — bằng chứng: clip `IMG_0066.MOV` hai lần đăng nhập (102.6 và 139.3 s): mức sáng toàn khung giữ 119-121, không khung tối; lần thử 16 `PLANE:33` chỉ tắt lúc tắt máy.
- [x] 7. Đăng nhập thành công thì khung đăng nhập mờ đi trong 450 ms, đường cong chậm ở hai đầu, để lại đúng hình nền mà phiên người dùng vẽ ở khung đầu. Clip 120 khung/giây không có khung nào đổi đột ngột từ lúc bấm Enter tới khi panel hiện. — bằng chứng: lần thử 27 log `greeter out` 27 bước trong 450 ms, kịp vblank 27/28, khung vẽ lâu nhất 12.4 ms; clip 66 vùng khung đăng nhập đổi dần 178 tới 171-173 trong khoảng 200 ms, không bước đột ngột.
- [x] 8. Panel trượt xuống từ mép trên, dock trượt lên từ mép dưới, mỗi cái 350 ms, chậm dần về cuối, kèm hiện dần; chỉ ở lần hiện đầu tiên trong 30 giây đầu của phiên. Thông báo, OSD và cửa sổ không đổi. — bằng chứng: lần thử 27 lượt cuối Panel và Dock 21 bước trong 340 ms, kịp vblank 23/24; lần thử 24 kịp vblank 110/115 qua 5 lượt; chỉ trượt trong 30 giây đầu (`render/ochna.rs` `SLIDE_WINDOW`).
- [x] 10. Log Out, Restart, Power Off: màn hình tối dần từ khung đang hiện tới đen trong 400 ms, đường cong chậm ở hai đầu, rồi mới thoát phiên hoặc tắt máy; clip 120 khung/giây không có khung đen bật lên đột ngột. — bằng chứng: lần thử 25 Log Out 25 bước trong 400 ms, kịp vblank 26/26, Restart 25 bước trong 416 ms, 25/26; lần thử 27 Power Off 25 bước trong 414 ms, 25/26; clip 63 tối dần khoảng 350 ms ở 82.2 s (Log Out) và 139.9 s (Restart).
- [x] 11. Panel và dock trượt vào vượt quá chỗ đứng một chút rồi về đúng chỗ (nảy nhẹ; mặc định vượt 22% quãng trượt, tức panel 9 px, dock 17 px); độ hiện dần không vượt; vẫn 350 ms. — bằng chứng: lần thử 27 (`build/p50-run27-comp.log`, lượt cuối ở mức 22%) panel -40 tới +9 rồi 0, dock 76 tới -17 rồi 0, 21 bước trong 340 ms, kịp vblank 23/24; lần thử 26 clip `IMG_0064.MOV` hàng icon dock lên quá chỗ rồi đứng yên (`build/dock-track.py`); anh xem clip `IMG_0066.MOV` và chốt mức 22 (2026-12-06).
- [x] 12. Đăng nhập thành công thì khung đăng nhập vừa mờ đi vừa co từ 100% về 94% quanh tâm màn hình trong cùng 450 ms của tiêu chí 7; hình nền đứng yên. — bằng chứng: lần thử 27 lượt cuối log `greeter out scale 0.94`, `greeter out` 27 bước trong 450 ms, kịp vblank 27/28; anh xem clip `IMG_0066.MOV` và chốt mức 94 (2026-12-06).
- [x] 9. Mượt: trong mỗi hiệu ứng ở tiêu chí 2, 7, 8, 10, 11, 12, ít nhất 85% khung lên màn đúng vblank kế tiếp và không có khoảng nào giữa hai khung dài quá 2 vblank (34 ms ở 60 Hz), đo bằng log `ochna-comp.log` trên P50 (`flip <hiệu ứng> +N`). Không tính flip đầu của mỗi hiệu ứng (nó đếm khoảng nghỉ trước hiệu ứng, nhãn `before`) và khung nạp texture lúc hình đứng yên (nhãn `backdrop load`). — bằng chứng: gói `+ochna27` trên P50, lần thử 30, `python3 desktop/anim-log-summary.py --check build/p50-run30-comp.log` in `check: PASS`; kịp vblank: greeter hiện dần 53/57, greeter mờ đi 54/55, panel trượt 41/41, tối dần khi Log Out 47/47 (ảnh chụp 28.1 ms và 37.4 ms), khoảng lớn nhất giữa hai khung 33 ms; không xấu hơn lần 29 (51/56, 55/55, 39/39, 46/46), nên chưa có dấu hiệu nào để nghi Mesa 26.2.4 hay libdrm 2.4.134 đi kèm lần update.

Duyệt: vòng 3 tiêu chí 1 tới 5, hiệu ứng chỉ mờ dần (anh chọn, "làm đơn giản, miễn mượt"), ngày 2026-12-05.

Duyệt: thêm tiêu chí 6 (đoạn từ đăng nhập sang desktop), ngày 2026-12-05.

Duyệt: tiêu chí 2 và 4 sửa, thêm 7 và 8, hiệu ứng kiểu macOS: mờ dần và trượt (anh chọn: "làm (1) đi em, hoặc đơn giản như mac cũng được, animation mượt là được, đừng chớp giựt"), ngày 2026-12-05. Thời lượng 500 ms, 350 ms, 350 ms là mặc định, anh đổi sau khi xem.

Đổi theo lần thử 14 (anh: "chưa có animation gì rõ ràng"), ngày 2026-12-05: tiêu chí 7 mờ đi 450 ms, đường cong chậm ở hai đầu, thay cho 350 ms chậm dần về cuối; mức mặc định, anh xem lại ở lần thử 15.

Duyệt: thêm tiêu chí 9 (độ mượt đo được: mỗi khung 16 ms, cách nhau tối đa 20 ms), theo lần thử 16 (anh: "chuyển động chưa được mượt mà như macos"), ngày 2026-12-05.

Duyệt: thêm tiêu chí 10 (tối dần khi Log Out, Restart, Power Off; anh: "vẫn xác nhận thêm hiệu ứng, anh review rồi chỉnh sửa nó sau"), ngày 2026-12-05. 400 ms là mặc định.

Duyệt: tiêu chí 9 sửa: ít nhất 85% khung kịp vblank, không khoảng nào quá 2 vblank, không tính flip đầu và khung nạp texture lúc hình đứng yên, thay cho "mỗi khung 16 ms, cách nhau tối đa 20 ms" (một vblank lỡ đã là 33 ms; lần thử 27 greeter hiện dần 25/28, các hiệu ứng khác 27/28 tới 25/25). Anh chọn phương án 1 ("làm 1 nhé"), ngày 2026-12-06; cùng lần anh duyệt phát hành kernel 6.18.65-2 và gói desktop qua kho apt cho tiêu chí 5.

Duyệt: thêm tiêu chí 11 và 12, chuyển động kiểu Liquid Glass (anh chọn gộp hướng nảy nhẹ và hướng co khung đăng nhập, bỏ viền khúc xạ vì tốn GPU: "gộp 1 và 2 đi em"), ngày 2026-12-06. Mức vượt 10% và mức co 96% là mặc định, anh chỉnh ở `/etc/ochna/transitions.conf` sau khi xem.

Đổi theo lần thử 27 (anh chỉnh trên P50 rồi chốt: "anh set 22 và 94 tương ứng như clip. em làm theo vậy là đủ, còn lại đạt"), ngày 2026-12-06: tiêu chí 11 mặc định vượt 22% (panel 9 px, dock 17 px), tiêu chí 12 mặc định co về 94%.

Ngoài phạm vi vòng này: đổi bố cục khung đăng nhập (giữ giao diện ochna-aero hiện có); thanh tiến trình của màn chờ (vòng 2 tiêu chí 2, 3); chuyển cảnh menu sang logo (vòng 1 tiêu chí 5).

### Đối chiếu SPEC giai đoạn 6 vòng 3 (2026-12-06)

- Done when: 12/12 đã tick kèm bằng chứng ở từng dòng trên (1 tới 12; 5 và 9 đạt ở lần thử 30). Anh xem clip lần thử 27 và chấp nhận phần chuyển cảnh ("còn lại đạt"). Còn:
  - 3 đã tick (lần thử 28, 11.18 s tới lúc khung đăng nhập xuất hiện). Lần thử 27 em ghi nhầm là có `drm.debug`: `p50-boot-log.sh` chọn lần boot mới nhất CÓ `drm.debug`, nên log kernel và journal của lần 26, 27, 28 cùng là lần boot của lần 26 (md5 giống nhau); script đã sửa để lấy lần boot mới nhất.
  - 5 đạt ở lần thử 30: kho đã có kernel `6.18.65-2ochna` và gói desktop `+ochna27` (CI `apt` 47602000592), P50 nhận qua `ochna-update`; chi tiết ở dòng tiêu chí 5.
  - 9 đạt ở lần thử 30 với gói đã phát hành: tối dần khi Log Out chạy qua ảnh chụp tĩnh nên kịp vblank 47/47 (lần 28: 0/17 ở 30 khung/giây); số liệu ở dòng tiêu chí 9.
- Plan khác dự kiến: đồng hồ của mọi hiệu ứng đổi từ thời gian thực sang tiến theo từng khung, tối đa 25 ms mỗi khung (lần thử 14, mở rộng cho nền hiện từ đen và tối dần sau lần thử 24). Vẽ ngay sau vblank khi đang có hiệu ứng (lần thử 18). Tắt blur của khung đăng nhập khi đang mờ (lần thử 17). Cosmic-session dừng compositor trước các app (lần thử 19). Panel và dock chờ 1 giây trước khi trượt (lần thử 23).
- Quyết định giữa chừng: anh chọn hiệu ứng kiểu macOS (mờ dần và trượt) thay cho chỉ mờ dần; anh thêm tiêu chí 9 và 10; em chọn `slide_wait_ms` 1000 làm mặc định theo số đo lần thử 23 (không đổi Done when nên không có dòng `Duyệt`; ghi ở `tools/ochna-splash/transitions.conf`).

### Vòng 3b: bố cục màn đăng nhập và màn khoá

Cái gì: màn đăng nhập và màn khoá đổi sang một cột giữa kiểu macOS, không khung: ngày giờ ở trên, avatar, tên và ô mật khẩu ở giữa, các nút Suspend, Restart, Shut Down có nhãn ở đáy. Màu theo hình nền `ochna-aero`. Mẫu: `docs/mockups/greeter.py`.

Vì sao: anh chọn mẫu A ngày 2026-12-13.

Done when:
- [x] 1. Màn đăng nhập đúng bố cục trên, không có khung nền và không có dải mờ (ảnh máy ảo). — bằng chứng: VM 2026-12-16, cosmic-greeter 1.11.0+ochna36: one centered column, date and time at the top, round avatar and user name, password box, three buttons at the bottom; no background frame and no blur band. Screenshot: `tmp/dock/a016/guardblack2/after-rollback.png` (the A016 guard had returned the old cosmic-comp, the greeter was the new one).
- [x] 2. Màn khoá cùng bố cục (ảnh máy ảo). — bằng chứng: máy ảo 2026-12-13, khoá bằng `loginctl lock-sessions`: bố cục một cột, gõ sai hiện lỗi, gõ đúng mở khoá.
- [ ] 3. Trên nền `ochna-aero`, mọi chữ đọc được: ngày giờ màu trắng, chữ ở nửa dưới màu xanh đậm, lỗi màu đỏ đậm (ảnh P50).
- [ ] 4. Dùng được như cũ: chọn phiên, bố cục bàn phím, trợ năng, đổi người dùng và gõ tên, mạng và pin, báo Caps Lock, đang xác thực, sai mật khẩu, người dùng không có avatar.
- [ ] 5. `desktop/login-test.sh` và `desktop/fallback-test.sh` PASS; `anim-log-summary.py --check` trên log P50 PASS.
- [ ] 6. P50 nhận qua `ochna-update`; anh xem và chấp nhận.

Progress, P50 run 57 (2026-12-15 and 2026-12-16, `cosmic-greeter` 1.11.0+ochna36 from the trial package): the owner logged in, saw the wrong-password message, called the fade smooth; on the lock screen (Super+Esc) the password field had focus without a click and the right password unlocked. These cover part of criterion 4 only; criteria 3 and 4 still need the P50 photos and the remaining items.

Progress, criterion 5, 2026-12-16: `desktop/login-test.sh` and `desktop/fallback-test.sh` passed on the package on 2026-12-14 (notes: `logs/notes.2026.12.md`). The P50 log check still fails: on the run 59 log (`tmp/dock/run59/greeter.log`) `anim-log-summary.py --check` reports `open on time 93% of 15 flips, longest +4 (criterion 9: 85 %, +2)`. That `open` is the greeter's fade-in from black, not the new layout; a new P50 log after the fade-in is fixed is needed.

Đường lùi: nếu bản không khung không vẽ được thì dùng khung kính mờ (mẫu B).

Ngoài phạm vi: hình nền khác `ochna-aero`; ép hình nền của người dùng về `ochna-aero`; màu màn chờ khởi động; nút mũi tên trong ô mật khẩu.

Duyệt: vòng 3b, 2026-12-13; làm ngay, không chờ giai đoạn 8.

### Vòng 4: desktop

Cái gì: tối ưu ochna-aero trên P50; đầu vào là viền khúc xạ kiểu Liquid Glass, global menu, backlog 2 (bộ icon riêng), 16, 17 trong `HANDOFF.md`.

Done when (phác thảo):
- [ ] 1. Danh sách chỗ chỉnh anh chốt khi duyệt vòng này, mỗi chỗ một tiêu chí.
- [ ] 2. Mở, đóng, thu nhỏ cửa sổ và đổi workspace theo ràng buộc chung.

Điều kiện trước: giai đoạn 7 và giai đoạn 8 đạt.

## Giai đoạn 7: dùng OchnaOS làm máy hằng ngày

Duyệt: giai đoạn 7, 2026-12-08. Quyết định (anh, 2026-12-08): dữ liệu project lấy bằng cách gắn phân vùng `/home` của Ubuntu vào OchnaOS, một bản dữ liệu, cấu hình hai hệ không trộn.

Duyệt: giai đoạn 7 sửa tiêu chí 3 và 4, thêm tiêu chí 7 (7 ngày) và 8; thứ tự làm 7, 8, 6 vòng 4, 2026-12-10.

Duyệt: giai đoạn 7 đổi tiêu chí 4 (bỏ `claude-tips-weekly`, thêm tin Reddit hằng ngày trong Gino Radar of News), 2026-12-11.

Duyệt: giai đoạn 7 sửa tiêu chí 4 về SSH (và phần dẫn chiếu ở tiêu chí 6 giai đoạn 8): SSH không tự bật lúc boot; anh được bật tay bằng `systemctl start` để làm từ xa, khởi động lại là tắt (anh, 2026-12-13).

Cái gì: P50 boot OchnaOS và làm được hết việc đang làm trên Ubuntu; Ubuntu giữ nguyên làm chỗ cứu hộ.

Vì sao: anh chọn hướng này ngày 2026-12-01 và nhắc lại 2026-12-08, kèm ý muốn chỉnh OchnaOS ngay trên máy đang dùng.

Đã đạt trước giai đoạn này: công cụ làm việc cài tay (git, gh, nodejs, Claude Code, Firefox, 2026-12-03); gõ Telex bằng fcitx5 và Unikey ở Firefox và Terminal (2026-12-04); cập nhật kernel qua `ochna-update` có DKMS NVIDIA build lại và nạp (2026-12-07).

Done when:
- [x] 1. Mở, sửa và commit được các project đang nằm trên đĩa Ubuntu từ OchnaOS, chỉ có một bản dữ liệu, Ubuntu vẫn dùng được bản đó. — bằng chứng: P50 2026-12-08 lần thử 36 và 37 (`build/p50-run36-data.txt`): `Desktop/projects` là bind của `/dev/nvme0n1p4`, còn sau khởi động lại, commit thử viết từ OchnaOS đọc được từ Ubuntu và mọi file vẫn uid 1000; `git identity` có tên và email, `gh` đã đăng nhập, `ssh -T` đúng tài khoản; phiên Claude trên OchnaOS ghi `git push --dry-run` không lỗi.
- [x] 2. Một phiên Claude Code mở ở gaos trên OchnaOS có đủ hook, skill và memory như trên Ubuntu. — bằng chứng: lần thử 37 (`build/p50-run37-claude.txt`: `RESULT claude: PASS`, 14 command, 11 agent, 21 skill, 0 liên kết hỏng, 25 hook với 0 file thiếu, output style Gino); phiên `/gaos-init` 3a66bfea trên host `ochna-p50` chạy được và ghi log vào `0-gaos/logs/` (`logs/quota/ochna-p50/`, response log 2026-12-08). Memory của gaos nằm trong repo nên dùng chung; việc phiên có nạp auto memory không được kiểm riêng.
- [x] 3. Chức năng laptop trên P50, sau một lần boot mới: 3 lần ngủ bằng lệnh và 2 lần gập nắp, lần nào cũng không lỗi freeze, Wi-Fi tự nối lại, loa tự nối lại trong 60 giây; pin hiện đúng. Không có màn ngoài thì ghi "chưa thử", không chặn. Cú giật màn hình khi thức không chặn, ghi vào backlog. — bằng chứng: run 47 trên P50 2026-12-11, boot mới `17207dea` (`build/p50-run47-journal.log`): 4 lần ngủ bằng lệnh và 2 lần gập nắp, lần nào cũng có "display probing off", không dòng lỗi freeze; Wi-Fi nối lại sau khoảng 4 tới 5 s; tai nghe L88 (LES-105 để tắt) nối lại sau 4 tới 14 s; sau lần cuối có sink `bluez_output.41:42:20:89:6C:E9` (`build/p50-run47-audio.txt`), âm thanh vẫn ra loa trong vì L88 không phải sink cấu hình. Pin: UPower và sysfs cùng 99%; anh xác nhận icon Bluetooth và mức pin trên panel đúng sau run 47. Màn ngoài: chưa thử.
- [x] 4. Mỗi dịch vụ đang chạy trên Ubuntu có quyết định và chạy đúng quyết định: bản tin 07:00 `news-radar-nightly` mỗi ngày một lượt dù boot hệ nào; tin Reddit được lấy mỗi ngày trên OchnaOS (Chromium đã đăng nhập Reddit ở cổng 9222) và hiện trong trang Gino Radar of News của ngày đó; `gaos-portal` chạy được trên OchnaOS; `sni-split-proxy`, Tailscale tắt khi đang ở OchnaOS; SSH không tự bật lúc boot (anh được bật tay, khởi động lại là tắt). — bằng chứng 2026-12-11 trên P50, boot `17207dea`: timer chạy 07:00:11, đúng một `new_bulletin` từ 07:00 (`0-gaos/logs/states/news-radar-nightly.2026.12.log`); Reddit `ok`, thêm 55 tin, tổng 60, cả 60 tiêu đề có trong trang đẩy lên nhánh `radar-page` lúc 07:27 (`58019e89`); tác vụ cloud đăng Artifact "Gino Radar of News" 08:15 (Version 30, nhãn `Bản tin 2026-12-11 07:27`); `gaos-portal.service` chạy, `127.0.0.1:8765` trả HTTP 200; không có tiến trình `sni-split-proxy`, `tailscaled`, `sshd`. Giới hạn: mới quan sát một ngày, trên OchnaOS; chưa thử boot Ubuntu cùng ngày (bộ chặn "một lượt mỗi ngày" đọc log chung, đã thấy nó bỏ qua lượt 22:18 ngày 2026-12-10); chưa thử Chromium cổng 9222 tự mở sau khi đăng nhập lại.
- [x] 5. Gói tự dựng hay tự chỉnh trên máy không bị `ochna-update` ghi đè (`HANDOFF.md` backlog 4), là điều kiện để chỉnh trên máy đang dùng. — bằng chứng: run 47 (`build/p50-run47-keep.txt`): đang giữ `ochna-desktop 0.1.0+ochna0` trong khi kho có `+ochna32`, `ochna-update` báo `held` và `nothing new`, bản trên máy còn nguyên; sau `--release` lượt kế nâng lên `+ochna32` và kết thúc `done`. Chưa thử: một lượt nâng cấp có gói khác thay đổi trong lúc đang giữ.
- [x] 6. Gói mới thêm vào OchnaOS tới được máy đã cài qua `ochna-update` (metapackage `ochna-desktop`), gồm cả bộ gõ đang cấu hình tay. — bằng chứng: run 44 trên P50 2026-12-10, `sudo ochna-update` lúc 22:23 cài mới `ochna-desktop 0.1.0+ochna32` (`/var/log/apt/history.log` 22:25:19); gói `Depends` `fcitx5` và `fcitx5-unikey`, kèm autostart, profile và biến môi trường của fcitx5.
- [x] 7. Dùng OchnaOS 7 ngày liền, tính từ khi tiêu chí 3, 4, 5, 6, 8 đạt: không treo, không phải giữ nút nguồn, không boot Ubuntu để làm việc. Kiểm bằng `journalctl --list-boots` và log theo máy ở `0-gaos/logs/quota/`. Đạt rồi mới làm giai đoạn 8. Đồng hồ 7 ngày bắt đầu 2026-12-11; sớm nhất kiểm đạt ngày 2026-12-18. — bằng chứng: counted again on the NVMe install, as approved on 2026-12-11. P50, NVMe install, checked 2026-12-25: one boot since 2026-12-13 20:04 (`journalctl --list-boots`, boot `92c36fc8`), no restart in more than 11 days, kernel log without panic, lockup or hung task; Claude Code sessions on host `ochna-p50` on every day from 2026-12-13 to 2026-12-25 (`0-gaos/logs/quota/ochna-p50/`); the owner on 2026-12-25: it runs smoothly, no freeze, never had to hold the power button; slow at times under heavy load, because the CPU overheats and lowers its clock (measured, gaos item 524).
- [x] 8. Lỗi hệ thống ở `HANDOFF.md` backlog 12 và `/etc/locale.conf` trên máy đã cài: đã sửa, hoặc anh quyết bỏ qua từng cái. — bằng chứng 2026-12-11: locale đã sửa (`/etc/default/locale` trỏ `../locale.conf`, journal boot `17207dea` không có `pam_env`); `xrdb` có trên P50 (`/usr/bin/xrdb`, anh cài `x11-xserver-utils`) và đã vào `ochna-desktop` (`e6f1fd1`, chưa phát hành); watcher `CosmicTk`/`CosmicTheme` của greeter và key thiếu của `cosmic-workspaces`: anh quyết bỏ qua.

Ngoài phạm vi: chỉnh giao diện desktop (giai đoạn 6 vòng 4, làm sau khi chuyển), bộ gõ tự viết (`OCHNA-A003`).

## Giai đoạn 8: OchnaOS thay Ubuntu trên ổ NVMe

Duyệt: giai đoạn 8, 2026-12-08.

Duyệt: giai đoạn 8 sửa: 5 tiêu chí phác thảo thành 8 tiêu chí dưới đây, thêm cổng riêng trước khi xoá, 2026-12-11.

Duyệt: giai đoạn 8 sửa tiêu chí 1 theo quyết định đóng băng `p4` và hai bản sao thêm (anh chọn), 2026-12-11.

Duyệt: giai đoạn 8 bỏ điều kiện trước "giai đoạn 7 đạt": chuyển sang NVMe ngay khi tiêu chí 1 tới 4 đạt, rồi mới làm các việc còn treo (anh, 2026-12-11, "cứ chuyển hết qua os mới"). Cổng riêng trước khi xoá giữ nguyên.

Duyệt: giai đoạn 8 sửa tiêu chí 6: 7 ngày dùng liền đếm lại từ đầu trên bản NVMe (anh, 2026-12-11, "chốt đếm lại").

Duyệt: giai đoạn 8 bỏ tiêu chí 2 (kiểm kê ba phân vùng Ubuntu): anh đã chọn đi tiếp ở cổng xoá khi tiêu chí này chưa đạt, ba phân vùng đã bị xoá nên không còn kiểm kê được (anh, 2026-12-13, chọn ghi "đã bỏ").

Danh sách giữ lại (anh duyệt 2026-12-11): trong năm chỗ bị bỏ qua, mọi file `*.log`, `*.txt`, `*.md`, `*.png`, `*.ppm` ở mọi tầng vẫn vào bản sao; phần còn lại của năm chỗ đó không sao lưu.

Quyết định (anh, 2026-12-11): bản sao lưu của tiêu chí 1 bỏ qua năm chỗ trong `/home` của Ubuntu: `vm/popos-p50`, `vms`, `.cache`, thùng rác, `33-ochna-os/build`; trong các chỗ đó vẫn giữ log, ảnh chụp và file bằng chứng. Bỏ qua khỏi bản sao không phải là xoá khỏi `p4`. Định dạng bản sao trên HDD là một file `tar` nén `zstd`. Thêm hai bản: một trên SSD SATA và một trên ổ cứng rời `GDATA` (1.5 TB, exFAT) ngoài laptop; bản ngoài laptop được mã hoá và chứa cả file nén. Từ lúc sao lưu tới lúc cài xong, `/home` đóng băng (chỉ đọc hoặc gỡ mount), job bản tin 07:00 tạm tắt nếu đợt cài chạm giờ đó. Hệ trên NVMe là image OchnaOS cài mới, cấu hình đưa sang theo danh sách của tiêu chí 3. Trình cài chạy từ OchnaOS trên SSD SATA; làm sẵn một USB live để cứu hộ. Bố cục trên NVMe: ESP 512 MiB và một root chiếm hết phần còn lại, không phân vùng swap. Mục boot trong firmware: dùng `efibootmgr` (gói mới được duyệt) xoá mục `Ubuntu` và các mục trỏ tới phân vùng không còn, đặt NVMe đứng đầu; in danh sách cho anh xem trước khi xoá. Thêm `smartmontools` (gói mới được duyệt) và đọc SMART của bốn ổ (NVMe, SSD SATA, HDD, ổ rời) trước khi sao lưu. `sni-split-proxy` và Tailscale tạm bỏ, không chuyển sang OchnaOS (macOS và điện thoại không còn dùng proxy), SSH giữ tắt; cần lại thì tính sau khi chuyển xong. Dịch vụ chỉ có trên Ubuntu (tiêu chí 2): bỏ hai bridge Telegram, Waydroid, LXC; chuyển sang OchnaOS FortiClient, OpenVPN, `vpn-drop-lan-overlap`.

Cái gì: OchnaOS chạy từ ổ NVMe, đúng chỗ ba phân vùng hệ thống của Ubuntu (`p1`, `p2`, `p3`); phân vùng dữ liệu `p4` (`/home`) giữ nguyên; bản OchnaOS trên ổ SATA SSD thành đường cứu hộ.

Vì sao: đưa hệ đang dùng lên ổ nhanh hơn mà vẫn còn đường lui. Câu "Ubuntu giữ nguyên làm chỗ cứu hộ" của giai đoạn 7 hết hiệu lực khi giai đoạn này đạt.

Điều kiện trước: không có.

Ràng buộc đã đo: `p1` tới `p3` liền nhau, đứng ngay trước `p4`, tổng 122.1 GiB. `ochna-install` chỉ cài lên nguyên một ổ, từ chối ổ có phân vùng đang mount và đòi đúng 2 phân vùng sau khi ghi. Dữ liệu `p4` khi chưa dọn không vừa chỗ trống của ổ SATA SSD.

Done when:
- [x] 1. Sao lưu: dữ liệu `p4`, trừ đúng danh sách bỏ qua anh đã duyệt, có bản sao trên ổ HDD `DEVOPS`, giữ được chủ sở hữu, quyền, symlink, hardlink và xattr. Đọc lại bản sao và so với nguồn: 0 khác biệt, lệnh thoát 0. `p4` đóng băng từ lúc sao lưu tới lúc cài xong. Bản trên SSD SATA có cùng SHA-256 với file trên HDD; bản mã hoá trên ổ rời giải mã ra cùng SHA-256 đó. — bằng chứng: đêm 2026-12-12 tới 2026-12-13, `tools/ochna-backup/night.sh` kết thúc `BACKUP OK. SHA-256 of the archive: 6b598232dc624add494ca682854e19a1536813dbd0e475801b8539eb655cb5af` (95,128,545,452 byte), kèm các dòng `PASS copy SHA-256 matches` (SSD SATA), `PASS archive SHA-256 matches the one recorded at create` (HDD đọc lại từ ổ), `PASS tar --compare: 0 differences`, `PASS xattr and ACL check` và `PASS decrypted SHA-256 matches the archive's` (bản mã hoá trên ổ rời). `p4` gắn chỉ đọc suốt lúc sao lưu rồi gỡ mount trước khi cài. Giới hạn: từ 2026-12-13 ổ rời không còn được máy nào nhận (HANDOFF mục 26), nên bản mã hoá chưa đọc lại được lần nữa.
- 2. Bỏ (anh, 2026-12-13): kiểm kê những gì nằm ngoài `/home` trên `p1` tới `p3` của Ubuntu (`/etc`, `/var`, `/usr/local`, `/opt`, `/root`) không còn làm được, vì ba phân vùng đã bị xoá ở cổng xoá ngày 2026-12-12 khi tiêu chí này chưa đạt. Dịch vụ chỉ chạy trên Ubuntu đã có quyết định ở đoạn "Quyết định" phía trên.
- [x] 3. Cấu hình của OchnaOS trên ổ SATA cần mang sang (gói cài tay, thư mục nhà, khoá SSH, đăng nhập `gh` và Claude, Wi-Fi, ghép Bluetooth, driver NVIDIA, bộ gõ, mount dữ liệu) có danh sách, mỗi mục ghi cách đưa sang và cách kiểm. — bằng chứng: `docs/stage8-carry-over.md` (2026-12-12): đủ mọi nhóm trong tiêu chí, mỗi mục có "Đưa sang" và "Kiểm"; hai file `/usr/local/bin` rà xong (do `tools/ochna-splash/p50-login.sh` chép, không mang); ESP SSD SATA không có `ubuntu`. Giới hạn: danh sách chụp ngày 2026-12-11, run sheet phần 0 chụp lại trước đêm cài; đưa sang thật ngày 2026-12-13 bằng `~/carry-over.sh` trên P50 (mount `p4`, nhóm, 15 gói và snap, file hệ thống và tham số kernel, Bluetooth, thư mục nhà, unit gaos, Chromium Reddit, `gh` đăng nhập lại, VPN), rồi `sudo reboot`: `ochna-p50-nvidia-check` `all checks passed`, `/proc/cmdline` có `drm_kms_helper.fbdev_emulation=0`.
- [x] 4. Trình cài, thử ở máy ảo có đĩa mô phỏng bố cục P50: nói rõ phân vùng nào sẽ bị xoá và hỏi xác nhận; từ chối và không ghi gì khi sai ổ, khi vị trí hoặc PARTUUID của phân vùng dữ liệu khác khai báo, khi có phân vùng lạ trong vùng sẽ xoá, hoặc khi có phân vùng của ổ đích đang mount. Sau khi cài: sector đầu, kích thước, PARTUUID, UUID và SHA-256 của toàn bộ phân vùng dữ liệu giống hệt trước khi cài; máy ảo boot được hệ mới. — bằng chứng: `base/install-replace-test.sh` toàn PASS, đối chứng `MODE=whole` FAIL (2026-12-11, image `out/` 2026-11-30, `logs/notes.2026.12.md`).
- [x] 5. P50 sau khi cài: phân vùng dữ liệu vẫn có sector đầu `256110592`, `1697411072` sector, PARTUUID `2b8676b8-e54c-4f80-b7e0-22ce05909975`, UUID `ba1631bb-1e37-495a-ac93-a22499dff8f6`; `e2fsck -fn` trên nó cho cùng mã thoát và cùng loại lỗi như lượt chạy ngay trước khi cài; bảng phân vùng và ID của ổ SATA SSD và HDD không đổi. — bằng chứng: 2026-12-13 trên P50 sau khi cài: dòng `nvme0n1p4` của `sfdisk -d` giống hệt trước (`start=256110592, size=1697411072`, uuid `2B8676B8-E54C-4F80-B7E0-22CE05909975`); `lsblk` cho UUID ext4 `ba1631bb-1e37-495a-ac93-a22499dff8f6`; `e2fsck -fn` thoát 0 và `diff` với kết quả trước khi cài ra `SAME`; `sfdisk -d /dev/sda` so `sda-before.sfdisk` ra `SDA-SAME`; `blkid` của `sda1`, `sdb1`, `sdb2` so `blkid-before.txt` không khác (`SATA-SSD-AND-HDD-IDS-SAME`, 3 dòng mỗi bên). Giới hạn: SSD SATA không có bản chụp `sfdisk` từ trước, nên chỉ so được ID bằng `blkid`.
- [x] 6. P50 boot OchnaOS từ NVMe (`/` nằm trên `nvme0n1`) không cần chọn ở menu F12, thấy dữ liệu; tiêu chí 2, 3, 4, 5, 6, 8 của giai đoạn 7 kiểm lại và đạt (phần SSH, Tailscale, `sni-split-proxy` của tiêu chí 4 theo quyết định ở tiêu chí 2 và dòng Duyệt về SSH); tiêu chí 1 kiểm lại trừ vế "Ubuntu vẫn dùng được bản đó"; tiêu chí 7 (7 ngày dùng liền) đếm lại từ đầu trên bản NVMe; danh sách ở tiêu chí 3 đủ. — bằng chứng: `/` is `/dev/nvme0n1p2` and `BootOrder` starts with `0019`; stage 7 criteria 1 to 6 and 8 checked again on the NVMe in runs 52 and 53 (2026-12-13, `HANDOFF.md` item 26); criterion 7: P50, NVMe install, checked 2026-12-25: one boot since 2026-12-13 20:04 (`journalctl --list-boots`, boot `92c36fc8`), no restart in more than 11 days, kernel log without panic, lockup or hung task; Claude Code sessions on host `ochna-p50` on every day from 2026-12-13 to 2026-12-25 (`0-gaos/logs/quota/ochna-p50/`); the owner on 2026-12-25: it runs smoothly, no freeze, never had to hold the power button; slow at times under heavy load, because the CPU overheats and lowers its clock (measured, gaos item 524). Carry-over list: nothing was reported missing in those days. Limit: the list was not walked through line by line a second time.
- [x] 7. Bản OchnaOS trên ổ SATA vẫn boot được từ menu F12, đọc được root của bản NVMe ở chế độ chỉ đọc, và có hướng dẫn cứu hộ ngắn đã thử đúng theo từng dòng. — bằng chứng: 2026-12-13 trên P50: F12 chọn `ATA HDD3` (SAMSUNG MZNLN512HAJQ-000L7) vào OchnaOS ở SSD SATA, `efibootmgr` ghi `BootCurrent: 001C`, `findmnt /` là `/dev/sdb2`; root NVMe gắn `ro` ở `/mnt/nvme-root`, đọc được `etc/os-release` và nhật ký (`journalctl --directory=… --list-boots` thấy 3 lần boot), thử `touch` lên đó bị từ chối `Read-only file system`; `docs/rescue.md` chạy đủ năm bước (bước 3 sửa lại vì `p4` đã được `fstab` của hệ SATA gắn sẵn ở `/mnt/ubuntu-home`), `sudo umount /mnt/nvme-root` thoát 0.
- [x] 8. Không còn mục trỏ tới Ubuntu: firmware không còn mục `Ubuntu` hay mục nào trỏ tới PARTUUID `42fb0255-a9bb-464c-95ef-9e6a966594a9`; menu `ochna-boot` trên cả hai bản OchnaOS không còn dòng Ubuntu. — bằng chứng: 2026-12-13 trên P50: `efibootmgr -v` có 27 mục và 0 mục khớp `ubuntu` hoặc `42fb0255` (mục `Boot0006 Ubuntu` đã xoá bằng `efibootmgr -b 0006 -B`, `BootOrder` bắt đầu `0019`); menu firmware F12 (ảnh) không có dòng Ubuntu; menu `ochna-boot` của bản SATA (ảnh, hệ vào qua `ATA HDD3`) chỉ có `OchnaOS 6.18.67-ochna (default)`, `Other kernels`, `UEFI firmware settings`, `Reboot`, `Power off`; menu `ochna-boot` của bản NVMe (ảnh, `BootCurrent: 0019`, root `nvme0n1p2`, một kernel) chỉ có `OchnaOS 6.18.67-ochna (default)`, `UEFI firmware settings`, `Reboot`, `Power off`.

Ngoài phạm vi: di chuyển, co giãn hay format `p4`; format ổ HDD; dùng `/home` của Ubuntu làm thư mục nhà của OchnaOS; mã hoá đĩa; chỉnh giao diện desktop; tự động dọn dữ liệu (xoá gì là anh tự quyết và tự làm).

Cổng riêng: xoá `p1` tới `p3` không lấy lại được, anh duyệt riêng ngay trước khi chạy, sau khi tiêu chí 1 tới 4 đạt.

### Đối chiếu SPEC giai đoạn 8 (2026-12-25)

- **Done when:** 1, 3, 4, 5, 6, 7 and 8 met, evidence at each line; 2 dropped by the owner on 2026-12-13.
- **Plan:** the seven days were counted from the NVMe install, not from 2026-12-11 (owner, 2026-12-11).
- **Decided on the way:** SSH stays off at boot and may be started by hand (owner, 2026-12-13); criterion 2 was dropped because the three Ubuntu partitions were already erased.
- **Debt:** the encrypted copy on the external disk `GDATA` was not read a second time, because no machine sees the disk; the test that holds back a package failed 1 of 4 runs in the VM at the release step, cause unknown.

## OCHNA-A016: login fades to black, then the desktop fades in

What: after a correct password the login screen darkens to black, the screen stays black for a moment, then the desktop fades up.

Why: in run 57 (2026-12-15) the owner saw everything on the login screen slide down to the right before the desktop, and asked: "sau khi login thì mờ dần rồi đen rồi sáng từ từ vào desktop". The slide is the shrink of stage 6 round 3 criterion 12: the compositor moves the draw origin toward the centre but surface elements keep their size (inferred from the code).

Done when:
- [x] 1. With `login_through_black` on (the default), a correct password darkens the login screen to black within 450 ms, with no visible jump. — bằng chứng: VM 2026-12-15 (screen dumps every 40 ms), brightness 204, 185, 160, 131, 100, 69, 39, 18, 4 from 0.60 to 0.93 s; a wrong password leaves it at 212. P50 not run yet.
- [x] 2. The screen stays black, then the desktop fades up: black hold `login_hold_ms` (default 500, 0 to 2000), fade `desktop_fade_in_ms` (default 500, 100 to 2000). No bright frame before the fade. — bằng chứng: VM 2026-12-15 without the kernel console framebuffer (as on the P50), black from 0.93 to 3.07 s, then 11, 33, 56, 99, 142, 177, 196, 207 over 0.8 s, no bright frame; session log `framebuffer None, fade in from black`, panel slide starts after it.
- [x] 3. The login surface neither moves nor changes size; `greeter_out_scale_pct` is gone. — bằng chứng: P50 run 59 (`tmp/dock/run59/greeter.log`): `greeter darkening start`, `greeter dim p=1.000`, `exit: screen darkened`, and no `greeter out` in that run; the run sheet asked to watch for sideways motion and the hand-off records that the run passed apart from criterion 7. The final source has no `greeter_out_scale` (`grep -c` 0 in `build/src/cosmic-comp/src/backend/render/ochna.rs`, 0 in `tools/ochna-splash/transitions.conf`); the stale comment naming the removed scale is gone in patch 0004 (2026-12-16). VM 2026-12-16 login frames: the clock and the three buttons stay at the same pixels through the darkening; the avatar recentres only when the greeter hides the password field after authentication (client layout, not the compositor). The owner confirmed on 2026-12-17 that nothing slid sideways in run 59.
- [x] 4. Each bar appears gently from the edge it is anchored to: a bottom bar rises, a top bar comes down, a side bar only fades; 12 px over 600 ms, no bounce. — bằng chứng: VM 2026-12-15 with `cosmic-comp` 0.1+ochna35.2 (release profile). One bar at the bottom: `slide Panel p=0.000 y=12`, 62 steps to y=0, never above its place, and the bottom strip darkens over about 0.45 s; 35.1 on the same layout fails the same check (`y=-40`). Default two bars: Panel `y=-12` to 0, Dock `y=12` to 0. Unit test `a_bar_comes_from_the_edge_it_is_anchored_to` passed; a side bar has this unit test only.
- [ ] 5. With `login_through_black = off` the login box fades over the wallpaper and no black frame appears.
- [ ] 6. The screen never stays black: the desktop is fully visible at most hold + 2 x fade after the first frame even with slow frames, and the login overlay is dropped if its compositor is still running 5 s later. A configuration file with wrong values still logs in.
- [x] 7. Stage 6 round 3 criterion 9 (at least 85% of frames on the next vblank, no gap over 2 vblanks) holds for both new effects on the P50. — bằng chứng: P50 run 63 (2026-12-25, desktop run 53, `tmp/a018/p50-run63.log`): desktop fade-in 29 of 29 flips on time, bar slide 34 of 35, `anim-log-summary.py --check` PASS; the darkening of the login screen had 24 of 25 in run 59.
  - Owner decision 2026-12-17: fade the desktop in over a still image, as the darkening at log out does, keeping the timing ("criterion 7: làm 2"); the longer wait was not chosen.
- [x] 8. The P50 trial has an automatic rollback of `cosmic-comp`, shown to fire in a VM with a build that stays black. — bằng chứng: VM 2026-12-16, trial of `cosmic-comp` 0.1+ochna35.2 with `WAIT=60`; the session binary was replaced by a stub that starts the greeter and then sleeps, so after login the screen capture stayed black from 0.94 s to the end of 6 s (`tmp/dock/a016/guardblack2/brightness.tsv`). The guard log has `guard: not confirmed, going back to the old package` and `dpkg: warning: downgrading cosmic-comp (0.1+ochna35.2) to (0.1+ochna35)`, then `Setting up cosmic-comp (0.1+ochna35)`; `ochna-comp-trial.service` is gone, `/var/lib/ochna-comp-trial/rolled-back` = `2026-12-16 16:11:27`, and the login screen returned (`tmp/dock/a016/guardblack2/after-rollback.png`).

Out of scope: lock screen, log out and power off (already fade to black), boot.

Progress 2026-12-15 (criteria 3, 5 to 8 stay open):
- 3: the shrink is removed from the code; the P50 login has to show it.
- 5: with the switch off the VM shows 0.17 s of dark at session start, the released `+ochna35` 0.13 s on the same VM, so it predates this change.
- 6: unit tests cover both deadlines and a wrong configuration file logs in; the 5 s drop of the login overlay is not tested against a hung greeter.
- 8: `desktop/comp-trial.sh` went back to the old package after 40 s without `confirm` in the VM, and kept the new one after `confirm`. It was not run with a build that stays black: the guard never looks at the screen.
- The fade from black needs the kernel console framebuffer off (`drm_kms_helper.fbdev_emulation=0`), as the P50 boots. With it on, the console takes the screen back when the greeter exits: the VM showed one bright frame between black ones and the desktop appeared without a fade. Images that keep the console framebuffer need `login_through_black = off` as their default before this merges.
- The darkening keeps the login box at full opacity while its blur is off: fine with the frameless layout of A011 (`+ochna36`, blur only on an open dropdown), a visible jump with the older card. A016 ships with or after A011.
- `desktop/fallback-test.sh` 2026-12-16 on `out/ochna-base.qcow2` with `cosmic-comp` 0.1+ochna35.2, `cosmic-greeter` 1.11.0+ochna36, `cosmic-session` +ochna35: 4 of 4 cases PASS, greeter gone 0.10 to 0.12 s after the session started, login screen back after log out.
- Patch 0004 regenerated 2026-12-16 with `desktop/patch-refresh.sh`, after making the script take only files the index knows (OCHNA-A016) instead of every `git status` path; the untracked `target-*` build directories had stopped it at `cp: -r not specified`. Run from `tmp/wt-fade` through a temporary `build` symlink (removed after): `wrote .../0004-ochna-login-through-black.patch (500 lines)` and `all patches apply and match build/src/cosmic-comp (13 files)`, exit 0.
- Ticked criteria are VM results; the P50 has not run them.
- The delivered build (0.1+ochna35.2, release profile) repeated criteria 1, 2 and 4 on a copy of the P50 configuration and bar layout: dark by 0.96 s, black until about 2.9 s, up by 3.56 s, `slide Panel` y 12 to 0.
- P50 run 59 (2026-12-16, 0.1+ochna35.2): the greeter darkened (`greeter dim p=1.000`, then "exit: screen darkened"), the session faded in from black and `slide Panel` went y 12 to 0 with 36 of 36 frames on time; greeter dim 24 of 25 on time. Criterion 7 fails for the desktop fade-in: 18 of 25 frames on time (72%), longest gap 5 vblanks, all in the first second of the session. The guard went back to `+ochna35` 5 minutes after the log out because `confirm` came 13 minutes later; `comp-trial.sh` now refuses a `confirm` after that instead of printing "the new package stays".
- `anim-log-summary.py --check --expect-close` fails on the first log out in the VM with this build and with `+ochna35` alike.
- Criterion 7 diagnosis and proposal, 2026-12-16 (not applied): all seven missed flips of the desktop fade-in fall in +679 to +1049 ms of the session, during the start-up work. Six of the 26 open frames in that window render in 20 to 63 ms; the frames before and after render in 0.7 to 5.6 ms (run 59 `session.log`). The fade starts at +566 ms, 500 ms after the first frame; the bar slide waits 1000 ms after its content is ready and was 36 of 36. Two proposals: (a) start the fade after the start-up window by raising `login_hold_ms` to 1200 and `slide_wait_ms` to 1500 (both tunables, no rebuild; the black hold grows by about 0.7 s and the bar comes about 0.5 s later); (b) render the fade over a still picture, as the fade to black does, so the frame is cheaper without changing the timing (more code, and a surface that maps during the fade shows at its end). Ask the owner before changing what he sees.
- Criterion 5, 2026-12-16: with `login_through_black = off` in the VM (fbdev emulation off, greeter 1.11.0+ochna36, cosmic-comp 0.1+ochna35.2), the frames before and after the switch show the wallpaper, with a black flash of about 0.12 s at the session compositor's takeover (2.701 to 2.779 s in `tmp/dock/a016/off2/brightness.tsv`); the released `+ochna35` took about 0.13 s on the same VM. The flash predates this feature; the exact cause is not proven. Criterion stays open.
- Criterion 6, 2026-12-16: not ticked. The hold + 2 x fade floor is in the unit test `the_screen_never_stays_black`; `desktop/fallback-test.sh` was 4 of 4 PASS (including `bad-conf`, wrong values still log in). The 5 s drop still has no run-time test: in the VM, with the greeter UI stopped after login, greetd stops the greeter compositor before 5 s, so the overlay never had to be dropped by `DIM_GIVE_UP`.
- Criterion 7, 2026-12-17: the still-picture fade is applied (owner option 2), timings unchanged. The session compositor renders the first desktop frame once into a still picture during the black hold and draws only that picture with the black overlay for the fade-in, like the fade to black; the greeter's fade-in is unchanged. Patch 0004 regenerated (673 lines). VM release build (cosmic-comp 0.1+ochna35.3, fbdev emulation off): unit tests 6 passed, `desktop/vm/login-test.sh` PASS, `anim-log-summary.py --check` PASS on both logs; session log has `open: still picture rendered in 124.6 ms` and 36 open steps over 639 ms. The VM's Virtual-1 logs no page-flip vblank lines (sequence 0), so the 85%/+2 flip check waits for P50 run 60 (`docs/test-runs/run60-fade-still.txt`); criterion 7 stays open. Package `tmp/deb-a016/cosmic-comp_0.1+ochna35.3_amd64.deb`. Close still picture still logs on SIGTERM in the VM (`close: still picture rendered in 19.3 ms`).

- Criterion 6, 2026-12-25: the review of the still-picture fade found a way to stay black. When the picture could not be rendered, every frame returned the error and tried again, and the fade never started. Fixed: a failed picture falls back to the live scene in the same frame, for the rest of the fade. VM with a forced failure of the picture: the old code is black from 0.94 s to the end of an 11 s capture; the fixed code logs `open: still picture failed, live scene instead`, starts to brighten at 2.86 s and is fully up at 3.67 s. Package `0.1+ochna35.3` has the fault and is replaced by `0.1+ochna35.4`.

- Images that keep the console framebuffer, 2026-12-25: without a value in `transitions.conf` the fade through black is now on only when `/sys/class/graphics/fb0` does not exist, so no image needs its own default. VM with the console framebuffer: package `0.1+ochna35.5` logs `login through black false`, `login-test.sh` PASS; the screen is dark from 1.26 to 2.47 s, the released `+ochna35` on the same VM from 1.27 to 2.51 s with one bright flash in between. The P50 has no `fb0`, so the fade stays on there. Run 60 uses `0.1+ochna42`.
- Release candidate, 2026-12-25: desktop run 42 (id 51740487951, commit `9549146`), all components present. VM with its packages: `login-test.sh` PASS and log check PASS; `desktop/fallback-test.sh` 4 of 4 PASS (`no-images`, `stock-comp`, `stock-greeter`, `bad-conf`), greeter gone 0.10 to 0.11 s after the session started.

Changes to stage 6 round 3 while the switch is on: criterion 6 (no dark frame from login to desktop) and criterion 7 (the box fades over the wallpaper) no longer apply, criterion 12 (the box shrinks) is removed, and "không chớp đen" means no sudden black frame.

Change 2026-12-15, replaces the agent default "the bars keep sliding as before" and changes round 3 criteria 8 and 11 (direction by name, 40 and 72 px, 22% bounce): the owner has one bar at the bottom and saw it appear stiffly after the desktop. The distance, time and curve are the agent's choice; `panel_slide_px`, `dock_slide_px`, `slide_ms` and `slide_overshoot_pct` change them.

Duyệt: OCHNA-A016 criterion 4, 2026-12-15, owner: "anh muốn dock cũng hiện nhẹ nhàng luôn".

Duyệt: OCHNA-A016, 2026-12-15, owner: "duyệt fade đen, nhớ animation mượt nhé".


## OCHNA-A007: tên hệ OchnaOS

Duyệt: OCHNA-A007, 2026-12-13.

Duyệt: OCHNA-A007 sửa: chỉ đổi `PRETTY_NAME`, giữ `NAME=Ubuntu` cho FortiClient (anh, 2026-12-13, phương án 1).

Cái gì: `os-release` ghi `PRETTY_NAME="OchnaOS (Beta 0)"`; mọi trường khác giữ nguyên, gồm `NAME=Ubuntu` và `ID=ubuntu`.

Vì sao: hệ vẫn tự xưng là Ubuntu; OchnaOS đang phát triển, chưa phát hành; phần mềm ngoài nhận máy theo `NAME` và `ID`.

Done when:
- [x] 1. Gói `ochna-release`: cài thì đổi tên, cài lại `base-files` hay nâng gói thì tên còn, gỡ thì `/usr/lib/os-release` giống từng byte bản của `base-files`. — bằng chứng: `packaging/release/test.sh` 10 PASS (2026-12-13, `dpkg` thật trong cây gốc tối thiểu, `chown` thay bằng lệnh rỗng).
- [x] 2. P50 nhận qua `ochna-update`: `hostnamectl` ghi `OchnaOS (Beta 0)`, `NAME` vẫn là `Ubuntu`, `dkms status` vẫn thấy driver NVIDIA, VPN FortiClient và RDP tới máy công ty vẫn chạy. — bằng chứng: run 56 (2026-12-13): `ochna-update` cài `ochna-release 1+ochna21`, `done`; `PRETTY_NAME="OchnaOS (Beta 0)"`, `NAME="Ubuntu"`, `nvidia/580.196.07` installed; sau `systemctl restart forticlient`, `hostnamectl` ghi `OchnaOS (Beta 0)`, anh xác nhận VPN và RDP chạy.
- [x] 3. Image dựng mới (cả bản không desktop) có tên mới. — bằng chứng: `base` run `49123577896` (không desktop), `base/vm-test.sh` với `SKIP_NVIDIA=1` trên P50 2026-12-13: `PASS os-release says OchnaOS (Beta 0), NAME stays Ubuntu`, `all checks passed`. Image có desktop chưa dựng lại; nó cài cùng gói `ochna-release` qua `base/build.sh`.

Ngoài phạm vi: `NAME`, `/etc/issue`, `/etc/lsb-release`, `VERSION`, các URL, `LOGO`.

## OCHNA-A012: CI cho pull request

Cái gì: mỗi PR được kiểm lỗi cú pháp, bản vá vỡ và bảo mật trước khi merge. Mã: `ci/check.sh`, `.github/workflows/pr.yml`.

Vì sao: làm lâu dài và theo dõi được.

Done when:
- [x] 1. Cú pháp mọi script shell và Python; lỗi thì check `gate` đỏ (PR thử). — bằng chứng: PR 12 (one broken shell script, one broken Python script, 2026-12-25), run 51710569852: `checks` and `gate` failed, merge state `BLOCKED`; closed without a merge.
- [x] 2. Mọi bản vá `desktop/patches/` áp được lên commit đã ghim, gồm `libcosmic`; lỗi thì `gate` đỏ. — bằng chứng: PR 13 (one `cosmic-applets` patch with a wrong context line, 2026-12-25), run 51710574656: `checks` and `gate` failed, merge state `BLOCKED`; closed without a merge. The unchanged patches pass in PR 11.
- [x] 3. Thành phần có bản vá đổi được build; thành phần không đổi thì bỏ qua. — bằng chứng: PR 1 build `cosmic-greeter` đạt (run 49139645346, 11 phút); PR 2 và 3 job `build` bị bỏ qua.
- [x] 4. `shellcheck` và `cargo audit` chạy và không chặn merge. — bằng chứng: PR 2 và 3 job `report` đỏ, `gate` xanh, merge được.
- [x] 5. Quét bí mật của GitHub (secret scanning, push protection) bật. — bằng chứng: `gh api repos/ginotrinh/33-ochna-os` ghi cả hai `enabled`.
- [x] 6. `main` chỉ nhận thay đổi qua PR có `gate` đạt, kể cả của chủ repo; tác vụ kernel theo lịch ghi `status` lên nhánh `kernel-status`. — bằng chứng: branch protection has `gate` required and `enforce_admins` true; scheduled run 50764937463 (2026-12-21) passed and the bot committed `1af2eb2` on `kernel-status` (`built=6.18.70`, `checked=2026-12-21`).

Ngoài phạm vi: chạy máy ảo trong CI; tự cài lên P50.

Duyệt: ba lớp và bắt buộc CI đạt mới merge, 2026-12-13.

Duyệt: tiêu chí 6, trạng thái kernel sang nhánh riêng ("làm (a)"), 2026-12-14.

### Đối chiếu SPEC OCHNA-A012 (2026-12-25)

- Done when: 6 of 6 met, evidence beside each criterion.
- Plan: two trial pull requests (12 and 13) instead of one, because `checks` stops at the first failing step.
- Decisions on the way: none that change the SPEC.

## OCHNA-A014: glass taskbar with three styles

What: the COSMIC panel bars (the owner's single bottom bar, and the panel and dock of the image default) are drawn as Aero glass: a tinted translucent fill, a gloss band over the upper half and a light top rim, over the blur that the theme already enables. Three styles can be switched in Settings, Desktop, Appearance: Aero blue (default), Aero clear, white glass; a fourth entry keeps the upstream look. Mockup: `docs/mockups/taskbar.py`.

Why: the owner asked for a taskbar like Windows 7 Aero and picked mockup B, keeping A and C as choices.

Design:
- The choice is one cosmic-config key, `io.ochna.Taskbar` v1 `style`: `aero-blue`, `aero-clear`, `white-glass`, `off`. A missing or unknown value means `aero-blue`. No field is added to the panel configuration.
- Patches: `cosmic-panel` draws the style, `cosmic-settings` adds the selector.
- Aero blue uses light text and icons in the applets.
- The opacity setting of a panel scales the alpha of the style.

Done when:
- [x] 1. Each style is drawn on the bar (VM screenshots, over the wallpaper and over a dark window). — bằng chứng: VM 2026-12-25, `cosmic-panel` 1.11.0+ochna38, a black terminal moved behind the bar: Aero blue, Aero clear and White glass each show their tint, gloss band and light rim over both; no panel panic.
- [x] 2. Choosing a style in Appearance changes the bar without logging out. — bằng chứng: VM 2026-12-14, clicking "Aero blue" in Settings redrew the panel and the dock in the running session.
- [ ] 3. Text and icons are readable in every style, and the glow of running apps is visible.
- [x] 4. A bad value of `style` gives the default look and no crash. — bằng chứng: VM 2026-12-14, `style` set to `"broken"` drew Aero blue and `cosmic-panel` kept running.
- [ ] 5. Blur is visible on the P50 and `anim-log-summary.py --check` on a P50 log passes.
- [ ] 6. The P50 receives it through `ochna-update` and the owner accepts it.

Out of scope: edge refraction, the round Start button of the mockup, the tray layout, window title bars.

Duyệt: 2026-12-14, "B đi em, nhưng cho phép tùy chỉnh sang A và C ở menu appearance trong system settings để anh tùy chỉnh qua lại nhé. ngoài ra làm luôn đi, ko cần chờ đâu, vì anh đang dùng luôn rồi".

Progress 2026-12-16: desktop CI run 38 built `b84a61b`; `cosmic-panel` 1.11.0+ochna38 and `cosmic-settings` 1.11.0+ochna38 are in `tmp/deb-49835818499`, and `docs/test-runs/run58-taskbar-trial.txt` points at them. Waiting for the review, then the P50 trial.

Progress 2026-12-17: P50 run 58 passed the style and crash-fix trial. Owner installed ochna38 (`dpkg` 00:16) and switched Aero blue, Aero clear, White glass, and Aero blue with a maximized Chrome window; the bar and dock stayed every time, 3 `cosmic-panel` and 13 `cosmic-applet` processes, and the journal has no panel panic. Criteria stay open where the run gives no evidence for them.

Progress 2026-12-25, criterion 3 not met: contrast of the clock against the bar, measured on the VM screenshots (4.5:1 is the usual minimum for text). Over the wallpaper: Aero blue 2.5, Aero clear 13.7, White glass 17.1. Over a black window: Aero blue 6.8, Aero clear 2.5, White glass 1.9. The dark text of Aero clear and White glass disappears over a dark window, and the light text of Aero blue is weak over the bright wallpaper. The owner chose a halo around the text ("taskbar: làm 2").

Progress 2026-12-25, halo: `cosmic-panel` draws a soft halo around the text and icons of every applet, white in Aero clear and White glass, dark blue in Aero blue, none in the upstream look (`desktop/patches/cosmic-panel/0002-ochna-taskbar-halo.patch`). VM screenshots, contrast of the clock against the pixels that touch it, before and after: Aero blue over the wallpaper 3.1 and 7.3, over a black window 10.2 and 11.3; Aero clear 14.3 and 16.7, 2.7 and 12.6; White glass 17.0 and 17.6, 2.8 and 12.5. (The figures of the paragraph above compare the clock with the average of the bar, so they are lower.) Criterion 3 stays open for the glow of running apps, which is weak on White glass, and for the P50.

Duyệt: OCHNA-A014 criterion 3, halo around the text, 2026-12-25, owner: "taskbar: làm 2".

## OCHNA-A015: macOS-like cursor

What: package `ochna-cursors-whitesur` (WhiteSur cursors, GPL-3.0, pinned commit of `vinceliuice/WhiteSur-cursors`), made the default cursor theme of the system, with a choice between it and the standard cursor in Settings, Desktop, Appearance.

Why: the owner asked for the desktop decoration in the order cursor, glass menus and notifications, window frames.

Design:
- The package follows `desktop/icons/build.sh`: fetched at a pinned commit, licence file shipped, wired into the `desktop` workflow, the apt list, `ochna-desktop` and `docs/ASSETS.md`.
- System default: the `x-cursor-theme` alternative and a gschema override.
- Per user: the selector writes `~/.icons/default/index.theme` and the GTK `cursor-theme` key; no root. It applies at the next login.

Done when:
- [x] 1. The cursor shows on the login screen and the desktop. — bằng chứng: VM 2026-12-25 with `ochna-cursors-whitesur` 0.0~gite190baf6+ochna0: login screen and desktop screenshots show the black WhiteSur arrow; `/usr/share/icons/default/index.theme` resolves to WhiteSur-cursors.
- [x] 2. The same cursor shows over a COSMIC app, a GTK app and an XWayland or snap app. — bằng chứng: VM 2026-12-25, screenshots over `cosmic-term`, `zenity` (GTK) and `xterm` (XWayland) show the same text cursor with a white edge.
- [x] 3. The selector returns to the standard cursor and back, after logging in again. — bằng chứng: VM 2026-12-25, `cosmic-settings` 1.11.0+ochna40 and `cosmic-comp` 0.1+ochna41 (desktop runs 40 and 41): after "Standard" and a new login the pointer differs from WhiteSur in 168 pixels of the crop, after "macOS-like" and a new login in 0; `~/.icons/default/index.theme` and the GTK key follow each choice.
- [ ] 4. The P50 receives it through `ochna-update` and the owner accepts it.

Out of scope: animated or per-app cursor themes.

Duyệt: 2026-12-14, "giữ thứ tự em đề xuất, em làm nhé".

Progress 2026-12-25: the selector is in `desktop/patches/cosmic-settings/0002-ochna-cursor-theme.patch`. The first trial stayed on WhiteSur after "Standard", an upstream fault of `cosmic-comp` fixed in `desktop/patches/cosmic-comp/0005-ochna-cursor-chosen-theme.patch`. "Standard" is Adwaita, the system default of Ubuntu before this package.

## OCHNA-A017: glass menus, notifications and window frames

Status: approved, look B. Looks A and C stay in the mockup for reference.

What: the menus that open from the taskbar, the menus of COSMIC apps, the notifications and the window frames get one glass look that matches the taskbar. Mockups: `docs/mockups/desktop-glass.py`.

- Look A: dark blue glass for menus and notifications, thin glass rim around windows.
- Look B: light glass for menus and notifications, thin glass rim (light at the top left, dark at the bottom right, a trace of pink and blue at the sides) on all of them.
- Look C: light glass for menus and notifications, thick translucent frame around windows, like Windows 7.

Why: on Aero blue the menus open as black boxes with a cyan accent, the unthemed dark look of COSMIC, because `ochna-theme` writes the light theme only and the panel gives its applets the dark one (VM screenshots 2026-12-25). The owner chose the order cursor, glass menus and notifications, window frames on 2026-12-14, and the iPhone rim on 2026-12-01 (`HANDOFF.md` item 17).

Done when:
- [x] 1. With Aero blue, the sound, power and network menus open in the chosen look, no black box (VM screenshots). — bằng chứng: VM 2026-12-25, trial build, screenshots `tmp/a017/shots/v1-{sound,power,network}.png`; the bar keeps its light text.
- [x] 2. The menus of a COSMIC app and a notification use the same look (VM screenshots). — bằng chứng: VM 2026-12-25, File menu of cosmic-files with the package of desktop run 45 (id 51753296333), two notifications with a trial build of the same patch (`tmp/a017/shots/rc-filemenu.png`, `clear-dark.png`).
- [x] 3. Text in menus and notifications has a contrast of at least 4.5:1 over the wallpaper and over a black window (measured). — bằng chứng: VM 2026-12-25, `tmp/a017/contrast.py`: final fill, everything behind it black: lowest 5.3:1 in the sound menu (run 45 package), 6.1:1 in a notification. The blue close icon of a notification is weaker there; it is not text.
- [x] 4. Every window has the chosen frame, COSMIC, GTK and XWayland apps alike; a maximized window has none (VM screenshots). — bằng chứng: VM 2026-12-25, cosmic-files, zenity and xterm have the rim, maximized cosmic-files has none (`tmp/a017/win1.png`, `apps-max.png`).
- [ ] 5. Opening a menu and dragging a window stay smooth on the P50 (`anim-log-summary.py --check` and the owner).
- [ ] 6. The P50 receives it through `ochna-update` and the owner accepts it.

Out of scope: menus that apps draw themselves (Chromium, Firefox, VS Code, GTK), icons, the login screen.

Duyệt: OCHNA-A017, look B (light glass with the iPhone rim), 2026-12-25, owner: "mẫu 2 đi em".

Progress 2026-12-25:
- The rim is drawn by `cosmic-comp` (patch 0006), the glass fill by `libcosmic` (patch 0002). `cosmic-panel` tells its applets with `OCHNA_POPUP_THEME` that only the bar needs light text (patch 0003).
- The 3 px accent frame around the active window is off by default in the light theme (`active_hint` 0): it covered the rim. Focus shows in the coloured window buttons and the stronger shadow.
- The fill is 0.80 at the top, 0.61 at 42% and 0.54 at the bottom, close to the mockup with its gloss. Owner, 2026-12-25, asked to choose between the first trial (0.86 to 0.68) and a clearer glass: "2 đi em".
- Ways back, checked in the VM: dark mode keeps the upstream menus and frame; the taskbar styles white glass and off show the same light menus; no panel, applet or compositor crash while switching.
- Desktop run 45 (id 51753296333, commit of the clearer fill): all 25 artifacts, 33 packages installed in the VM without an error. `login-test.sh` PASS with the fade through black on (`drm_kms_helper.fbdev_emulation=0`, as on the P50).
- Desktop run 48 (id 51767491359), with OCHNA-A018 and OCHNA-A019, replaces run 45 as the release candidate: 33 of its 34 packages installed in the VM, dpkg exit 0. `login-test.sh` PASS with `login through black true` (2026-12-25, `tmp/a018/login48f`). A first run had passed with the fade off, because `esp-sync` had rewritten the VM boot entry; the P50 keeps the setting in `/etc/kernel/cmdline.d/ochna-splash.conf`.
- After suspend and wake the VM screen stays black, with run 45 and with run 42 alike. Cause: the virtual graphics card, not OchnaOS. The kernel driver `virtio_gpu` has no suspend or resume functions (6.18.65 source, `virtgpu_drv.c`), so the card forgets its buffers; the kernel accepted all 28 drawing calls of the traced run without an error, and a compositor started after the wake stays black too. The VM cannot test sleep of the display; the P50 has to.


## OCHNA-A018: glass rim on buttons, taskbar tiles and folders

Status: approved. Mockup: `docs/mockups/desktop-motion.html` (button "Viền kính").

What: the rim of OCHNA-A017 on small things: the window buttons, the filled buttons of COSMIC apps, the tiles of running apps on the taskbar, and the folder icons.

Why: the owner chose the iPhone rim for buttons, dock, frames and folders on 2026-12-01 (`HANDOFF.md` item 17); frames, menus and notifications have it since OCHNA-A017.

Done when:
- [x] 1. The close, minimize and maximize buttons and the filled buttons have the rim in the light theme (VM screenshots). — bằng chứng: VM 2026-12-25, desktop run 48 (id 51767491359), Files, Terminal and Settings (`tmp/a018/shots/term.png`); the "Save" button of the new folder dialog with the package of run 46, same patch for solid buttons (`noise.png`).
- [x] 2. The tiles of running apps have the rim in every glass taskbar style (VM screenshots). — bằng chứng: VM 2026-12-25, desktop run 48 (id 51767491359), `tmp/a018/shots/bar-{aero-blue,aero-clear,white-glass}.png`.
- [x] 3. The folder icons have the rim at the sizes used in Files and in the dock, and stay sharp (VM screenshots). Rendered in a browser at 150, 64 and 32 px (`tmp/a018/icons.png`), in Files (list view, about 44 px) the folders have the rim and are sharp (`tmp/a018/shots/folders.png`). In the dock a test entry with the icon `folder` has the rim and is sharp (`dock-folder-x3.png`); Files itself has its own icon there. — bằng chứng: VM 2026-12-25, desktop run 48.
- [x] 4. Dark mode and high contrast keep the upstream look, and button text keeps at least 4.5:1 (measured). — bằng chứng: VM 2026-12-25, desktop run 48 (id 51767491359), dark mode in `tmp/a018/shots/dark.png`: no rim on the window buttons, upstream frame; the taskbar tiles keep the rim on the blue bar in both modes. "Save" text 6.2:1. High contrast (`is_high_contrast` set to `true` in the light theme, palette unchanged): no rim on the window buttons and the window (`hc-window2.png`).
- [ ] 5. The P50 receives it through `ochna-update` and the owner accepts it.

Out of scope: app icons other than folders (own icon set, backlog 2), apps that draw their own buttons (Chromium, Firefox, VS Code).

Duyệt: OCHNA-A018, 2026-12-25, owner: "duyệt viền kính".

Progress 2026-12-25:
- Packages of desktop run 46 (applets, files) in the VM: window buttons, a filled "Save" button and the folder icon file have the rim. Eight "folder-open" icons have another drawing and stay as they are.
- The first rim of the taskbar tiles was four straight lines and stuck out of the round tile; it is now the outline of the tile in eight bands from light to dark.

## OCHNA-A019: motion of windows and workspaces

Status: approved, style 1. Style 2 stays in the mockup `docs/mockups/desktop-motion.html` for reference. It is criterion 2 of stage 6 round 4.

What: opening, closing, minimizing and restoring a window and switching workspaces each have one short effect.

- Style 1, light, like macOS: a window opens from 92% size and fades in; closing is the reverse and shorter; workspaces slide.
- Style 2, tilted glass, like Aero: a window also tilts back while it opens, closes and minimizes; both workspaces shrink a little while they slide.

Why: `cosmic-comp` animates minimizing and workspace switching, but a window appears and disappears at once.

Done when:
- [ ] 1. Opening takes at most 280 ms, closing 200 ms, minimizing and restoring 300 ms, a workspace switch 460 ms (compositor log).
- [x] 2. A window that opens takes keyboard input at once; the effect never delays typing (VM). By design: the window is in the layout and has the focus from the start, only its picture is late. — bằng chứng: VM 2026-12-25, `tmp/a018/typing.py 5`, cosmic-term, a key about every 40 ms: the keyboard focus comes 5.5 to 9.6 ms after the first picture with the effect and 5.4 to 6.3 ms without it, the first key 9.6 to 28.9 ms and 11.8 to 30.4 ms.
- [x] 3. A closed window fades out although its app is gone, also when the app crashes, and leaves nothing on the screen (VM). — bằng chứng: VM 2026-12-25, test build of the same code ten times slower, closed with the button (`tmp/a018/cc.png`) and with SIGKILL at the real speed (`kill2.png`).
- [ ] 4. No effect for menus, notifications and the login; full screen and the lock screen work as before (VM).
- [x] 5. One setting turns the new effects off, without a restart. — bằng chứng: VM 2026-12-25, `false` in `~/.config/cosmic/io.ochna.Motion/v1/windows`: the window appears in one frame (`tmp/a018/motion-vm.sh off`). The switch "Animate windows when they open and close" in Settings, Window management, writes that file (package of desktop run 49, id 51780232547, clicked off and on in the VM).
- [ ] 6. At least 85% of frames on the next vblank and no gap over 2 vblanks on the P50 at 4K (`anim-log-summary.py --check`).
- [ ] 7. The P50 receives it through `ochna-update` and the owner accepts it.

Out of scope: the genie shape of macOS minimizing, wobbly windows, the workspace overview.

Duyệt: OCHNA-A019, style 1 (light, like macOS), 2026-12-25, owner: "chuyển động 1".

Progress 2026-12-25:
- VM, test build with the effects ten times slower, frames recorded: a new window grows from 92% to its size without a jump; closing with the button and killing the app with SIGKILL both shrink and fade the last picture and leave nothing behind; the same for xterm with its server-side header; the text `false` in `~/.config/cosmic/io.ochna.Motion/v1/windows` turns the effects off at once.
- P50, run 61 (owner, desktop run 50): login smooth, closing smooth, opening Files and Terminal a little jerky; sleep and wake work, with a quick flash (backlog `OCHNA-A009`). The opening effect lacked two things the login fades needed on this GPU: rendering right after the vblank, and no blur while the picture changes. Patch `cosmic-comp/0008` adds the first for both window effects, one trace line per effect in `~/ochna-comp.log`, and the key `open_blur` (`true`, `false`, `alternate`) to compare the second. In the VM a frame takes 52 ms with blur and 27 ms without (13 and 3 trace lines); the P50 decides (run 62).
- P50, run 62 (desktop run 51, 4K, Files and Terminal, 8 windows opened): with blur three of four openings drew 6 to 8 steps, without blur 9 to 14; flips on time 56% and 73%, closing 89%. A late frame also made the effect jump, up to 50% of the way in one step, because it followed the wall clock. Now the glass is not blurred while a window opens, and each drawn frame moves the effect by at most 20 ms, so a late frame makes it longer instead of making it jump. Log: `tmp/a018/p50-run62.log`, reader `tmp/a018/effects.py`.
- P50, run 63 (desktop run 53): owner "hiện tại mọi thứ mượt mà rồi". 13 windows opened in 12 to 18 steps each, largest step 25% (run 62: 6 to 14 steps, up to 50%); closing 88% of flips on time. Criterion 6 is not met by its number: opening has 69% of flips on time while the apps start, longest gap 6 vblanks (this count includes flips after the effect). Criterion 1: a late frame makes opening longer than 280 ms, 266 to 403 ms in this run.
- The effects belong to floating windows. Tiled windows keep the upstream motion, a stack of windows closes at once.
- While a window closes its glass is not blurred, and the title and buttons of a server-side header are not drawn.
- The VM draws with the CPU, about ten frames per second, so criterion 6 needs the P50.

## OCHNA-A022: the screen fades out before sleep and fades in after the wake

Status: done on the P50 (run 68, 2026-12-27), waits for the merge.

What: Suspend, or closing the lid, darkens the screen to black; after the wake the lock screen fades up from black.

Why: today the desktop is cut off, and the wake shows grey and a black jump (owner, 2026-12-08 and 2026-12-25). The cause is the console move of the NVIDIA sleep script (backlog `OCHNA-A009`). The console move stays; it happens while the screen is black.

Done when:
- [x] 1. The screen is black before the compositor loses it, at most 350 ms after the request to sleep (compositor log, P50). — bằng chứng: run 68, ten sleeps: 269 to 300 ms.
- [x] 2. After the wake the first visible picture comes up from black, without a grey or bright frame (phone video, P50). — bằng chứng: judged by the owner's eye, not by a video; the grey step that is left is the lowest light of the panel, accepted by him on 2026-12-27.
- [x] 3. The desktop is never visible after the wake before the lock screen. — bằng chứng: run 68: the reveal starts 370 to 389 ms after the first frame, before the limit of 500 ms, so each time because the lock screen was drawn.
- [x] 4. Sleep is never prevented or late: with a fade that hangs, the machine still sleeps within 2 s (VM, forced failure). — bằng chứng: VM 2026-12-26, build with a forced 3 s hang while drawing: request 23.714 s, kernel suspend entry 24.122 s, so 0.41 s.
- [x] 5. The screen never stays black after the wake: the picture is fully there at most 3 s after the console returns, also when the fade fails (VM, forced failure). — bằng chứng: VM 2026-12-26: without any lock screen the picture is complete 1.25 s after the wake; with a forced 3 s hang in the middle of the reveal it still comes back, 3.6 s after the wake.
- [x] 6. Ten sleeps in a row on the P50 without a hang. — bằng chứng: run 68, 10:37 to 11:07: 10 `PM: suspend entry`, 10 `exit`, 10 complete fades and unlocks, light back at 256 each time; one of 10 min, one by the lid.
- [x] 7. The effect follows the switch "Animate windows when they open and close" in Settings. — bằng chứng: VM 2026-12-26: with the switch off the screen cuts as before (`tmp/a022/cases.sh off`), with it on it fades.

Out of scope: hibernation, removing the console move of the NVIDIA script, the time the laptop panel itself needs to light up.

Duyệt: OCHNA-A022, 2026-12-26, owner: "cách 1" (fade; not the removal of the console move).

Progress 2026-12-26:
- `cosmic-comp` 0009 (`backend/render/sleep_fade.rs`): the compositor holds its logind delay lock for 340 ms and darkens to black by 280 ms; after the console is back it holds black until the lock screen is drawn, at most 500 ms, then fades it in within 350 ms.
- Test: `tmp/a022/sleep-vm.sh`, a sleep that stops before the hardware (`pm_test` freezer), with two units that move the console like `nvidia-sleep.sh`. Released 0.1+ochna53: brightness 208 cut to 0, after the wake 0, 208, 0, 207 within 0.2 s, which is the flash the owner sees. New build: 206 down to 0 in about 0.2 s, black during both console moves, then up from 0 to 206 in 0.35 s without a jump.
- Ten sleeps in a row in the VM: ten complete fades, no crash. Criterion 6 still needs the P50.
- After the wake the P50 needed about 1.8 s to draw its first frame (2026-12-25, `OCHNA-A009`); the screen is black during that time.
- P50 run 64 (2026-12-26, 0.1+ochna54, kernel 6.18.70, NVIDIA 580.196.07): sleep and wake work, 4 complete fades in the trace (2 boots). Owner: smoother, but after the wake black jumps to grey, then grey to colour is smooth.
- P50 run 65 (2026-12-26): a script lowered the backlight while the screen was black and raised it with the reveal; owner: "hết giật". So the grey is the light of the panel behind a black picture. `cosmic-comp` 0010 (`backend/backlight.rs`) does the same through logind, 170 to 1 and back within 500 ms. The same code moved the P50 from 170 to 165 and back to 170; the VM has no backlight.
- P50 run 66 (2026-12-26, 0.1+ochna55): the unlock fade works ("no mo dan sang Desktop"), one jump is left, from black to grey when the panel switches its light on. Not known yet: whether the light was really low at that moment, or the lowest level of the panel is that visible. The driver never lights the panel below the minimum of its firmware (i915, `__intel_backlight_enable`). The compositor now traces the level when it is lowered, at the first frame and at the end (run 67).
- P50 run 67 (2026-12-27, 0.1+ochna56): the light was at its lowest level before the sleep and at the first frame (trace: `lowered: 1`, `at the first frame: 1`, `back: 426`). So the grey step that is left is the lowest light of the panel. The owner accepts it ("chấp nhận bậc xám"); criterion 2 holds with this exception.
- P50 run 68 (2026-12-27, 0.1+ochna56): ten of ten. In two of the ten wakes `cosmic-comp` logged "Failed to resume drm device" once (10:53:30, 11:04:29); picture and fades were complete both times, cause not known.

## OCHNA-A023: the lock screen fades out when it is unlocked

Status: built at the owner's request, waits for his check on the P50.

What: after the right password the lock screen fades out over the desktop within about 0.3 s.

Why: the desktop jumps in (owner, 2026-12-26: "nhập password, vào desktop thì nó ko mượt mà bị giật thẳng vào liền"). The login after a start has had its own transition since OCHNA-A016.

Done when:
- [x] 1. The picture goes from the lock screen to the desktop without a jump. — bằng chứng: VM 2026-12-26, `tmp/a022/unlock-vm.sh un2`: distance to the desktop 48.5, 46.6, 44.0, 40.5, 36.3, 33.1, 28.4, 23.0, 19.4, 14.8, 10.4, 7.1, 5.0, 2.9, 1.5, 0.2 over 0.38 s; with the effect off it goes from 47.4 to 1.5 in one step.
- [x] 2. The desktop is never covered for more than 1 s after the unlocking, and never visible before it. — bằng chứng: unit test `the_desktop_never_stays_covered`; the effect starts in the unlock handler, after the session is unlocked.
- [ ] 3. At least 85% of frames on time on the P50 at 4K, and the owner finds it smooth. — the owner finds it smooth (runs 66 to 68); the share of frames is not measured, the trace has no frame times for this fade.
- [x] 4. It follows the switch "Animate windows when they open and close". — bằng chứng: VM 2026-12-26, `unlock-vm.sh unoff`.

Out of scope: the way into the lock screen, the login after a start.

Requested: OCHNA-A023, 2026-12-26, owner: "fix được ko ?"

## OCHNA-A026: a selected desktop icon has one glass frame

Status: accepted by the owner on the P50, 2026-12-27; waits for the merge.

What: on the desktop, a selected item gets one light glass frame around its icon and its name, with a white edge and a bold name. The item under the mouse gets the same frame, fainter. An item in rest looks like one under the mouse without the frame: plain black text in the light theme, plain white text in the dark theme.

Why: the icon had a white background and the name a blue one, two marks for one thing (owner, 2026-12-26: "vi sao luc chon no lai hien background o ca icon va text ben duoi").

Done when:
- [x] 1. Selected, hovered, several selected and a long name look like the mockup `docs/mockups/desktop-icon-select.py` (picture from the VM). — bằng chứng: VM 2026-12-27, `tmp/a022/icon-shots.sh`, `icon-real.png`.
- [x] 2. Icon and name do not move when the item is selected, and the frame never touches the item below. — bằng chứng: the same picture; a cell is 3 lines of text high and the frame ends inside it (names of one, two and three lines seen).
- [x] 3. Windows of the file manager look as before, in grid and in list view. — bằng chứng: VM 2026-12-27, old and new program, everything selected, one name of three lines: no pixel differs in either view (`tmp/a022/files-check.sh`, package 1.11.0+ochna62).
- [x] 4. The name is readable on the frame, in the light and in the dark theme (contrast at least 4.5:1). — bằng chứng: `tmp/a022/icon-contrast.py`: light 10.8 to 15.0, dark 6.3 to 10.9.
- [x] 5. The owner accepts it on the P50. — bằng chứng: 2026-12-27, package 1.11.0+ochna62, owner: "ổn rồi nhé", with four screenshots.
- [x] 6. An item in rest has no background and no halo: the name is the same text as on the frame, black in the light theme, white in the dark one. In the light theme it is readable at the top and at the bottom of the wallpaper (mockup `docs/mockups/desktop-icon-rest.py`). — bằng chứng: VM 2026-12-27, package 1.11.0+ochna62, `icon-real.png`. In the dark theme on this bright wallpaper the lower names can hardly be read; the owner was told and chose plain white.

Out of scope: blur behind the frame (icons and wallpaper are not separate surfaces for the compositor there).

Changed 2026-12-27 after the owner saw it on the P50 ("lúc chưa chọn gì thì icon nó vẫn có background, ko đúng lắm với expected"): criterion 6, the name in rest is now in scope. Changed again the same day after he saw the light halo ("lúc chưa chọn gì thì nó phải giống như lúc chọn nhưng ko có background, màu text là đen nhé"): no halo in the light theme; then for the dark theme "sửa chữ trắng là đc, còn lại giữ nguyên": no halo there either.

Duyệt: OCHNA-A026, 2026-12-27, owner: "duyệt mẫu icon"; criterion 6: "kiểu 1, áp kiểu 2 nền tối"
