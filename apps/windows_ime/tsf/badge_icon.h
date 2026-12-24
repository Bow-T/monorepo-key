// badge_icon.h
// ------------
// Vẽ icon badge VI/EN cho khay ngôn ngữ (language bar) trên
// Windows — bản Win32/GDI của menuBarIcon(vietnamese:) bên macOS.
//   • VI: nền xanh chanh (#B8F03C), chữ "VI" đen.
//   • EN: nền be (#DFDDD3), chữ "EN" đen.
// Cùng màu với bản macOS.
//
// ⚠️ Chỉ build trên Windows (GDI). Trả HICON; caller tự DestroyIcon khi xong.

#pragma once

#if defined(_WIN32)

#include <windows.h>

namespace bowgo {

// Tạo HICON badge (side x side px). vietnamese=true -> "VI" nền xanh; ngược lại
// "EN" nền be. Trả nullptr nếu thất bại. Caller sở hữu HICON (DestroyIcon).
HICON CreateBadgeIcon(bool vietnamese, int side = 16);

}  // namespace bowgo

#endif  // _WIN32
