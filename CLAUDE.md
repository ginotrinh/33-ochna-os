# 33-ochna-os

## Dự án

- OchnaOS cho ThinkPad P50: kernel tự build (kernel.org LTS), nền Ubuntu 26.04 tối giản (`debootstrap`, `apt`), desktop tự thiết kế.
- Repo công khai: `github.com/ginotrinh/33-ochna-os`.
- Tiền thân: `32-ochna-os`.
- Chat with the owner: Vietnamese. Everything written into the repo or a PR (docs, SPEC, HANDOFF items, backlog, notes, commit messages, code comments, PR titles and descriptions): English. New text only; existing Vietnamese text stays. Keep the markers scripts parse: HANDOFF section headings, `XONG`, `bằng chứng:`, `Duyệt:`.

## Luật

1. File trong repo chỉ chứa nội dung hiện hành, câu ngắn, không diễn giải, không nêu lý do.
2. Diễn giải, lý do, lịch sử, kết quả tra cứu: ghi vào `logs/notes.<YYYY.MM>.md`, mỗi mục gồm ngày, file liên quan, nội dung.
3. Không đưa vào git: file có bản quyền riêng, file không có giấy phép tự do, bí mật, file build ra.
4. Thay đổi đi qua PR: nhánh `ochna-<ticket>-<việc>` trong worktree dưới `tmp/`, commit, push, mở PR; gồm cả SPEC, backlog, HANDOFF, notes của việc đó. Anh review và merge. Không push thẳng `main`.
5. Commit message: `<TICKET-ID> (<mức>): <mô tả>` và gạch đầu dòng; không ghi agent là tác giả; tiền tố ticket `OCHNA-K` (kernel), `OCHNA-B` (nền), `OCHNA-D` (desktop), `OCHNA-U` (cập nhật), `OCHNA-A` (ứng dụng và ý tưởng xây trên OchnaOS, ghi ở `docs/backlogs.md`).
6. SPEC ở `docs/SPEC.md`; làm khi có dòng `Duyệt:`; tiêu chí Done when dạng ô đánh dấu, đạt kèm bằng chứng.
7. CI chỉ build; P50 cài khi anh chạy lệnh cập nhật.
8. Lệnh `sudo` dài: ghi log bằng `script -q -e -c "<lệnh>" <log>`, không dùng `| tee`.
9. `HANDOFF.md` theo khuôn HANDOFF của gaos.
10. Comment trong mã: ticket ID và mô tả ngắn, tiếng Anh. BUG, FIX, WHY ghi vào `logs/notes.<YYYY.MM>.md` kèm ticket ID.
11. Mã mới (driver, desktop, công cụ): viết bằng Rust; chỉ dùng C khi Rust không làm được, ghi lý do vào `logs/notes`.
12. Chức năng dùng hằng ngày chạy ổn trước (ngủ, mạng, âm thanh, cập nhật, dịch vụ, dữ liệu), giao diện và chuyển cảnh sau. Lỗi chức năng làm ở giai đoạn đang mở, không chờ vòng desktop.
13. Theo dõi tiến độ: mỗi tính năng hay ý tưởng anh giao có một mục `OCHNA-A<NNN>` trong `docs/backlogs.md` (trạng thái, SPEC, file mã, commit), cập nhật khi đổi trạng thái; mã của nó được commit trong repo. PR mở theo luật 4.
