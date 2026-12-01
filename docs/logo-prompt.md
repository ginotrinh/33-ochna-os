# Logo hoa mai của OchnaOS

## Logo xuất hiện ở đâu

Màn P50 là 3840x2160, scale 2. Cỡ ghi theo điểm ảnh thật.

| Chỗ | Cỡ | Nền phía sau |
|---|---|---|
| Menu khởi động (giai đoạn 6 vòng 1) | 320 | navy tối |
| Màn chờ (vòng 2), có thanh tiến trình bên dưới | 384 đến 512, có hoạt ảnh | navy tối |
| Màn đăng nhập (vòng 3) | 192 đến 256 | hình nền sáng ochna-aero |
| Desktop: icon `distributor-logo`, trang About, launcher | 16, 24, 32, 48, 64, 128, 256 | sáng hoặc tối |

## Tiêu chí

- Hoa mai vàng miền Nam (Ochna integerrima): đúng 5 cánh, nhìn thẳng từ trên xuống, nhị ở giữa.
- Phẳng, hình học, đối xứng xoay quanh tâm; không chữ, không bóng đổ, không viền đen, không hiệu ứng 3D trong ảnh.
- Nhận ra được ở 16 điểm ảnh: cánh to, ít chi tiết, nhị gom thành một khối.
- Đọc rõ trên nền navy tối và trên nền xanh nhạt.
- Mỗi cánh là một hình tách rời, không chạm cánh bên cạnh, để tách lớp làm hoạt ảnh (cánh xoay, nở, phóng).
- Không giống logo đã có (Apple, Windows, logo các distro Linux).
- Ảnh gốc 1024x1024, nền trong suốt, hoa chiếm khoảng 80% khung, đặt chính giữa.

Bảng màu, khớp `desktop/theme/ochna-aero/theme.ron`:

| Phần | Màu |
|---|---|
| Cánh | vàng mai `#F7B500`, sáng dần ra mép `#FFD24A` |
| Nhị | cam đậm `#E07A00` |
| Tâm hoa | xanh accent `#1559A8` |
| Nền navy để thử | `#0B1E3A` |

## Prompt chính (dán nguyên văn)

```
Create a logo icon for a Linux operating system named "OchnaOS".

Subject: a single Vietnamese yellow apricot blossom (hoa mai, Ochna integerrima), seen straight from above.
Exactly 5 petals arranged with perfect radial symmetry around the center. A compact cluster of stamens in the middle,
drawn as one simple rounded shape with a few short rays, not dozens of thin lines.

Style: flat geometric vector logo, clean bold shapes, smooth curves, like a modern app icon or OS logo.
No text, no letters, no drop shadow, no outline stroke, no 3D rendering, no photorealism, no background scenery,
no leaves, no branch.

Each petal must be a separate closed shape with a small gap between neighbouring petals so the petals do not touch.

Colours (use exactly these): petals warm golden yellow #F7B500 with a subtle flat two-tone shift to #FFD24A toward
the petal tips; stamen cluster deep orange #E07A00; a small round center disc in blue #1559A8.

Composition: square 1024x1024 image, transparent background, the flower centered and filling about 80% of the canvas,
equal padding on all sides.

It must stay recognizable when shrunk to 16x16 pixels and must read well both on a dark navy background (#0B1E3A)
and on a light blue background (#DCEBF8). It must not resemble the Apple, Windows, Ubuntu, Fedora, Debian or
any other existing logo.
```

## Nếu ảnh chưa đạt (dùng khi còn lượt)

- Nền không trong suốt: "Same image, but on a fully transparent background, nothing else changed."
- Cánh dính nhau: "Same design, but leave a clear small gap between every pair of neighbouring petals."
- Quá chi tiết ở cỡ nhỏ: "Simplify: fewer and larger shapes, merge the stamens into one rounded blob, keep 5 petals."
- Bản đơn sắc cho cỡ 16 và nền tối: "Same design as a single flat white silhouette on a transparent background, petals separated by gaps."

## Trạng thái

- Bản ChatGPT v1: `~/Pictures/ochna-logo/chatgpt-v1.png` (1254x1254, nền trong suốt), dùng làm mẫu hình dáng.
- Bản v2, anh duyệt 2026-12-01: `desktop/logo/logo.svg` (màu), `desktop/logo/logo-mono.svg` (trắng, cho cỡ 16 trên nền tối), dựng bằng `desktop/logo/build.py`. Cánh dựng từ cánh trên cùng của v1, xoay 72 độ; mỗi cánh (`petal-1` đến `petal-5`), vòng lót (`hub`), nhị (`stamens`), tâm (`disc`) là một phần tử SVG riêng để làm hoạt ảnh. PNG xuất ở `~/Pictures/ochna-logo/v2/png/`, không đưa vào git.
- Không trùng logo CaramOS (`VN-Linux-Family/CaramOS`, `caramos-logo.svg`: hình trái khế cắt ngang màu trắng trên nền tròn cam `#f9a825`): khác hình bao (tròn so với 5 cánh rời), khác màu nhấn (tâm xanh `#1559A8`), ở cỡ 16 CaramOS là chấm tròn cam còn OchnaOS là ngôi sao vàng.

## Gửi lại cho agent

Lưu ảnh PNG vào `~/Pictures/ochna-logo/`, mỗi lần tạo một file. Agent chuyển sang SVG, tách 5 cánh thành lớp riêng, xuất các cỡ ở bảng trên và kiểm ở 16 điểm ảnh trên hai nền.
