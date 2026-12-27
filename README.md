# Mazda H50 HUD VietMap

Bộ cài USB đưa giới hạn tốc độ và cảnh báo từ VietMap H50 lên HUD Mazda Connect.

H50 phát Bluetooth tên `VIETMAP_HUD_H50`. Xe đọc khung Dart của H50, ghi giới hạn tốc độ vào `vm_spl.txt`, và đưa tên đường cùng hướng rẽ lên HUD.

## Thành phần

- `VIETNAV/`: bộ HUD chính. Gồm CarPlay, Android Auto và cầu Bluetooth tới H50.
- `spl-blink/`: bộ cài riêng. Khi giới hạn tốc độ đổi, biển trên HUD nháy 7 lần, mỗi nhịp 0,5 giây. Bộ này cũng thu log H50 ra USB.

## Cài đặt

1. Chép toàn bộ `VIETNAV/` ra gốc USB FAT32, kể cả `jci-autoupdate` và file `.up`.
2. Trên xe, cắm USB và cài bộ HUD.
3. Nếu cần nháy biển tốc độ, chép tiếp toàn bộ `spl-blink/` ra gốc USB rồi bấm Install.
4. Sau khi Install bộ nháy, khởi động lại xe một lần để bật ghi log.

Hướng dẫn thu log nằm trong `spl-blink/CAI-DAT.txt`.

## Log

Mỗi lần thu tạo một thư mục `h50-debug-<ngày-giờ>` trên USB.

- `h50-route-trace.log`: lệnh, header và payload Bluetooth.
- `h50-cmu.log`: lộ trình và giới hạn tốc độ.

Không đưa log chuyến đi vào repo này.
