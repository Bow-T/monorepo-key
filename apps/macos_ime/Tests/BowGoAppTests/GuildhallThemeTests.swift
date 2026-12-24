// GuildhallThemeTests.swift
// -------------------------
// Bảng màu Guildhall có màu nhấn rất sáng (xanh chanh) nên dễ rơi vào "chữ trắng trên
// nền chanh" hoặc "chữ chanh trên nền giấy" — cả hai đều gần như không đọc được.

import AppKit
import SwiftUI
import Testing
@testable import BowGoApp

private func luminance(_ color: Color) -> Double {
    let c = NSColor(color).usingColorSpace(.sRGB)!
    func linear(_ v: CGFloat) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
}

private func contrast(_ a: Color, _ b: Color) -> Double {
    let (x, y) = (luminance(a), luminance(b))
    return (max(x, y) + 0.05) / (min(x, y) + 0.05)
}

/// Đè màu có alpha lên nền, cộng thẳng trong sRGB như lúc vẽ (NSColor.blended đổi sang
/// không gian màu khác nên ra màu tối hơn màu thật trên màn hình).
private func over(_ top: Color, _ bottom: Color) throws -> Color {
    let a = try #require(NSColor(top).usingColorSpace(.sRGB))
    let b = try #require(NSColor(bottom).usingColorSpace(.sRGB))
    func mix(_ x: CGFloat, _ y: CGFloat) -> Double { x * a.alphaComponent + y * (1 - a.alphaComponent) }
    return Color(.sRGB, red: mix(a.redComponent, b.redComponent), green: mix(a.greenComponent, b.greenComponent),
                 blue: mix(a.blueComponent, b.blueComponent))
}

@MainActor
@Suite("Giao diện Guildhall")
struct GuildhallThemeTests {

    @Test("chữ đọc được trên mọi nền ở cả sáng lẫn tối (WCAG AA 4.5)", arguments: [ColorScheme.light, .dark])
    func textContrast(scheme: ColorScheme) {
        let t = Pixel.tokens(for: scheme)
        let texts = [("chính", t.textPrimary), ("phụ", t.textSecondary), ("mờ", t.textMuted)]
        for (name, text) in texts {
            #expect(contrast(text, t.panel) >= 4.5, "chữ \(name) trên panel")
            #expect(contrast(text, t.inset) >= 4.5, "chữ \(name) trên inset")
        }
        for (name, text) in texts.dropLast() {
            #expect(contrast(text, t.selected) >= 4.5, "chữ \(name) trên hàng đang chọn")
            #expect(contrast(text, t.segment) >= 4.5, "chữ \(name) trên ô phân đoạn")
        }
        #expect(contrast(t.accentText, t.panel) >= 4.5)
        #expect(contrast(t.dangerText, t.panel) >= 4.5)
        #expect(contrast(t.dangerText, t.inset) >= 4.5)
    }

    @Test("bong bóng chat: nhãn người gửi và nội dung đọc được", arguments: [ColorScheme.light, .dark])
    func chatBubble(scheme: ColorScheme) throws {
        let t = Pixel.tokens(for: scheme)
        for isUser in [true, false] {
            let (label, fill) = AIChatView.bubbleColors(isUser: isUser, t)
            let blended = try over(fill, t.panel)
            #expect(contrast(label, blended) >= 4.5, "nhãn, isUser=\(isUser)")
            #expect(contrast(t.textPrimary, blended) >= 4.5, "nội dung, isUser=\(isUser)")
        }
    }

    @Test("chữ trên nút màu nhấn và nút đỏ")
    func filledButtons() {
        #expect(contrast(Pixel.onAccent, Pixel.accent) >= 4.5)
        #expect(contrast(.white, Pixel.red) >= 4.5)
    }

    @Test("menu không còn nút đóng nên Esc phải đóng được")
    func escapeClosesMenu() throws {
        PixelMenuWindow.present(title: "Thử", items: [.item("Mục") {}])
        let menu = try #require(NSApp.windows.first { $0 is PixelMenuWindow && $0.isVisible })
        defer { PixelMenuWindow.closeAll(restoreFocus: false) }
        let esc = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: menu.windowNumber,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        menu.sendEvent(esc)
        let stillOpen = menu.isVisible
        #expect(stillOpen == false)
    }

    @Test("icon thanh trạng thái: VI nền chanh, EN nền be, không phải template")
    func menuBarIcon() throws {
        func fill(vietnamese: Bool) throws -> NSColor {
            let icon = AppDelegate.menuBarIcon(vietnamese: vietnamese)
            #expect(!icon.isTemplate)
            let tiff = try #require(icon.tiffRepresentation)
            let rep = try #require(NSBitmapImageRep(data: tiff))
            // Mép trái giữa huy hiệu: chỉ có nền, không dính nét chữ.
            let c = rep.colorAt(x: 1, y: rep.pixelsHigh / 2)
            return try #require(c?.usingColorSpace(.sRGB))
        }
        let vi = try fill(vietnamese: true), en = try fill(vietnamese: false)
        #expect(vi.greenComponent - vi.blueComponent > 0.4)
        #expect(abs(en.greenComponent - en.blueComponent) < 0.1)
    }
}
