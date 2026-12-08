# packaging

Kho `apt` của OchnaOS: `https://ginotrinh.github.io/33-ochna-os/`, suite `stable`, component `main`.

| Thư mục | Nội dung |
|---|---|
| `keyring/` | gói `ochna-archive-keyring`: khoá công khai, nguồn kho, pin `o=OchnaOS` 900 |
| `linux-ochna/` | metapackage trỏ tới kernel mới nhất |
| `p50-nvidia/` | gói `ochna-p50-nvidia`: metapackage trỏ tới `nvidia-driver-580` của Ubuntu, không nằm trong image; cài bằng `sudo apt install ochna-p50-nvidia`; kèm drop-in cho `systemd-suspend.service` để systemd không đóng băng phiên người dùng trước khi ngủ |
| `apt/build-repo.sh` | dựng và ký kho từ thư mục `.deb` |
| `desktop/` | gói `ochna-desktop`: metapackage của desktop kèm bộ gõ Telex (fcitx5, Unikey); `ochna-aero-theme` phụ thuộc nó; kiểm bằng `desktop/vm-test.sh` |

Gói tự dựng trên máy: `sudo ochna-update --keep <file.deb>` cài và giữ; `sudo ochna-update --release <gói>` nhả để nhận bản của kho.

Gói `ochna-splash` (màn chờ khởi động có thanh tiến trình) dựng ở `tools/ochna-splash/build-deb.sh` trong job `extras` của workflow `desktop`. Nó tới máy đang chạy qua `Depends` mà bản `linux-ochna` do workflow `apt` dựng thêm vào (version có hậu tố `+ochna<số run>`, vì image đặt `APT::Install-Recommends "false"` nên `Recommends` không đủ). Kiểm bằng `tools/ochna-splash/vm-deb-test.sh` (thêm `hand` để thử trên máy đã cài tay).

Tên gói: gói chỉ dành cho ThinkPad P50 có `p50` trong tên (`ochna-p50-<việc>`); gói chạy được trên máy khác thì không có `p50`.

## Xuất bản

1. Chạy workflow `desktop` đủ thành phần (không dùng `only`).
2. Chạy workflow `apt` với `desktop_run` là run ID ở bước 1, `kernel_release` để trống hoặc ghi version kernel đã có Release.
3. Máy cập nhật bằng `sudo ochna-update` (`--check` chỉ liệt kê). Mã thoát: 0 đã cập nhật, 3 không có gì mới, 1 lỗi, 2 sai tham số.

## Khoá

- Khoá: `DFD80AC962FC3750DFCD6E083C59F1F0D8569BBB` (ed25519), hết hạn 2029-11-30.
- Khoá riêng chỉ nằm trong secret `APT_SIGNING_KEY` của repo. Secret chỉ ghi được, không đọc lại được, không có bản sao.
- Hết hạn mà chưa xoay: mọi máy `apt update` lỗi, phải cài lại `ochna-archive-keyring` bằng tay.

## Xoay khoá (trước hạn)

1. Tạo khoá mới ngoài repo; nối khoá công khai mới vào `keyring/ochna-archive-key.asc` (giữ khoá cũ); tăng `keyring/VERSION`.
2. Xuất bản kho, vẫn ký bằng khoá cũ; chờ các máy cập nhật `ochna-archive-keyring`.
3. Đặt khoá riêng mới vào `APT_SIGNING_KEY`; xuất bản lại.
4. Bỏ khoá cũ khỏi `ochna-archive-key.asc`; tăng `VERSION`; xuất bản.

Mất secret (repo bị xoá, secret bị ghi đè): tạo khoá mới, các máy cài lại `ochna-archive-keyring` bằng tay.
