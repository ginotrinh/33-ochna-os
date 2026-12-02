# Backlog: ý tưởng và lỗi xây trên OchnaOS

Mỗi mục có mã `OCHNA-A<NNN>` (A: ứng dụng và ý tưởng xây trên OchnaOS). Mã không đổi và không tái dùng. Thêm mục mới ở cuối.

Trạng thái: `ý tưởng`, `đã chọn`, `đang làm`, `xong`, `bỏ`. Mục chuyển sang `đang làm` thì có SPEC trong `docs/SPEC.md` và một việc trong `HANDOFF.md`. Số đo và lý do ghi ở `logs/notes.<YYYY.MM>.md`, tin gốc ở `apps/inbox/`.

Lỗi của chính OchnaOS (kernel, nền, desktop, cập nhật) giữ trong `HANDOFF.md` với mã `OCHNA-K`, `OCHNA-B`, `OCHNA-D`, `OCHNA-U`.

### OCHNA-A001: ochna-code

- Loại: ý tưởng. Trạng thái: ý tưởng.
- Trình soạn thảo code viết bằng Rust, chạy native trên OchnaOS.
- Làm sau khi OchnaOS hoàn chỉnh; dùng riêng trước; vài module cơ bản thay các extension cần dùng.
- Giao diện dự kiến: libcosmic. Rủi ro số một: Telex trong text widget.
- Bước đệm rẻ nhất: một cửa sổ libcosmic có một ô nhập, gõ Telex được, mở và lưu một file.
- Nguồn: `apps/inbox/20261202-133700-gaos-y-tuong-ochna-code-editor-rust-native-tren-ochnaos.md`.

### OCHNA-A002: ochna-text

- Loại: ý tưởng. Trạng thái: ý tưởng.
- Bản fork của VS Code chạy trên OchnaOS.
- Chưa rõ quan hệ với OCHNA-A001: thay thế hay bổ sung.

### OCHNA-A003: bộ gõ tiếng Việt native

- Loại: ý tưởng. Trạng thái: ý tưởng.
- Thay Lotus (fcitx5-lotus) trên P50 và OchnaOS.
- "Native" chưa rõ: engine riêng cắm vào fcitx5 hoặc IBus, hay gắn vào libcosmic.
- Trước khi thiết kế phải so với bộ gõ mã nguồn mở.
- Liên quan HANDOFF mục 15 (cổng "Telex chạy dưới COSMIC").
- Số đo: `logs/notes.2026.12.md`, mục OCHNA-A003.
- Nguồn: `apps/inbox/20261202-234746-gaos-y-tuong-bo-go-tieng-viet-native-cho-p50-va-ochnaos.md`.

### OCHNA-A004: ochna-key

- Loại: ý tưởng. Trạng thái: ý tưởng.
- Bản fork của fcitx5-lotus, thành bộ gõ riêng của OchnaOS.
- Là một cách làm của OCHNA-A003.
