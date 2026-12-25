# Icon, hình nền, font, âm thanh trong image ochna-aero

Gói nào cài file vào `/usr/share/{icons,backgrounds,fonts,sounds}` của image, giấy phép, nguồn.

| Gói | Nội dung | Giấy phép | Nguồn |
|---|---|---|---|
| `ochna-aero-theme` | hình nền `ochna-aero.png` (vẽ bằng `ochna-theme` từ `theme.ron`) | GPL-3.0 | repo này, `desktop/theme/` |
| `ochna-icons-whitesur` | bộ icon WhiteSur, WhiteSur-light, WhiteSur-dark; bỏ logo Apple | GPL-3.0 | `vinceliuice/WhiteSur-icon-theme`, `desktop/icons/build.sh` |
| `ochna-cursors-whitesur` | WhiteSur cursors, sizes 24 to 48 | GPL-3.0 | `vinceliuice/WhiteSur-cursors`, `desktop/cursors/build.sh` |
| `cosmic-icons` | bộ icon Cosmic | CC-BY-SA-4.0 | `pop-os/cosmic-icons` |
| `cosmic-wallpapers` | 7 ảnh: ESA, Hubble, Webb, NASA, System76; bỏ 4 file logo và hoa văn COSMIC (`desktop/remove.txt`) | CC-BY-4.0; ảnh NASA theo hướng dẫn media của NASA | `pop-os/cosmic-wallpapers` `README.md` |
| `pop-icon-theme` | bộ icon Pop | GPL-2, LGPL-3+ hoặc CC-BY-SA-4.0+ | Ubuntu |
| `adwaita-icon-theme` | bộ icon Adwaita | LGPL-3 hoặc CC-BY-SA-3.0, CC-BY-SA-4.0 | Ubuntu |
| `gnome-icon-theme`, `hicolor-icon-theme` | icon nền | GPL-2+, GPL-3+ | Ubuntu |
| `fonts-roboto-unhinted` | Roboto, Roboto Condensed | Apache-2.0 | Ubuntu |
| `fonts-open-sans` | Open Sans | Apache-2.0 | Ubuntu |
| `fonts-dejavu-core`, `fonts-dejavu-mono` | DejaVu | Bitstream Vera, GPL-2+ | Ubuntu |
| `sound-theme-freedesktop` | âm báo | CC-BY-3.0, CC-BY-SA-3.0, GPL-2+ | Ubuntu |

- Font nhúng trong menu khởi động `ochna-boot` (`tools/ochna-boot/assets/fonts/`): Lora và Roboto Condensed (bản variable, OFL-1.1, `google/fonts` thư mục `ofl/lora`, `ofl/robotocondensed`, kèm `*-OFL.txt`), DejaVu Sans Mono (giấy phép Bitstream Vera và public domain, gói `fonts-dejavu-core`, kèm `DejaVu-copyright.txt`); `build.rs` vẽ sẵn thành bảng glyph lúc build.
- Logo OchnaOS (hoa mai 5 cánh): `desktop/logo/logo.svg` (màu), `desktop/logo/logo-mono.svg` (trắng), dựng bằng `desktop/logo/build.py` từ `prof.json`; giấy phép GPL-2.0 như repo; ảnh mẫu ChatGPT do anh tạo, không nằm trong repo. Chưa có gói nào cài logo vào image.
- Gói của app COSMIC (cosmic-applets MPL-2.0, các app khác GPL-3.0) chỉ cài icon của chính app.
- Logo distro trong bộ icon (`distributor-logo-*`) là thương hiệu của chủ sở hữu, giữ như các bộ icon trong kho Debian.
- Quét lại: chạy trong image `for d in /usr/share/{icons,backgrounds,fonts,sounds}; do find $d -mindepth 1 -maxdepth 2; done | xargs dpkg -S | cut -d: -f1 | tr , '\n' | sort -u`, đọc `/usr/share/doc/<gói>/copyright`.
