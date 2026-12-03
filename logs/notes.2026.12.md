# Ghi chú tháng 2026.12

- 2026-12-02 OCHNA-A003 (`docs/backlogs.md`, `apps/inbox/20261202-234746-gaos-y-tuong-bo-go-tieng-viet-native-cho-p50-va-ochnaos.md`): anh nghiêng về bộ gõ tiếng Việt native cho P50 và OchnaOS vì Lotus ở chế độ `Preedit` vẫn thỉnh thoảng mất chữ. Số đo từ gaos (`wiki/vietnamese-input-method-linux-character-loss.md`): 2026-11-24, Chrome 158, Lotus 7.0.1, ô `textarea` thuần gõ đúng còn editor JavaScript mất chữ, do cuộc đua giữa Backspace giả lập qua uinput và chữ qua `text-input`; `Preedit` gõ đúng cả câu ở cùng ô. 2026-12-02: với `Preedit` vẫn thỉnh thoảng mất chữ, chưa ghi app nào và mẫu nào. Chưa thử `Surrounding Text`. Gaos chưa khảo sát bộ gõ mã nguồn mở nào ngoài Lotus; luật `GAOS-RUL-001` item 29 yêu cầu so ý tưởng với mã nguồn mở trước khi thiết kế. Cùng ngày anh nêu thêm `ochna-key` (fork Lotus, OCHNA-A004) và `ochna-text` (fork VS Code, OCHNA-A002).

- 2026-12-02 OCHNA-A001 (`docs/backlogs.md`, `apps/inbox/20261202-133700-gaos-y-tuong-ochna-code-editor-rust-native-tren-ochnaos.md`): ý tưởng `ochna-code` do anh chốt 2026-12-02. Nhận định của gaos, chưa kiểm trên desktop thật: libcosmic (gaos nhớ là xây trên iced) cho cùng theme và nút cửa sổ với ochna-aero, không tự vẽ GUI và không dùng Qt; Telex là rủi ro số một vì chưa biết text widget của libcosmic xử lý IME tiếng Việt tốt đến đâu, cổng 15 trong HANDOFF là điều kiện cần.

- 2026-12-02 (`docs/backlogs.md`, `CLAUDE.md` luật 5, `HANDOFF.md`): anh chốt ý tưởng và lỗi của các thứ xây trên OchnaOS ghi vào `docs/backlogs.md`, mã `OCHNA-A<NNN>`; mã `OCHNA-B` đã dùng cho nền nên ý tưởng lấy tiền tố `A`. Mục icebox 18 và 19 của HANDOFF được thay bằng một dòng trỏ tới file này.

- 2026-12-02 OCHNA-A001, OCHNA-A002, OCHNA-A003 (`docs/backlogs.md`, `HANDOFF.md`): anh định nghĩa lại ba mục. A001 ochna-code là bản fork của VS Code viết lại bằng Rust. A002 ochna-text là trình soạn thảo văn bản thông thường như bản mặc định của Ubuntu. A003 ochna-key là bộ gõ, lấy ý tưởng từ Lotus hoặc fork Lotus rồi build lại bằng Rust nếu được. Các đoạn ghi chú ở trên nhắc `ochna-text` là fork VS Code và `ochna-key` là A004: đã gộp, mục A004 bỏ, bộ gõ native cũ nay nằm trong A003 ochna-key.

- 2026-12-03 OCHNA-B9 (`base/rootfs/etc/locale.conf`, `base/vm-test.sh`): BUG: greetd, sudo báo `pam_env ... Unable to open env file: /etc/default/locale` mỗi lần boot dù image có file đó (ghi chú 2026-11 bác giả thuyết "file thiếu"). Trên P50, `/etc/default/locale` là symlink `-> ../locale.conf` tạo lúc boot đầu (2026-11-30 22:54) và `/etc/locale.conf` không có. Nguyên nhân: `/usr/lib/tmpfiles.d/debian.conf` của gói `systemd` có `L+ /etc/default/locale - - - - ../locale.conf`, `L+` xoá file thật rồi tạo symlink mỗi lần boot. FIX: đặt `LANG=C.UTF-8` ở `/etc/locale.conf` trong overlay, bỏ file ở `/etc/default/locale`; `vm-test.sh` thêm kiểm `/etc/default/locale` có dòng `LANG=`. WHY: theo đúng chỗ systemd của Ubuntu 26.04 coi là nguồn; giữ `C.UTF-8` vì image không có gói `locales`, đó là locale duy nhất có sẵn (`/usr/lib/locale/C.utf8`). Kiểm: `systemd-tmpfiles --root` trên thư mục giả, chỉ có `/etc/default/locale` thì ra symlink treo, có `/etc/locale.conf` thì đọc ra `LANG=C.UTF-8`. Chưa kiểm: image dựng lại và `vm-test.sh` trên CI; cosmic có thể vẫn báo "Unable to parse your locale" với `C` (cần `en_US.UTF-8` và gói `locales`, chưa làm). Máy P50 đã cài không nhận overlay của image, phải tạo `/etc/locale.conf` tay.

- 2026-12-03 Giai đoạn 6 (`docs/SPEC.md` vòng 2): số đo nền từ `IMG_0025.MOV` (P50, gói ochna25, dải ảnh 2 khung/giây, sai số khoảng 0.5 giây): Enter lúc 11.9 s; chỉ còn logo tới khoảng 13.3 s; log chữ của kernel và systemd khoảng 13.5 tới 18.4 s; màn đen khoảng 18.5 tới 22.3 s; greeter hiện khoảng 22.5 s. Từ Enter tới greeter khoảng 10.6 s. Journal lần boot 10:01 cùng buổi: greeter chạy lúc 10:01:22, 6 giây sau dòng đầu của journal.

- 2026-12-03 Giai đoạn 6 vòng 2 (`docs/SPEC.md`): đo lại `IMG_0025.MOV` ở 4 khung/giây (sai số khoảng 0.25 giây) và đối chiếu journal lần boot 10:01 (`journalctl -o short-monotonic`, đọc từ Ubuntu bằng mount chỉ đọc). Số nền từ Enter tới greeter là 11.35 giây, không phải 10.6 giây (bản đo 2 khung/giây lấy nhầm khung xám là greeter). Mốc clip: Enter 11.9 s; chỉ logo tới 13.4 s; log chữ 13.5 tới 18.6 s; đen 18.75 tới 19.9 s; log chữ lại khoảng 20.0 s; đen 20.25 tới 22.0 s; xám 22.25 tới 22.75 s; hình nền 23.0 s; khung đăng nhập 23.25 s. Mốc journal (giây từ lúc kernel đếm): kernel 4.0; fbcon trên `simpledrm` 4.13; console chuyển sang thiết bị giả 5.79 (simpledrm nhường cho i915); fbcon trên `i915drmfb` 7.35; `cosmic-greeter.service` chạy 7.43; `cosmic-comp` dòng đầu 8.07 ("Unable to become drm master"); greeter có surface 10.32. Lệch clip trừ journal khoảng 12.8 giây, khớp ba mốc (đen 1 bắt đầu, log trở lại, đen 2 bắt đầu). Kết luận: đen 1 (khoảng 1.3 giây) là kernel đổi từ simpledrm sang i915; đen 2 (khoảng 1.9 giây) cộng xám (0.5 giây) là từ lúc greetd mở phiên greeter tới khi cosmic-comp vẽ khung đầu. Hệ quả cho thiết kế màn chờ Rust: phải sống qua lúc thiết bị DRM đổi từ simpledrm sang i915, và giữ hình tới khi cosmic-comp có khung đầu; phần sau có thể cần sửa cosmic-comp hoặc cách greetd khởi động (chưa kiểm).

- 2026-12-03 Giai đoạn 6 vòng 2 (`docs/PLAN.md`): so ý tưởng màn chờ với mã nguồn mở (Plymouth, GDM, psplash, Fairing, QuompaCC, smithay, cosmic-comp, systemd, kernel v6.18), báo cáo của subagent đọc nguồn 2026-12-03, nguyên văn bên dưới. Gaos tự kiểm lại bốn điểm dùng trong PLAN: `greetd.service` và `cosmic-greeter.service` trên P50 có `After=... plymouth-quit-wait.service`; `DRM_IOCTL_MODE_CLOSEFB` có trong `drm.h` (header Ubuntu 26.04); `busctl introspect` cho `Manager.Progress` kiểu `d`, cờ thay đổi `-`; cosmic-comp `8b8d2547` `src/backend/kms/device.rs:705` gọi `DrmDevice::new(fd.clone(), false)`, smithay `57e69728` `src/backend/drm/device/mod.rs:175` ghi việc này tránh nháy màn hình đang bật.

### So sánh màn chờ mã nguồn mở (2026-12-03)

Ngày đọc mọi nguồn: 2026-12-03. **[đọc]** = đã đọc nguồn (số `S#` ở cuối, kèm dòng); **[chưa kiểm]** = suy luận hoặc chưa xem nguồn gốc.

#### 1. Đổi thiết bị DRM simpledrm sang i915 mà không đen

- **Plymouth tránh bước chuyển chứ không nối qua nó.** simpledrm bị bỏ qua tới khi hết `DeviceTimeout` (mặc định 8 s), trừ khi `UseSimpledrm` hay `plymouth.use-simpledrm` từ 1 trở lên [đọc S2 L344-360, L383-388; S3 policy.c L83-92, defaults]. Dùng simpledrm mà firmware để 640x480, 800x600, 1024x768 thì cũng bỏ [đọc S1 L1527-1550]. Nghe udev trên `drm` và `graphics` [đọc S2 L48-49, L681-690]; i915 xuất hiện thì gỡ renderer simpledrm trước, vì remove có thể tới sau add [đọc S2 L1088-1098]. Comment của Plymouth thừa nhận "the screen goes black while the native GPU driver loads" [đọc S3 settings.c L190-203].
- **Kernel v6.18:** simpledrm chép vùng hỏng vào chính bộ nhớ framebuffer firmware; khi plane bị tắt thì xoá đen, nhưng chỉ khi `drm_dev_enter` thành công [đọc S11 drm_sysfb_modeset.c L236-300]. i915 dựng lại fb của BIOS làm plane ban đầu, "can even allow for smooth boot transitions if the BIOS fb is large enough"; dựng không được thì tắt primary plane [đọc S11 intel_plane_initial.c L336-347, L403-430]. Ảnh vẽ qua simpledrm có sống qua lúc i915 nhận máy trên P50 không: [chưa kiểm, cần thử trên máy].
- **fbcon:** deferred takeover giữ nguyên nội dung firmware tới khi có chữ in ra console [đọc S11 fbcon.rst mục 6].
- **psplash** chỉ dùng fbdev `/dev/fb0` [đọc S10 psplash-fb.c L139-159]; **QuompaCC** mặc định `/dev/dri/card0`, không nói hotplug [đọc S16 L102].
- **Fairing (Rust, pre-release):** `ENODEV` coi là mất thiết bị, mỗi khung thử mở lại; comment ghi "the last frame stays on screen" trong khoảng trống [đọc S15 drm.rs L20-24, presenter.rs L18-24]. Không khớp với 1.3 s đen đo trên P50 (phép đo đó không chạy Fairing).

#### 2. Trao màn hình cho compositor mà không đen

- **Plymouth `deactivate`:** `drmDropMaster` mà không huỷ buffer [đọc S1 L1095-1100; S4 control.c L145-230]. `quit --retain-splash` chỉ bỏ bước ẩn splash và nhả VT [đọc S4 control.c L88-105, L170-190; S6 plymouth.c L1073]. Đóng thiết bị vẫn tới `drmModeRmFB` [đọc S1 L280-288, L1177], không có CLOSEFB. Lúc tắt máy, helper `plymouthd-fd-escrow` kế thừa fd và ngủ tới khi mất điện [đọc S4 runtime.c L97-135]. Suy ra: lúc boot, ảnh chỉ còn nếu bên kế tiếp đã đặt fb lên trước khi plymouthd đóng fd [chưa kiểm].
- **GDM điều phối thời điểm:** `plymouth deactivate` lúc khởi động; tới `GDM_DISPLAY_MANAGED` thì `plymouth quit --retain-splash`; lỗi thì `plymouth quit`; lưới an toàn 20 s [đọc S8 gdm-manager.c L67, L175-213, L799-811, L1497-1513, L2437-2441]. `gdm.service` có `Conflicts` với `plymouth-quit.service` và `OnFailure=plymouth-quit.service` [đọc S8].
- **greetd và cosmic-greeter ngược lại:** `After=plymouth-quit-wait.service` [đọc S13, S14], chờ splash thoát hẳn rồi mới chạy greeter.
- **Kernel:** `DRM_IOCTL_MODE_CLOSEFB` đóng fb mà không tắt plane, "useful to implement flicker-free transitions between two processes"; có ở v6.8 và v6.18, không có ở v6.7 [đọc S11 drm.h v6.18 L1314-1331]. Không dùng nó thì đóng fd là fb đang hiện bị gỡ [đọc S11 drm_framebuffer.c L780-820].
- **Smithay:** `DrmDevice::new(fd, disable_connectors=false)` bỏ bước reset, "prevent flickering of already turned on connectors (assuming you won't change the resolution)" [đọc S12 mod.rs L171-181, atomic.rs L143-156]; cosmic-comp truyền `false` [đọc S13 device.rs L705]. Commit đầu của cosmic-comp có đổi mode không: [chưa kiểm]. Tìm issue "flicker boot", "fastboot", "preserve framebuffer" ở hai repo: 0 kết quả.
- **Log "Unable to become drm master"** là warn khi `SET_MASTER` lỗi [đọc S12 fd.rs L75-87]; issue #2167 (còn mở) cho là `EACCES` vô hại vì fd từ logind đã là master, theo nhận định của người báo [đọc S12].
- **Fairing:** greetd khởi động thì dừng splash; splash trả CRTC về thứ hiện trước đó, nhả master, nhưng trước đó đổi palette console sang màu nền splash [đọc S15 drm.rs L22-24, L470-490; greeter.rs L5-20; module.nix].
- **QuompaCC:** `handover` qua socket: ngừng vẽ, nhả master, giữ khung cuối, timeout 15 s [đọc S16 L29-62].

#### 3. Thanh tiến độ từ tiến độ boot thật

- **systemd gửi tên unit cho Plymouth** qua socket abstract `\0/org/freedesktop/plymouthd`, với loại unit có `notify_plymouth` (service, mount) [đọc S9 manager.c L3811-3840, plymouth-util.c L41-43].
- **Plymouth ước lượng theo thời gian:** lúc quit lưu mỗi thông điệp kèm tỉ lệ thời điểm trên tổng [đọc S5 L210-232]; boot sau gặp lại thông điệp cũ thì chỉnh hệ số tốc độ [đọc S5 L301-320]; mặc định 60 s [đọc S5 L49-50]; chỉ lưu khi hệ thống đã khởi tạo xong [đọc S4 control.c L273-279].
- **`Manager.Progress`** bằng `1 - jobs/n_installed_jobs`, thành 1.0 khi xong [đọc S9 manager.c L879-885]; tài liệu: "based on the number of executed and queued jobs", `EmitsChangedSignal("false")` nên phải poll [đọc S9 sd1.xml L443, L1984-1987]. Mẫu số tăng khi có job mới nên thanh có thể lùi [chưa kiểm]. initramfs-tools không chạy systemd trong initrd nên giai đoạn đó không có giá trị này [chưa kiểm trên máy].
- **psplash:** mỗi 1 s đọc `Progress` qua `unix:path=/run/systemd/private` (không cần dbus-daemon), ghi `PROGRESS n` vào FIFO; FIFO nhận `MSG`, `PROGRESS`, `QUIT` [đọc S10 psplash-systemd.c L20, L41-73, L100; psplash.c L108-130].
- **Fairing (cần systemd trong initrd):** initrd ước lượng theo thời gian, map vào 30 % đầu; sau switch-root `0.30 + 0.70 × Progress`; chỉ tăng; 100 % khi trao cho greetd; nghe `JobRemoved`, `NFailedUnits` để bắt unit lỗi [đọc S15 progress.rs L5-16, dbus.rs L5-29, README].

#### 4. Esc sang log chữ và rơi về chữ khi splash hỏng

- **Plymouth:** Esc bật tắt details [đọc S6 input.c L67-93, display.c L310-326]. Dự phòng: theme cấu hình, mặc định distro, `default.plymouth`, theme `text`, rồi built-in [đọc S6 display.c L225-255]. Đã deactivate mà X không lên thì in details rồi thoát [đọc S4 control.c L286-292].
- **psplash:** không có Esc [đọc S10 psplash.c L230-289].
- **Fairing:** Esc bật overlay journal vẽ trong splash; đọc evdev không grab nên chuyển VT và SysRq vẫn chạy [đọc S15 keys.rs L5-16, L27-69]; "fail open", mọi lần chờ có timeout [đọc S15 README].

#### Bảng

| Dự án | 1. simpledrm → i915 | 2. Trao cho compositor | 3. Tiến độ | 4. Esc / chữ |
|---|---|---|---|---|
| Plymouth (+GDM) | Né: chờ driver thật, udev | deactivate rồi quit --retain-splash do GDM gọi, timeout 20 s | Thời gian + cache | Có, nhiều tầng |
| psplash | Chỉ fbdev | QUIT qua FIFO | `Progress` mỗi 1 s | Không |
| Fairing | Mở lại khi ENODEV | Trả CRTC, palette console | Lai, chỉ tăng | Overlay journal |
| QuompaCC | card0 cố định | handover, giữ khung cuối | Không | Không nói |
| Smithay / cosmic-comp | n/a | Không reset connector | n/a | n/a |

#### Ý tưởng nên mượn

1. Giữ fd simpledrm mở tới khi udev báo remove; tìm thẻ i915 qua udev, không cố định `card0`.
2. Đo trên P50 xem ảnh qua simpledrm có sống qua plane ban đầu của i915; nếu có, vẽ lại đúng ảnh đó ở khung đầu trên i915.
3. Tách deactivate khỏi quit như Plymouth: nhả master, giữ fd và fb trước khi greeter chạy; thoát khi compositor có khung đầu hoặc hết timeout; gọi CLOSEFB trước khi thoát [chưa kiểm].
4. Đổi palette console sang màu nền splash (Fairing) làm lưới an toàn.
5. Tiến độ lai: cache thời gian boot trước, rồi poll `Progress` qua `/run/systemd/private`, kẹp chỉ tăng. Esc đọc evdev không grab; mọi lần chờ có timeout.

#### Rủi ro đã biết

1. Dưới greetd chưa thấy cơ chế nào báo cho splash khung đầu của compositor; poll `FB_ID` của plane bằng ioctl đọc có thể thay [chưa kiểm].
2. Fb đóng bằng CLOSEFB mà còn trên plane thì master kế tiếp đọc lại được [đọc S11].
3. Đóng fd simpledrm sớm có thể xoá đen [chưa kiểm].
4. Splash giữ master thì logind hoặc compositor có thể không lấy được [chưa kiểm].
5. Giả làm socket Plymouth để nhận tên unit thì `systemd-ask-password-plymouth` cũng gửi câu hỏi mật khẩu sang splash [chưa kiểm].

#### Nguồn (đọc 2026-12-03)

- S1-S6 Plymouth `main` @ `b79b1786`: https://gitlab.freedesktop.org/plymouth/plymouth (S1 drm `plugin.c`, S2 `ply-device-manager.c`, S3 settings/policy/defaults, S4 control/runtime/fd-escrow, S5 `ply-progress.c`, S6 display/input/`plymouth.c`).
- S8 GDM `main` @ `0dd5f8dc`: https://gitlab.gnome.org/GNOME/gdm (`daemon/gdm-manager.c`, `data/gdm.service.in`).
- S9 systemd `main` @ `2a622db7`: https://github.com/systemd/systemd
- S10 psplash @ `53ae74a3`: https://git.yoctoproject.org/psplash/
- S11 Linux v6.18: https://github.com/torvalds/linux/tree/v6.18
- S12 Smithay `master` @ `57e69728`: https://github.com/Smithay/smithay , issue #2167.
- S13 cosmic-comp @ `8b8d2547` https://github.com/pop-os/cosmic-comp ; cosmic-greeter @ `28c79aab`.
- S14 greetd: https://git.sr.ht/~kennylevinsen/greetd/blob/master/greetd.service
- S15 Fairing @ `f689c542`: https://github.com/Spacecraft-Software/Fairing
- S16 QuompaCC/bootsplash @ `fa624da2`: https://codeberg.org/QuompaCC/bootsplash

Không đọc được hoặc chỉ lướt: thư Ray Strode trên lore.kernel.org (403, chặn bot); README `OyabunAB/prius` (lỗi giải mã); RFC kernel "drm: client: add splash client" v3 (https://lkml.iu.edu/2605.1/03434.html , chỉ qua bản tóm tắt WebFetch, chưa rõ đã merge); README plymouth-slint và EasySplash (không nói tới 4 bài toán).

- 2026-12-03 Giai đoạn 6 vòng 2 bước 1 (`docs/PLAN.md`): phép thử phím E trên P50, clip `~/Downloads/IMG_0028.MOV` (1920x1080, 120 khung/giây, 19.08 giây), cmdline thêm `quiet loglevel=3 vt.global_cursor_default=0` (thấy trong khung menu lúc 1.0 s). Đo bằng độ sáng trung bình mỗi khung (ffmpeg `signalstats`, 20 khung/giây) cộng phát hiện đổi cảnh 40 khung/giây và xem khung ảnh, sai số khoảng 0.05 giây. Mốc clip: Enter 2.97 s (chuyển cảnh menu bắt đầu giữa 2.95 và 3.00); chỉ logo 3.4 tới 6.55 s; nền đen có một dòng `ochna-root: clean, 115494/31227904 files, 3746324/124895569 blocks` 6.55 tới 9.28 s; đen trơn 9.28 tới 10.38 s; nền đen có dòng fsck cùng hai dòng kernel `[5.110580]` (trống) và `[5.214471] Bluetooth: hci0: Reading supported features failed (-16)` 10.38 tới 13.43 s; xám 13.43 tới 14.28 s; hình nền 14.3 s; khung đăng nhập 14.45 s. Tính từ Enter (so với số nền `IMG_0025`): chỉ logo 3.6 s (nền 1.5 s); tối có chữ 2.7 s; đen 1 1.1 s (nền 1.15 s); tối có chữ 3.05 s; xám 0.85 s (nền 0.5 s); khung đăng nhập 11.5 s (nền 11.35 s, cùng mức trong sai số). Kết luận: (1) `quiet` giữ khung logo của menu nằm yên qua lúc kernel chạy, tới khi dòng fsck làm fbcon trì hoãn chiếm màn; dòng này do initramfs-tools in (hàm `checkfs` trong `/usr/share/initramfs-tools/scripts/functions` chạy `logsave -a -s ... fsck` ra console, kiểm trên Ubuntu 26.04 của P50), userspace nên `loglevel` không lọc, và in trước khi đổi root, nên màn chờ chạy từ root (bước 2) bật lên sau dòng này: lần thử bước 2 sẽ thấy logo, chữ, rồi logo; tiêu chí 1, 2 chỉ chấm từ bước 3 (`init-top`); (2) đen 1 còn nguyên khoảng 1.1 s, `quiet` không ảnh hưởng; (3) đen trơn 2 không còn, thay bằng 3.05 giây màn tối có chữ cũ rồi 0.85 giây xám, tức khoảng từ lúc đổi driver tới khung đầu của cosmic-comp vẫn phải che; (4) tổng thời gian không đổi, `quiet` chỉ đổi thứ hiện trên màn. Dòng Bluetooth mức `KERN_ERR` vẫn hiện dù `loglevel=3`: giả thuyết là `/etc/sysctl.d/10-console-messages.conf` của procps đặt lại `kernel.printk = 4 4 1 7` lúc systemd-sysctl chạy (chưa kiểm trên image). Hệ quả cho bước 2: làm đủ cả ba phần (giữ hình trên simpledrm, vẽ lại trên i915, giữ khung tới khi cosmic-comp vẽ), và màn chờ phải đặt VT ở chế độ đồ hoạ để dòng fsck và log kernel không vẽ đè.

- 2026-12-03 Giai đoạn 6 vòng 2 bước 2, lát 1 (`tools/ochna-splash/`, `OCHNA-D6`): màn chờ Rust (crate `drm` 0.15.0, `libc`, `resvg` lúc build) vẽ khung cuối của menu (nền `--page-bg` và logo 192 điểm giữa màn, cùng phép tính số nguyên với `tools/ochna-boot/src/gfx.rs`) lên mọi card có connector đang nối, nhả quyền master nhưng giữ fd và framebuffer, vẽ lại trên card mới khi `simpledrm` bị gỡ, và khi CRTC hiện framebuffer khác thì đóng bằng `DRM_IOCTL_MODE_CLOSEFB` (`0xc00864d0`, tính từ `linux/drm.h` của Ubuntu 26.04) rồi thoát. Thử trong QEMU (image console `out/ochna-base.qcow2`, virtio-vga, `tools/ochna-splash/vm-test.sh`): máy ảo có cùng chuỗi như P50 (`simpledrm` dựng sẵn 3.7 s, `virtio_gpu` là module nạp lúc coldplug sau khi đổi root, không có trong initramfs). Lần chạy cuối: vẽ trên card0 khoảng 4.1 s, card0 gỡ 5.39 s, vẽ lại trên card1 5.52 s, getty reset tty1 nên fbcon lấy CRTC 6.32 s, màn chờ nhường và thoát 6.34 s, ExecStopPost không đổi VT. Ảnh chụp 0.25 giây một khung: sáng liên tục từ lúc vẽ tới lúc nhường; debugfs lúc chạy cho `fb=42 allocated by = ochna-splash`. Giới hạn: QEMU giữ ảnh bộ nhớ VGA cho tới khi virtio đặt scanout, nên không trả lời được đen 1 của i915; P50 phải thử thật.
- 2026-12-03 `OCHNA-D6` lỗi gặp khi thử lát 1, ghi theo luật 10. (1) BUG: tiến trình chết im lặng lúc getty@tty1 khởi động. Nguyên nhân: mở `/dev/tty1` không có `O_NOCTTY` nên tty1 thành terminal điều khiển, `vhangup()` của getty gửi SIGHUP. FIX: mở tty bằng `O_NOCTTY`, bỏ qua SIGHUP, giữ số VT thay vì fd (fd mở trước vhangup trả EIO). WHY: số VT mở lại được bất cứ lúc nào, kể cả trong panic hook. (2) BUG: `card1` hiện ra trước khi `virtio_gpu` khởi tạo xong, ioctl đầu trả ENOENT, card bị bỏ qua vĩnh viễn. FIX: card lỗi thử lại mỗi vòng 20 ms, chỉ ghi log khi lỗi đổi. (3) BUG: sau khi nhường, vòng lặp mở lại card và vẽ đè dấu nhắc đăng nhập. FIX: card đã nhường vào tập `handed`, không vẽ lại. (4) `get_crtc` trả ENODEV khi `simpledrm` bị gỡ trước khi node biến mất: coi như thiết bị đã gỡ. (5) ExecStopPost `--restore-vt` bỏ qua khi `SERVICE_RESULT=success`, vì sau khi nhường VT thuộc về compositor, đặt chế độ chữ sẽ làm hỏng màn hình của nó.
