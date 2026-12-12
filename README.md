# HTPNBar

Tweak thanh trạng thái cho iOS 15–16 (rootless, Dopamine).

- Thứ + giờ, ngày dương, ngày âm, dung lượng trống hoặc tốc độ mạng
- Số lần sạc, nhiệt độ pin, độ chai pin
- Tuỳ chỉnh màu từng ô, kết hợp 2–3 màu (gradient), bảng màu riêng cho mọi chỗ, bộ màu có sẵn, độ bo góc
- Màu sóng / Wi‑Fi / 5G, kiểu hiển thị pin
- Kích thước ô, viền, cỡ chữ, 25 phông chữ, 9 mức đậm nhạt
- Chỉnh vị trí lên/xuống cho từng phần, riêng từng màn hình (chính, khoá, trong app), bước 0,1 điểm
- 7 kiểu pin: chỉ %, icon iOS, ngang, ngang % trong, dọc, dọc mảnh, vòng tròn
- Biểu tượng trạng thái: khoá xoay, Bluetooth, định vị, báo thức, tập trung, máy bay, VPN, nguồn điện thấp
- Tự ngừng khi tắt màn hình để tiết kiệm pin

## Build

```
make package FINALPACKAGE=1
```

Hoặc vào tab **Actions** trên GitHub, mở lần build mới nhất và tải file `.deb` ở mục Artifacts.
