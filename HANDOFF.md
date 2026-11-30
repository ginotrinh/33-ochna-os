# HANDOFF — 33-ochna-os

## NEXT ACTION

1. ✅ **XONG 2026-11-27 (Lucina):** build không BTF 1:25:35, `kernel/vm-test.sh` 4 PASS (`c6a928a`) ~~**Build thử kernel ở máy anh, boot trong máy ảo Ubuntu 26.04**~~
2. ✅ **XONG 2026-11-28 (Lucina):** anh chọn giữ BTF và nén zstd; build 1:46:13, đỉnh 23.0 GiB, VM test 4 PASS, hết `bpf-restrict-fs` (`b52c8ed`) ~~**Đo build có BTF rồi anh chốt giữ BTF**~~
3. ✅ **XONG 2026-11-28 (Lucina):** run `46082094150` đạt cả 4 job, Release `v6.18.65-ochna`; 2 run trước hỏng NVIDIA vì gói headers thiếu `Depends` (sửa `OCHNA-K10`) ~~**Đọc kết quả lần chạy tay đầu tiên của workflow `kernel`**~~
4. ⏳ **Kiểm lần chạy theo lịch đầu tiên (thứ Hai 2026-11-30, 02:00 UTC tức 09:00 giờ VN)** — lịch đã bật (`OCHNA-K12`); tiêu chí 4 chỉ đạt khi có một lần chạy theo lịch (tuần có bản mới thì build, không có thì ghi `kernel/status`).
   - 2026-11-30 10:22 (giờ VN, UTC+7): chưa có run `event=schedule` nào; workflow `active`, khối `schedule` trên `origin/main` đúng. Mốc chờ: 12:00 trưa thứ Hai 2026-11-30 giờ VN (05:00 UTC). Quá mốc vẫn không chạy thì coi như GitHub bỏ lượt; anh chọn chờ thứ Hai 2026-12-07 09:00 sáng giờ VN hoặc dời phút khỏi `:00`. Chạy tay không tính cho tiêu chí này.
   - 2026-11-30 12:02 (giờ VN): tới mốc vẫn 0 run `event=schedule`. Anh chọn hướng 3 (`OCHNA-K13`, `56841e6`): lịch tuần dời sang `17 2 * * 1` (09:17 sáng thứ Hai giờ VN) và thêm lượt tạm `43 5 * * 1` (12:43 trưa thứ Hai giờ VN). Lượt tạm chạy xong thì bỏ dòng cron tạm, đóng tiêu chí 4.
   - 2026-11-30 14:02 (giờ VN): lượt tạm 12:43 cũng không chạy (0 run `event=schedule`); githubstatus không có sự cố Actions hôm đó. Anh chọn chờ lượt tuần thứ Hai 2026-12-07, 09:17 sáng giờ VN; đã bỏ dòng cron tạm. Vẫn không chạy thì chuyển sang kích hoạt từ ngoài (systemd timer gọi `gh workflow run`, phải sửa SPEC giai đoạn 1).
5. ✅ **XONG 2026-11-28 (Lucina):** anh duyệt SPEC giai đoạn 2, sửa cùng ngày thêm dựng image trên CI ~~**Anh duyệt SPEC giai đoạn 2 (nền)**~~
6. ✅ **XONG 2026-11-28 (Lucina):** run `46117066579`, `base/vm-test.sh` 10 PASS, dmesg 0 lỗi; tiêu chí 2 tới 6 đạt ~~**Dựng image nền trên CI rồi thử trong VM ở máy anh**~~
7. ✅ **XONG 2026-11-28 (Lucina):** `base/build.sh` không `sudo` ở máy anh exit 0, 1:51.85; SPEC giai đoạn 2 đạt 6/6 ~~**Kiểm tiêu chí 1 giai đoạn 2 ở máy anh**~~
8. ✅ **XONG 2026-11-28 (Lucina):** 4a đạt 4/4 (`base/update-test.sh` 6 PASS, `base/vm-test.sh` 10 PASS) ~~**Làm 4a (kernel vào ESP)**~~
9. ✅ **XONG 2026-11-29 (phiên 33-ochna-os):** SPEC giai đoạn 3 vòng 1 đạt 7/7 (docs/SPEC.md, mục Đối chiếu SPEC); image base run 46281809720; việc còn lại ở backlog mục 2, 3 ~~**Làm giai đoạn 3 vòng 1, desktop ochna-aero**~~ — SPEC duyệt 2026-11-28; thư mục `desktop/` có `LICENSE` GPL-3.0 riêng (anh duyệt); bắt đầu bằng build COSMIC từ mã `github.com/pop-os` trên CI.
   - 2026-11-28: 24 thành phần COSMIC build đạt; image có desktop boot tới greeter, user thử đăng nhập vào desktop (panel, dock, applet chạy; `desktop/login-test.sh`, ảnh `build/desktop-first.png`). Bước sau: theme ochna-aero lớp 1 (cấu hình mặc định ở `/usr/share/cosmic`, hình nền), rồi tiêu chí 1 (không còn chữ COSMIC). Còn mở: `pam_env` báo "Unable to open env file: /etc/default/locale" 3 lần mỗi lần boot dù file có trong image (root 0644, `LANG=C.UTF-8`), chưa rõ nguyên nhân.
   - 2026-11-28: theme lớp 1 xong ở máy ảo (gói `ochna-aero-theme`, `desktop/theme/`; ảnh `build/desktop-app.png`): nền sáng, màu nhấn #1559A8, Roboto Condensed, bo góc, hình nền Aero. Tiêu chí 2 chờ anh duyệt bằng mắt; chưa chạy qua CI (cần push rồi chạy `base` với `desktop_run=46151070225`). Còn: nền greeter của tài khoản mới, icon thiếu trên dock.
   - 2026-11-29: tiêu chí 2 anh duyệt; tiêu chí 1 gần xong (OCHNA-D8, đổi tên COSMIC lúc build kể cả crate git); chờ anh chốt chữ COSMIC trong `--help` CLI có tính không.
   - 2026-11-29: anh chốt sạch tuyệt đối (đổi cả chuỗi Rust, `--help`); deb mới sạch, image base run 46227143000 chưa kiểm xong (mạng chậm). Tiêu chí 5 đạt bằng cấu hình (blur có sẵn trong cosmic-comp). Anh chốt: giữ COSMIC; viền khúc xạ kiểu Liquid Glass và global menu để sau, khi anh đã cài lên máy thì tối ưu trên máy rồi đưa về source.
   - 2026-11-29: tiêu chí 1 đạt; tiêu chí 3 xong trên image base run 46249434650, chờ anh duyệt ảnh màu và vị trí nút (`build/c3-*.png`).
   - 2026-11-29: tiêu chí 3 anh duyệt; tiêu chí 4 (đèn sáng dock) xong trên image base run 46262613126, chờ anh duyệt ảnh. Còn tiêu chí 6, 7.
   - 2026-11-29: tiêu chí 4 anh duyệt (dock kính trắng, icon WhiteSur).
   - 2026-11-29: tiêu chí 6 đạt không bấm chuột (chuột ảo không chạy với virgl); anh sẽ kiểm tay trên máy ảo trước khi cài thật, lỗi gặp lúc đó ghi thành backlog. Còn tiêu chí 7.

10. ✅ **XONG 2026-11-30 (phiên 33-ochna-os):** SPEC 4b đạt 5/5 (docs/SPEC.md, mục Đối chiếu SPEC giai đoạn 4b); kho thật trên Pages (run apt 46297527774), VM image N (base 46295432142) cập nhật N→N+1 kernel 6.18.64→6.18.65 và cosmic-randr +ochna20→+ochna21 ~~**Làm giai đoạn 4b, kho apt có ký và `ochna-update`**~~ — SPEC duyệt 2026-11-30; code xong và test local, VM đạt (`9a42aed`, notes OCHNA-U5); khoá thật `DFD80AC9…D8569BBB` trong secret `APT_SIGNING_KEY`, Pages bật.
   - 2026-11-30: desktop run #19 (`46291347135`, một thành phần) cho version `+ochna19`; run đủ #20 (`46291661344`) đạt 26/26. Đã làm hết các bước sau: workflow `apt` với `desktop_run` = run #20 (kiểm gpgv của secret, `Cache-Control`, sha256 kernel deb); lần xuất bản hỏng cố ý (tiêu chí 5); dựng image N rồi thử N→N+1 desktop và kernel (tiêu chí 3); đánh dấu SPEC 4b kèm bằng chứng; `task-mark.py done`.
11. ✅ **XONG 2026-11-30 (phiên 33-ochna-os):** anh duyệt 2026-11-30 kèm hướng cài từ Ubuntu đang chạy; dòng Duyệt trong docs/SPEC.md, plan ở docs/PLAN.md ~~**Anh duyệt SPEC giai đoạn 4c vòng 1 (image cài, trình cài trong máy ảo)**~~ — `docs/SPEC.md` mục 4c; anh chốt 2026-11-30: cài thay Windows trên `sdb` (SATA 512 GB), không mã hoá. Chưa có dòng `Duyệt:`, chưa làm code.

12. ✅ **XONG 2026-11-30 (phiên 33-ochna-os):** SPEC 4c vòng 1 đạt 7/7 (docs/SPEC.md, mục Đối chiếu SPEC giai đoạn 4c vòng 1); install-test 18/18, install-ubuntu-test 5/5 trên base run 46354544731 ~~**Làm giai đoạn 4c vòng 1, image cài và `ochna-install`**~~ — SPEC duyệt 2026-11-30, plan 8 bước ở `docs/PLAN.md`; thử hết trong QEMU, không chạy trình cài trên máy thật.

13. ✅ **XONG 2026-11-30 (phiên 33-ochna-os):** SPEC 4c vòng 2 đạt 5/5 (docs/SPEC.md, Đối chiếu SPEC giai đoạn 4c vòng 2); P50 boot OchnaOS từ sdb, Wi-Fi, Restart, âm thanh, pin chạy; lỗi còn lại ở backlog 10-13 ~~**Giai đoạn 4c vòng 2: cài OchnaOS lên `sdb` của P50 từ Ubuntu đang chạy**~~ — SPEC vòng 2 ở `docs/SPEC.md` chờ anh duyệt; anh chốt 2026-11-30: tắt SSH, image base run 46354544731, không kiểm tay trong VM trước, chưa cài NVIDIA. Anh sao lưu Windows trên `sdb` trước khi cài.
   - 2026-11-30: SPEC vòng 2 duyệt, tiêu chí 1 đạt. Windows `Users` đã chép sang `/mnt/devops/backup-win11-2026-11-30/` (163 GB, checksum 6 thư mục chính khớp). 22:00 (giờ VN): anh cài lên `sdb` bằng `ochna-install` bản `5f813ea` từ Ubuntu, exit 0, log `build/install-p50.log`; root PARTUUID `38adf78e-1c2f-4ee6-9752-db8c727924f8`; `lsblk` của `nvme0n1` và `sda` trước và sau giống hệt (`build/p50-disks-{before,after}.txt`); mật khẩu không có trong log.
   - Việc tiếp (phiên sau khi anh reboot): (a) anh boot lại Ubuntu một lần, xác nhận Ubuntu lên bình thường (phần còn lại của tiêu chí 2); (b) anh bấm F12, chọn ổ SAMSUNG MZNLN512, kiểm greeter, đăng nhập, Wi-Fi, chạy `ochna-update` và `ss -ltn` (tiêu chí 3, 4); (c) về Ubuntu, agent `sudo mount -o ro /dev/sdb2 /mnt/ochna` (anh gõ), đọc `journalctl -D /mnt/ochna/var/log/journal --list-boots` và log lần boot đó, ghi lỗi thành backlog (tiêu chí 5); rồi đánh dấu SPEC, `task-mark.py done` cho `OCHNA-4c2`.
   - 2026-11-30 22:10: (a) Ubuntu boot lại được, tiêu chí 2 đạt (`f84cd0b`). (b) Boot OchnaOS: greeter và đăng nhập được; Wi-Fi "unable to connect", nút Restart, Shut down không tác dụng. Journal (`build/ochna-journal.log`): NetworkManager từ chối `gino` "Not authorized" vì image thiếu `polkitd` (Recommends bị bỏ); cũng thiếu pipewire, upower, bluez... `sudo init 6` hỏng cả trên Ubuntu 26.04 (không có `telinit`), dùng `sudo reboot`. Sửa `desktop/packages.txt` (`4a84531`), base run 46448518386 dựng lại image. Việc tiếp: tải image mới, thử quyền mạng của phiên user trong VM (`pkcheck`), anh cài lại lên `sdb` hoặc vá tại chỗ (anh chọn).
   - 2026-11-30 22:49: anh chọn cài lại; image base run 46448518386 (`login-test` polkit 4/4, `install-test` 22/22); `ochna-install` exit 0 (`build/install-p50-2.log`), root PARTUUID `010f6b19-…`, NVMe và HDD không đổi, mật khẩu không có trong log. Việc tiếp: anh boot OchnaOS (F12), thử Wi-Fi, nút Restart, `sudo ochna-update; echo exit=$?; ss -ltn`; về Ubuntu, agent đọc journal (`sudo mount -o ro,noload …-part2 /mnt/ochna`, `journalctl -D /mnt/ochna/var/log/journal`), đánh dấu tiêu chí 3–5.
   - 2026-11-30: sửa sau review (`51c3ac7`, `base/install-test.sh` 22/22): mật khẩu không hiện khi gõ (`stty -echo` khi stdin là terminal), danh sách ổ và bước xác nhận in filesystem và nhãn trên ổ, hệ thống đã cài bỏ `console=ttyS*`, `esp-sync` gỡ kernel thừa trước khi chép. `install-test.sh` có kiểm chạy qua `script` không lộ mật khẩu và không còn console serial.
   - Đưa vào SPEC vòng 2: kiểm `/etc/fstab`, `/etc/crypttab`, resume của Ubuntu trên P50 không trỏ tới `sdb` (đọc, không ghi); anh quyết có bật `ssh.socket` và đăng nhập bằng mật khẩu trên laptop không; chỗ lưu image lâu dài (artifact `ochna-base-img` chỉ giữ 3 ngày).

## Tồn đọng (backlog)

### Mọi máy

1. ✅ **XONG 2026-11-27 (Lucina):** `LICENSE` GPL-2.0 ~~**Chọn license cho repo**~~
2. ⏳ **Tự thiết kế bộ icon riêng cho ochna-aero** — anh chốt 2026-11-29: tạm dùng WhiteSur (`ochna-icons-whitesur`, tên app COSMIC ghép qua `desktop/icons/aliases.txt`); sau này vẽ bộ icon riêng theo màu và hình anh muốn, đóng gói cùng khuôn `desktop/icons/`, đổi `icon_theme` trong `theme.ron`.
3. ✅ **XONG 2026-11-30 (phiên 33-ochna-os):** anh chọn bỏ bước này 2026-11-30, kiểm thẳng trên P50 (4c vòng 2) ~~**Anh kiểm tay desktop trên máy ảo trước khi cài thật**~~ — chọn bộ icon (Settings › Appearance) và hình nền (Settings › Wallpaper) từ danh sách, nút cửa sổ, dock, kính mờ; lỗi gặp được ghi thành việc riêng trong backlog. Chuột ảo trong máy ảo GPU của agent không chạy nên phần bấm chọn chưa ai xem bằng mắt.
4. ⏳ **Bản build ở máy bị kho đè** — build local mặc định `+ochna0`, nhỏ hơn mọi bản đã xuất bản, pin 900, nên `ochna-update` thay gói tự cài trên P50 bằng bản của kho. Cần cách giữ gói (`apt-mark hold` hoặc số build cao hơn) trước khi anh tối ưu trên máy.
5. ⏳ **Gói kernel cũ không tự gỡ** — `esp-sync` chỉ giữ 3 kernel mới nhất trên ESP (`KEEP=3`), nhưng gói `linux-image` cũ vẫn nằm trong `/boot` và root; quyết có `apt autoremove` hay không.
6. ⏳ **Build lại cùng version kernel thì apt không thấy** — `linux-ochna` mang đúng version kernel; đổi config mà giữ version upstream thì cần tăng revision `-Nochna`.
7. ⏳ **Image console-only không có `ochna-update`** — chỉ image có desktop cài gói này.
8. ⏳ **Xuất bản kho bằng tay** — kernel build theo lịch chỉ lên Releases; máy chỉ nhận khi chạy workflow `apt`.
9. ⏳ **`base/vm-test.sh` chạy `apt upgrade` từ kho thật** — image đang thử bị nâng lên bản mới nhất của kho trước các kiểm khác; thử bản N phải tính tới điều này.
10. ⏳ **Âm thanh Bluetooth** — wireplumber báo thiếu BlueZ SPA plugin (gói `libspa-0.2-bluetooth`), tai nghe Bluetooth chưa phát được âm thanh.
11. ⏳ **Driver NVIDIA trên P50** — đang chạy `nouveau` (Quadro M2000M, GM107); `snd_hda_intel` của GPU rời lỗi -22; Ubuntu đề xuất `nvidia-driver-580`.
12. ⏳ **Lỗi nhỏ của desktop trên máy thật** — `xrdb` không có (`x11-xserver-utils`), greeter không tạo được watcher `CosmicTk`/`CosmicTheme`, `cosmic-workspaces` thiếu cấu hình `workspaces`.
13. ⏳ **Dọn mục Windows còn sót** — mục "Windows Boot Manager" trong firmware và GRUB của Ubuntu trỏ vào `sdb` đã xoá (`efibootmgr`, `update-grub`).


## Snapshot

- 2026-11-27: repo công khai đã push khung (`CLAUDE.md`, `HANDOFF.md`, `.gitignore`, `docs/SPEC.md`, `kernel/README.md`, `logs/`).
- 2026-11-27: có `docs/PLAN.md`, `kernel/build.sh`, `kernel/config/`, `kernel/series`, `kernel/status`, `.github/workflows/kernel.yml`; chưa build lần nào.
