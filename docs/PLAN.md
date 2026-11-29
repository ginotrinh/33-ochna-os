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
