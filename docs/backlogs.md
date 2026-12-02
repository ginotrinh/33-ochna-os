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
