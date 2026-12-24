# Icon khay hệ thống (Windows)

**`bowgo.ico`** đã có sẵn: badge "VI" đen trên nền xanh chanh (#B8F03C),
bo góc — cùng màu với badge menu bar macOS (`apps/windows_ime/tsf/badge_icon.cpp`).
Gồm 7 kích thước (16/24/32/48/64/128/256 px).

Dùng bởi `tray_manager.setIcon('assets/tray/bowgo.ico')` trong
`lib/src/services/windows_runtime.dart`. Nếu file bị xoá, app vẫn chạy — chỉ là
mục khay không có icon (`_setupTray` bọc trong try/catch).

Muốn đổi icon: thay `bowgo.ico` (giữ nguyên tên). Đổi màu thì sửa cả
`badge_icon.cpp` và `AppDelegate.menuBarIcon` bên macOS.
