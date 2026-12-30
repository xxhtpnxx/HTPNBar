# HTPNBar

Tweak thanh trạng thái cho iOS 15–16 (rootless, Dopamine).

- Thứ + giờ, ngày dương, ngày âm, dung lượng trống hoặc tốc độ mạng
- Số lần sạc, nhiệt độ pin, độ chai pin
- Tuỳ chỉnh màu từng ô, kết hợp 2–3 màu (gradient), bảng màu riêng cho mọi chỗ, bộ màu có sẵn, độ bo góc
- Màu sóng / Wi‑Fi / 5G, kiểu hiển thị pin
- Kích thước ô, viền, cỡ chữ, 25 phông chữ, 9 mức đậm nhạt
- Chỉnh vị trí lên/xuống riêng 15 phần (thứ, giờ, tốc độ, sóng, Wi‑Fi, 5G, icon pin, % pin, biểu tượng, 6 ô) cho từng màn hình, bước 0,1
- 17 kiểu pin (15 icon tự vẽ: ngang, dọc, chia vạch, vòng tròn, nửa vòng, chấm tròn, thanh mảnh, trái tim, tia sét…)
- Cột sóng và Wi‑Fi: mỗi vạch một màu
- Bảng màu RGB 0–255; quét dung lượng mỗi 1–240 phút
- Biểu tượng trạng thái: khoá xoay, Bluetooth, định vị, báo thức, tập trung, máy bay, VPN, nguồn điện thấp
- Cử chỉ trên thanh trạng thái (trái / phải, chạm từng ô) với 43 hành động
- Vòng sáng quanh Dynamic Island (iPhone 14 Pro / Pro Max): 4 bộ màu, đứng yên để đỡ tốn pin, chỉ quay khi có thông báo hoặc đang sạc
- Tự ngừng khi tắt màn hình để tiết kiệm pin

## Build

```
make package FINALPACKAGE=1
```

Tải file .deb ở mục Releases: https://github.com/xxhtpnxx/HTPNBar/releases (mỗi bản một file HTPNBar_<phiên bản>.deb)
