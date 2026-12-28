# Backlog: ý tưởng và lỗi xây trên OchnaOS

Mỗi mục có mã `OCHNA-A<NNN>` (A: ứng dụng và ý tưởng xây trên OchnaOS). Mã không đổi và không tái dùng. Thêm mục mới ở cuối.

Trạng thái: `ý tưởng`, `đã chọn`, `đang làm`, `xong`, `bỏ`. Mục chuyển sang `đang làm` thì có SPEC trong `docs/SPEC.md` và một việc trong `HANDOFF.md`. Số đo và lý do ghi ở `logs/notes.<YYYY.MM>.md`, tin gốc ở `apps/inbox/`.

Lỗi của chính OchnaOS (kernel, nền, desktop, cập nhật) giữ trong `HANDOFF.md` với mã `OCHNA-K`, `OCHNA-B`, `OCHNA-D`, `OCHNA-U`.

### OCHNA-A001: ochna-code

- Loại: ý tưởng. Trạng thái: ý tưởng.
- Bản fork của VS Code, viết lại bằng Rust, chạy native trên OchnaOS.
- Làm sau khi OchnaOS hoàn chỉnh; dùng riêng trước.
- Chưa rõ: viết lại toàn bộ hay thay dần từng phần của VS Code bằng Rust.
- Rủi ro số một: gõ Telex trong ô nhập (xem OCHNA-A003).
- Nguồn: `apps/inbox/20261202-133700-gaos-y-tuong-ochna-code-editor-rust-native-tren-ochnaos.md`.

### OCHNA-A002: ochna-text

- Loại: ý tưởng. Trạng thái: ý tưởng.
- Trình soạn thảo văn bản thông thường, giống trình soạn thảo mặc định của Ubuntu đang dùng trên P50.
- Mã mới viết bằng Rust (`CLAUDE.md` luật 11).

### OCHNA-A003: ochna-key

- Loại: ý tưởng. Trạng thái: ý tưởng.
- Bộ gõ tiếng Việt của OchnaOS, thay Lotus (fcitx5-lotus) trên P50 và OchnaOS.
- Lấy ý tưởng từ Lotus hoặc fork Lotus, rồi build lại bằng Rust nếu được. Chưa kiểm khả thi.
- Chưa rõ: engine riêng cắm vào fcitx5 hoặc IBus, hay gắn vào libcosmic.
- Trước khi thiết kế phải so với bộ gõ mã nguồn mở.
- Liên quan HANDOFF mục 15 (cổng "Telex chạy dưới COSMIC").
- Số đo: `logs/notes.2026.12.md`.
- Nguồn: `apps/inbox/20261202-234746-gaos-y-tuong-bo-go-tieng-viet-native-cho-p50-va-ochnaos.md`.

### OCHNA-A004: chạy ochna-proxy trên OchnaOS

- Loại: việc. Trạng thái: tạm hoãn (anh quyết 2026-12-11: macOS và điện thoại không còn dùng proxy; tính lại sau khi chuyển OchnaOS sang NVMe).
- Chạy `sni-split-proxy` của `34-ochna-proxy` trên OchnaOS giống bản đang chạy trên Ubuntu P50: user service `sni-split-proxy` nghe `0.0.0.0:8899`, chỉ nhận loopback và Tailscale (cách cài ở `34-ochna-proxy/README.md`, mục "Run on the P50").
- Trên OchnaOS hiện thiếu (kiểm 2026-12-03 từ Ubuntu, đọc dpkg của `sdb2`): `tailscale`, Go (không cần nếu chép file chạy đã build), `~/.local/bin/sni-split-proxy`, linger của user `gino` (`sudo loginctl enable-linger gino`).
- Điểm cần quyết: P50 khởi động kép nên OchnaOS là một máy Tailscale riêng với IP khác bản Ubuntu; máy khách (macOS, Android, iOS) đang trỏ vào IP Tailscale của Ubuntu sẽ không qua proxy khi P50 chạy OchnaOS, trừ khi đổi cách trỏ.
- Liên quan HANDOFF mục 15 (chuyển chỗ làm việc hằng ngày sang OchnaOS).

### OCHNA-A005: đồng hồ trên OchnaOS hiện giờ UTC

- Loại: lỗi nhỏ. Trạng thái: xong. P50 set by hand 2026-12-08; the installer asks for the time zone since 2026-12-11, and the published `ochna-install` 0.1.0+ochna35 has it.
- Ảnh anh chụp lúc 09:33 giờ máy cho thấy thanh trên của OchnaOS ghi `2:33 AM`, lệch đúng 7 giờ: múi giờ đang là UTC. Màn đăng nhập cũng hiện giờ UTC (clip #80, #81).
- Chỉnh tay trên máy đã cài: `sudo timedatectl set-timezone Asia/Ho_Chi_Minh` (đã chạy được trên P50).
- Việc cần quyết khi làm: trình cài `ochna-install` có hỏi múi giờ hay đặt mặc định không (chưa kiểm hiện nó làm gì).
- 2026-12-11: phần trình cài đã làm (`--timezone` hoặc hỏi lúc cài, để trống giữ UTC), `base/install-test.sh` trên máy ảo 24 PASS (`build/a005-install-test.log`). Chưa phát hành; để trống giữ UTC là giả định, anh đổi được.

### OCHNA-A006: bỏ hẳn Ubuntu trên P50

- Loại: việc về sau. Trạng thái: chưa làm (anh hỏi 2026-12-08); chỉ làm sau khi SPEC giai đoạn 7 đạt và đã dùng OchnaOS ổn một thời gian.
- Đã kiểm 2026-12-08: `ochna-install` chỉ cài lên NGUYÊN MỘT Ổ (`tools/ochna-install/src/main.rs`: `wipefs -a`, root nở tới cuối ổ), nên cài đè lên NVMe sẽ xoá cả `p4` chứa dữ liệu. Muốn đưa OchnaOS lên NVMe thì cần chế độ cài giữ `p4` (chưa có) hoặc sao lưu đủ rồi khôi phục. `/home` đang dùng khoảng 577 GB (`~/vm` 258 GB, `Desktop` 139 GB, `~/vms` 71 GB, `.cache` 54 GB, `.local` 33 GB), lớn hơn ổ SATA 477 GB; chỗ trống ổ HDD chưa kiểm.
- Bố cục đĩa (đọc 2026-12-08 từ Ubuntu): NVMe 1 TB có `p1` ESP của Ubuntu 1 GB, `p2` `/` 111.8 GB, `p3` `/tmp` 9.3 GB, `p4` `/home` 809 GB; OchnaOS ở SATA SSD 477 GB với ESP riêng (`sdb1`), nên xoá Ubuntu không đụng đường boot của OchnaOS.
- Thứ tự: giữ `p4` làm phân vùng dữ liệu; chuyển dịch vụ, khoá SSH, `~/.claude` và cấu hình cần giữ; sao lưu `p4` (ổ HDD 1.8 TB đang có); làm USB cứu hộ; rồi mới xoá `p1` tới `p3` và mục Ubuntu trong menu. Xoá phân vùng là việc không lấy lại được, anh duyệt riêng lúc đó.

### OCHNA-A007: os-release của OchnaOS vẫn ghi Ubuntu

- Loại: lỗi nhỏ. Trạng thái: xong 2026-12-13 (thấy 2026-12-08, `build/p50-run36-data.txt`: `system: Ubuntu 26.04.1 LTS, kernel 6.18.67-ochna`).
- Anh chọn 2026-12-13: chỉ đổi `PRETTY_NAME`, giữ `NAME=Ubuntu` và `ID=ubuntu`. Gói `ochna-release` (`packaging/release/`), phát hành và cài trên P50 (run 56). SPEC ở `docs/SPEC.md`.

### OCHNA-A008: thiết bị ghép qua applet Bluetooth của COSMIC có được đặt trusted không

- Loại: câu hỏi cần kiểm. Trạng thái: chưa kiểm (thấy 2026-12-10: L88 `Trusted: no` trước khi đặt tay).
- 2026-12-11 đọc mã: applet có đặt `Trusted` sau khi `pair()` hoặc `connect()` thành công (`bluetooth.rs:780`, `:795`); trang Bluetooth của Settings không bao giờ đặt (`subscriptions/bluetooth/src/device.rs:231-260`). L88 được ghép bằng đường nào thì chưa biết.

### OCHNA-A009: màn hình giật đen một cái khi thức

- Loại: lỗi nhỏ. Trạng thái: chờ làm; không chặn tiêu chí 3 giai đoạn 7. Manh mối và phép thử ở `docs/test-runs/run41b-vt-flash.txt`: vòng đổi VT của `nvidia-sleep.sh` đủ gây cú giật; chưa chứng minh bỏ nó thì hết.
- 2026-12-25, cause found on the P50 (journal 20:04:39 to 20:04:51, desktop run 50): `nvidia-sleep.sh` moves to console 63 before sleep and back after wake. At 20:04:40.099 the compositor loses the screen (`Page flip commit failed ... Permission denied`), 60 ms after `nvidia-suspend.service` starts and with the desktop at full brightness, so it is cut off. After the wake the console returns at 20:04:49.19 and the compositor sets the screen mode again at 20:04:51.03 (`Failed to destroy old mode property blob`). Run 41b had shown that the console move alone, without sleep, gives the same grey and black jump. Not known: which of the two steps gives which part of what the eye sees.
- Proposal: SPEC `OCHNA-A022`, fade to black before the console move and fade in after the wake.

### OCHNA-A010: âm thanh ở lại loa trong dù tai nghe Bluetooth đã nối

- Loại: hành vi. Anh chọn 2026-12-13: đầu ra mới nối luôn được dùng. Trạng thái: xong, phát hành trong `ochna-desktop 0.1.0+ochna35` và cài trên P50 (run 54, 2026-12-13).
- File: `packaging/desktop/files/usr/share/pipewire/pipewire-pulse.conf.d/50-ochna-switch-on-connect.conf` (`module-switch-on-connect`, chặn `hdmi` và `bluez_input`).- Thử trên P50 2026-12-13: đầu ra chọn tay là card USB, nối lại loa Bluetooth thì không có module sink mặc định vẫn là USB, có module thì sang loa; micro mặc định không đổi.
- Sau khi ngủ dậy (P50 2026-12-13): trước khi ngủ đầu ra chọn tay là card USB, sau khi thức là loa Bluetooth, micro giữ nguyên (`build/p50-run38-laptop.txt`, mục 15:02 và 15:03).
- Bản cài từ gói (P50 2026-12-13, sau khởi động lại): một module `switch-on-connect` đúng `blocklist`, sink mặc định là loa Bluetooth trước và sau khi nối.
- Chưa thử: giành quyền ngay sau đăng nhập khi lựa chọn đã lưu là thiết bị khác, cắm thiết bị âm thanh USB, tai nghe thứ hai. `packaging/desktop/vm-test.sh` không kiểm file này.
- Khởi động lại WirePlumber khi loa đang nối: mặc định về card USB cho tới khi nối lại loa; có và không có module đều vậy (thử trên P50 2026-12-13).

### OCHNA-A011: bố cục màn đăng nhập và màn khoá kiểu macOS, màu ochna-aero

- Loại: ý tưởng. Anh chọn mẫu A 2026-12-13. Trạng thái: đang làm.
- SPEC: `docs/SPEC.md` mục Giai đoạn 6 vòng 3b. Mẫu: `docs/mockups/greeter.py`.
- Mã: `desktop/patches/cosmic-greeter/0003-ochna-macos-login-layout.patch`.
- Tiến độ: SPEC duyệt (`e39bebe`); bản vá viết xong, build đạt và thử đăng nhập, màn khoá trong máy ảo đạt; chưa thử trên P50, chưa phát hành. PR nháp: `github.com/ginotrinh/33-ochna-os/pull/1`. Còn: tooltip đè dòng đầu của menu đang mở; gõ tên tay, Caps Lock, `login-test.sh`, `fallback-test.sh`, P50.
- Progress 2026-12-16: P50 run 57 (cosmic-greeter 1.11.0+ochna36) logged in, showed the wrong-password message and the lock screen took the password without a click; VM menus, avatar, `login-test.sh` and `fallback-test.sh` pass. Open: P50 photos for criteria 3 and 4, the remaining menu items, a P50 log that passes `anim-log-summary.py --check`, and release through `ochna-update` (criterion 6).

### OCHNA-A016: login fades to black, then the desktop fades in

- Type: idea. Status: in progress. Asked by the owner 2026-12-15 after run 57. SPEC: `docs/SPEC.md`, section OCHNA-A016.
- Also seen: `ochna-replay`, named in `/etc/ochna/transitions.conf`, is not installed on the P50.
- Progress 2026-12-16: code in `desktop/patches/cosmic-comp/0004-ochna-login-through-black.patch` (regenerated 515 lines) and `tools/ochna-splash/transitions.conf`; branch `ochna-a016-login-fade`. P50 run 59 (0.1+ochna35.2) passed the darkening, fade and bar; criteria 1, 2, 3, 4, 8 ticked, 5, 6, 7 open. Criterion 7 proposal in the SPEC, waiting for the owner.
- Progress 2026-12-17: criterion 7 still-picture fade in patch 0004 (673 lines), timing unchanged; VM release build and unit tests pass, `login-test.sh` PASS, session log `open: still picture rendered in 124.6 ms`. P50 run 60 sheet `docs/test-runs/run60-fade-still.txt`, package `tmp/deb-a016/cosmic-comp_0.1+ochna35.3_amd64.deb`. Criterion 7 stays open for P50 run 60.

### OCHNA-A012: CI kiểm lỗi cú pháp, lỗi vỡ và bảo mật cho mỗi PR

- Loại: ý tưởng. Anh nêu 2026-12-13. Trạng thái: xong 2026-12-25. SPEC: `docs/SPEC.md` mục OCHNA-A012. PR: `github.com/ginotrinh/33-ochna-os/pull/2` (đã merge), PR 3 (trạng thái kernel sang nhánh `kernel-status`, sau đó khoá `main`).
- Phác thảo chặn PR: `bash -n` mọi `.sh`; `py_compile` mọi `.py`; mọi bản vá `desktop/patches/` áp được lên commit đã ghim; quét bí mật.
- Phác thảo chỉ báo, chưa chặn: shellcheck, actionlint, `cargo audit` cho các `Cargo.lock` của repo.
- Biên dịch: chỉ thành phần có bản vá đổi.
- Trigger `pull_request`, quyền `contents: read`.

### OCHNA-A013: write repository content in English

- Loại: ý tưởng. Trạng thái: xong. `CLAUDE.md`, PR `github.com/ginotrinh/33-ochna-os/pull/5` (merged).

### OCHNA-A014: glass taskbar with three styles

- Type: idea. Status: in progress. SPEC: `docs/SPEC.md`, section OCHNA-A014. Mockup: `docs/mockups/taskbar.py`.
- Found and fixed 2026-12-15: a maximized window turns the bar opaque, and aero clear and white glass then asked for a gradient alpha above 1, which made tiny-skia panic. The panel's own panic message never reached the journal (only exit code 101); it showed after adding a panic hook that prints to stderr, in a throwaway build.
- 2026-12-16: desktop CI run 38 built the fix, packages in `tmp/deb-49835818499`; run 58 sheet updated (it was blocked for ochna37).

### OCHNA-A015: macOS-like cursor

- Type: idea. Status: in progress. SPEC: `docs/SPEC.md`, section OCHNA-A015.

### OCHNA-A017: glass menus, notifications and window frames

- Type: idea. Status: in progress, look B approved 2026-12-25. SPEC: `docs/SPEC.md`, section OCHNA-A017. Mockup: `docs/mockups/desktop-glass.py`.

### OCHNA-A018: glass rim on buttons, taskbar tiles and folders

- Type: idea. Status: in progress, approved 2026-12-25. Mockup: `docs/mockups/desktop-motion.html`.

### OCHNA-A019: motion of windows and workspaces

- Type: idea. Status: in progress, style 1 approved 2026-12-25. Mockup: `docs/mockups/desktop-motion.html`.

### OCHNA-A020: coloured noise beside the dock right after it appears

- Type: small fault. Status: idea, seen in the VM only (2026-12-25). In 3 of 3 tries the strip beside the dock shows vertical coloured lines about 3 s after the dock is switched on, with `cosmic-comp` and `cosmic-panel` of run 42 and of run 45 alike. Not known: whether it goes away by itself, whether a real graphics card shows it, and which program leaves the memory uncleared. A layout with one bar and no dock does not show it.
- To repeat: write `["Panel"]` and then `["Panel","Dock"]` to `~/.config/cosmic/com.system76.CosmicPanel/v1/entries`.

### OCHNA-A021: the power menu has words, and says why suspend is refused

- Type: usability. Status: built, waits for the owner on the P50 (seen by him in run 61, 2026-12-25: he did not find Suspend, then pressed it 12 times without any answer).
- Cause of the silence: a program held a block lock on sleep (`systemd-inhibit`, "keep P50 running"), logind answered `BlockedByInhibitorLock`, and the menu wrote that only to the journal.
- Change: `desktop/patches/cosmic-applets/0005-ochna-power-menu-words.patch`: Suspend, Restart and Shutdown under the icons; a refused suspend shows "Cannot suspend, blocked by <who>: <why>" in the menu. Seen in the VM with a real block lock. The words and icons use the text colour of the menu: the accent blue had 2.5:1 on the glass over a dark window (owner's screenshot, 2026-12-25), the menu text has 9.0:1 there.

### OCHNA-A024: Ctrl+Space does nothing after the screen was locked

- Type: bug, found by the owner on the P50 (run 66, 2026-12-26). Status: fixed, works on the P50 (0.1+ochna56, 2026-12-27: Vietnamese is back 0.2 s after an unlock, trace of fcitx5). In run 67 the owner had to wait 10 to 15 s after a sleep before Ctrl+Space worked. Run 68, ten sleeps: Vietnamese is back 0.2 s after the text field has the focus again, so the likely reason of the wait is that no text field had it.
- Cause: the password field of the lock screen tells the input method "password", and fcitx5 then keeps English and ignores Ctrl+Space. A program that enables text input without naming the type of its field (VS Code) leaves that word standing, because smithay passes a type on only when the client sets one. `text-input-v3` says that `enable` resets the type.
- Fix: `desktop/patches/smithay/0001-ochna-reset-content-type.patch`, put into cargo's checkout by `desktop/build.sh` before `cargo vendor`. Only for cosmic-comp: cosmic-panel locks another smithay commit, where the patch does not fit (full run 63 stopped there). smithay is the library of the compositor, so the fault is there for every COSMIC user; not reported upstream.
- Proof: VM 2026-12-26, VS Code, lock, unlock, Ctrl+Space twice (`tmp/a022/ime-code.sh`). Package 0.1+ochna55: `keyboard-us` three times, field type `100000007a` (password). With the fix: `unikey`, `keyboard-us`, `unikey`, field type `72`.
- Trap of the VM: its tree builds from `vendor/`, and cargo does not rebuild a vendored crate when a file in it changes. Patch `vendor/smithay` with its checksum, then `cargo clean -p smithay`.

### OCHNA-A025: the password field does not take keys when nothing was clicked since the login

- Type: small fault. Status: idea, seen in the VM only (2026-12-26), with 0.1+ochna55 and with the build after it. Log in, touch nothing, lock: the keys do not reach the field until it is clicked once. After one click on a window before the lock it does not happen. Twice it also happened when the only window had been closed before the lock, so the likely condition is: no window has the keyboard focus.

### OCHNA-A026: a selected desktop icon has two backgrounds

- Type: look, asked for by the owner (2026-12-26). Status: he chose one glass frame around icon and label (style 2, 2026-12-26); the mockup `docs/mockups/desktop-icon-select.py` was approved on 2026-12-27. SPEC: `docs/SPEC.md`, section OCHNA-A026. Code: `button_appearance` in `src/tab.rs` of cosmic-files.

### OCHNA-A027: the desktop stays without icons when its program is restarted

- Type: fault. Status: idea, seen in the VM (2026-12-27, `cosmic-files` with OCHNA-A026). After `cosmic-files-applet` ended, the session started it again, but no icon came back until the next login. Not known: whether the unpatched program does the same, which decides if it is ours. It matters after a crash and after an update without a login.

### OCHNA-A028: a screenshot has a file address other programs cannot read

- Type: bug in COSMIC, found while trying ShareX for Linux (2026-12-28). Status: fixed by `desktop/patches/xdg-desktop-portal-cosmic/0001-ochna-screenshot-file-uri.patch`, tried in the VM with the official ShareX 22.5.0.2231: package +ochna64 fails on every capture, +ochna65 saves full screen and region; `cosmic-screenshot` works in both modes. Not published yet.
- Cause: the portal builds `file:///` plus an absolute path, so the address is `file:////tmp/x.png`. .NET reads four slashes as a Windows share and looks for `/\\tmp\x.png`; ShareX shows "Could not find file" for every capture.
- Fix: the address comes from the `url` crate, which also escapes spaces and accents.

### OCHNA-A029: menus of Qt programs close at once

- Type: bug between COSMIC and Qt, found with Notepad Next (2026-12-28). Status: fixed by the order in `packaging/desktop/files/usr/lib/environment.d/90-ochna-fcitx5.conf`. Not published yet.
- Cause: `QT_IM_MODULES=wayland;fcitx;ibus` lets Qt talk to the input method over Wayland. COSMIC then ends the menu right after it opens (`popup_done` in the Wayland log, in 2 of 2 runs with `wayland` first and in 0 of 2 with `fcitx` first). Why COSMIC does that is not known.
- Fix: `fcitx` first, `wayland` second for programs that bring their own Qt and have no fcitx module.

### OCHNA-A030: COSMIC Files loses files

- Type: bug in COSMIC Files 1.11, found while building ochna-files (2026-12-28). Status: fixed by `desktop/patches/cosmic-files/0002-ochna-safe-file-operations.patch`, tested in the VM. Not published yet.
- What lost a file:
  1. overwriting removed the old file before the new one was copied, so a cancel, an error or a crash lost it;
  2. files with one name from several folders (search results), moved together, replaced one another without a question;
  3. a file moved onto itself through a link to its folder or a second mount was removed;
  4. a move to another disk removed the sources although the disk had failed to write the copies;
  5. a new name, a new file, an archive or a restored file replaced something that had appeared there a moment before.
- Fix: new content goes to a hidden file beside the target and is renamed over it when it is complete; every other rename and new file fails when the name is taken; the copies are flushed, and checked, before a source is removed.
- Tests: `src/operation/safety_tests.rs` in the patch, the same as in ochna-files. Nine of them fail on the unchanged program. On FAT32, a double mount and a failing disk: `packaging/disk-test.sh` of ochna-files.
