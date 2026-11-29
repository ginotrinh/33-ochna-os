# Thêm bộ icon, hình nền cho ochna-aero

| Loại | Đặt ở | Chọn ở |
|---|---|---|
| Bộ icon, cho mọi tài khoản | `/usr/share/icons/<Tên>/` (có `index.theme`) | Settings › Appearance › Icons and toolkit |
| Bộ icon, cho một tài khoản | `~/.local/share/icons/<Tên>/` | như trên |
| Hình nền | `/usr/share/backgrounds/ochna/` (Settings quét tới 3 cấp thư mục con) | Settings › Wallpaper |

- Chọn xong áp ngay, không cần đăng xuất.
- Mặc định cho image mới: `desktop/theme/ochna-aero/theme.ron` (`icon_theme`, `wallpaper`), đóng gói bằng `desktop/theme/build.sh`.
- Bộ icon đóng gói sẵn: `desktop/icons/` (WhiteSur); tên app COSMIC ghép sang icon của bộ ở `desktop/icons/aliases.txt`.
