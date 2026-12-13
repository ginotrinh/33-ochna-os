# Giai đoạn 8: cấu hình mang từ OchnaOS (SSD SATA) sang bản cài trên NVMe

Danh sách cho SPEC giai đoạn 8 tiêu chí 3. Chụp từ máy ngày 2026-12-11, đọc không `sudo`; chụp lại ngay trước đêm cài bằng `apt-mark showmanual`, `snap list`, `systemctl --user list-unit-files`, `ls ~/.config`. Repo công khai: file này không có tên mạng, mật khẩu, khoá hay địa chỉ thiết bị.

Cách đưa sang chung: bản OchnaOS trên SSD SATA không bị trình cài đụng tới, nên sau khi boot NVMe lần đầu, gắn root của SSD SATA chỉ đọc (`sudo mount -o ro /dev/disk/by-id/<id ổ SATA>-part2 /mnt/sata`, dùng `by-id` vì hai root cùng nhãn `ochna-root`) và chép thẳng từ đó, bản mới nhất. Chép bằng `tar -C /mnt/sata/home/gino -cpf - <đường dẫn> | tar -C ~ -xpf -` để giữ quyền. Phần nằm ngoài thư mục nhà cần `sudo`.

## Gói và công cụ

- **Gói image chưa có:** `ochna-p50-nvidia`, `ochna-boot`, `git`, `gh`, `nodejs`, `firefox`, `nano`, `kbd`, `alsa-utils`, `qemu-system-x86`, `qemu-utils`, `ovmf`, `python3-pil`, `acl`, `pkexec`.
  - Đưa sang: `sudo apt-get install -y` đúng danh sách; `ochna-boot` và `ochna-p50-nvidia` lấy từ kho OchnaOS.
  - Kiểm: lưu `apt-mark showmanual` của hai bản ra hai file rồi `comm -23` (tên có ở SATA mà thiếu ở NVMe phải rỗng); `dpkg -s ochna-boot`.
- **Snap:** `chromium`, `firefox`, `cups`.
  - Đưa sang: `sudo snap install` từng cái.
  - Kiểm: `snap list`.
- **Claude Code:** `~/.local/bin/claude`.
  - Đưa sang: `~/.local/bin/claude` là symlink tuyệt đối tới `~/.local/share/claude/versions/<bản>`, nên chép cả `~/.local/share/claude` cùng symlink (đọc từ root SATA đang mount thì kiểm bằng `-L`, không dùng `-e`, vì đích của symlink trỏ vào root của máy đang chạy).
  - Kiểm: `claude --version` và mở một phiên ở gaos.
- **Gói chỉ có trên bản mới nhất của kho:** trình cài mới và `ochna-boot` có dòng Ubuntu có điều kiện chỉ tới máy qua kho apt, sau khi anh bảo push và CI build.
  - Kiểm: `apt-cache policy ochna-boot ochna-install` cho bản `+ochna<số run>` mới nhất.

## Hệ thống (cần `sudo`)

- **Mount dữ liệu:** hai dòng đánh dấu `ochna-data` trong `/etc/fstab` (gắn `p4` theo UUID, bind `Desktop/projects`).
  - Đưa sang: chép đúng hai dòng; `p4` giữ nguyên UUID nên dòng không đổi.
  - Kiểm: `findmnt Desktop/projects` và `ls ~/Desktop/projects` thấy repo.
- **Ngôn ngữ, bàn phím:** `/etc/locale.conf`, `/etc/default/keyboard`, `/etc/default/console-setup`, `/etc/ochna/transitions.conf`.
  - Đưa sang: chép file.
  - Kiểm: `localectl`, gõ thử bàn phím ở console.
- **Dòng lệnh kernel:** tham số `drm_kms_helper.fbdev_emulation=0` (và các tham số boot yên lặng).
  - Đưa sang: chép drop-in trong `/etc/kernel/cmdline.d/`, chạy `/usr/lib/ochna/esp-sync`.
  - Kiểm: `cat /proc/cmdline` sau reboot.
- **NVIDIA:** gói `ochna-p50-nvidia` kéo DKMS `nvidia/580.196.07`.
  - Đưa sang: cài gói, reboot.
  - Kiểm: `dkms status`, `modinfo nvidia`, `ochna-p50-nvidia-check`.
- **Wi-Fi:** file trong `/etc/netplan/` (chứa khoá mạng, không đưa vào git).
  - Đưa sang: chép bằng `sudo`, quyền `600`, chủ `root`, rồi `sudo netplan apply`.
  - Kiểm: `nmcli device status` kết nối được không cần nhập lại khoá.
- **Bluetooth đã ghép:** `/var/lib/bluetooth/` (2 thiết bị).
  - Đưa sang: dừng `bluetooth.service`, chép, khởi động lại.
  - Kiểm: `bluetoothctl devices Paired` thấy 2 thiết bị; một thiết bị phát được tiếng.
- **Người dùng:** `gino`, UID 1000, shell bash, nhóm `sudo audio video netdev render systemd-journal`.
  - Đưa sang: trình cài tạo tài khoản với cùng tên; thêm nhóm còn thiếu bằng `usermod -aG`.
  - Kiểm: `id gino`; file trong `p4` vẫn thuộc UID 1000.
- **SSH server:** cài sẵn, tắt. Giữ tắt.
  - Kiểm: `systemctl is-enabled ssh.socket ssh.service` là `disabled`; `ss -ltn` không có cổng 22.

## Thư mục nhà

- **Khoá và danh tính:** `~/.ssh` (khoá, `known_hosts`), `~/.gitconfig`, `~/.config/gh`. Token của `gh` nằm trong keyring nên không theo sang: chạy `gh auth login -h github.com -p ssh -w` và chọn Skip ở câu hỏi tải khoá lên.
  - Kiểm: `ssh -T` vào GitHub đúng tài khoản; `gh auth status`; `git config user.name`.
- **Claude:** `~/.claude`, `~/.claude.json`.
  - Kiểm: phiên Claude ở gaos có đủ hook, skill, memory, output style Gino.
- **Bộ gõ và giao diện:** `~/.config/environment.d`, `~/.config/fcitx5`, `~/.config/cosmic` (panel, dock, phím tắt, theme).
  - Kiểm: gõ tiếng Việt được ở một ứng dụng; panel và phím tắt giống bản SATA.
- **`.bashrc`:** không khác bản mặc định, không chép.

## Tự chạy của gaos

- **Autostart:** `gaos-reddit-chromium.desktop` (hồ sơ Chromium riêng ở `~/snap/chromium/common/reddit-profile`, giữ đăng nhập Reddit) và `org.fcitx.Fcitx5.desktop`.
  - Đưa sang: chép file `.desktop` và cả hồ sơ Chromium.
  - Kiểm: sau đăng nhập, Chromium mở ở cổng 9222 và còn đăng nhập Reddit.
- **User unit:** `gaos-portal.service`, `news-radar-nightly.timer`.
  - Đưa sang: chép từ `~/.config/systemd/user/`, rồi `systemctl --user daemon-reload` và `systemctl --user start` (trình quản lý unit của người dùng chạy từ lúc boot nên không tự đọc unit mới; unit autostart của Chromium Reddit cũng chỉ được sinh sau `daemon-reload`).
  - Kiểm: `systemctl --user list-timers` có timer 07:00; `127.0.0.1:8765` trả HTTP 200.

## VPN công ty

- **FortiClient và `pkexec`:** gói cài tay, thiếu `pkexec` thì nút mở khoá không phản ứng.
- **Chứng chỉ:** CA ở `~/ochna-vpn-carry/ca`, chứng chỉ cá nhân `priv-cert-2026-12-11-aes.p12` và file cấu hình trong `~/Documents` (không vào git).
- **`vpn-drop-lan-overlap`:** cài từ gaos.
  - Đưa sang: cài gói và `pkexec`, chép CA, cài unit từ gaos, anh Restore cấu hình và import chứng chỉ trong FortiClient.
  - Kiểm: có IP tunnel và route qua VPN, `vpn-drop-lan-overlap.service` chạy, đường internet vẫn đi mạng nhà.

## Công cụ dựng thử và dữ liệu dựng lại được

- **`/usr/local/bin/ochna-anim-summary`, `/usr/local/bin/ochna-replay`:** công cụ chẩn đoán do `tools/ochna-splash/p50-login.sh` chép vào máy (không thuộc gói nào, `dpkg -S` không thấy). Không mang sang. Cần lại thì chạy script đó từ repo, hoặc chép từ `tools/ochna-splash/ochna-replay` và `desktop/anim-log-summary.py`.
- **`~/vms`, `~/ochna-buildroot`:** dựng lại được, không mang sang theo mặc định. Bản trên `p4` (`vms`) nằm trong danh sách bỏ qua của sao lưu; muốn giữ thì sửa `tools/ochna-backup/drop.conf`.
- **ESP của SSD SATA:** chỉ có `BOOT` và `ochna` (kiểm 2026-12-12), không có thư mục `ubuntu`. Dòng Ubuntu trên menu chỉ hiện khi có loader Ubuntu ở ESP của ổ khác; sau khi cài, ESP của NVMe là của OchnaOS, nên cả hai bản OchnaOS không còn dòng Ubuntu (kiểm lại ở tiêu chí 8).

## Dịch vụ không mang sang (anh quyết 2026-12-11)

`sni-split-proxy`, Tailscale, hai bridge Telegram, Waydroid, LXC. SSH giữ tắt. Kiểm sau cài: không có tiến trình `sni-split-proxy`, `tailscaled`, `sshd`.
