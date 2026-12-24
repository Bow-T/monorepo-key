// TypingLatencyFlowTests.swift
// ----------------------------
// "Gõ hay kẹt phím": mỗi phím bộ gõ từng xoá CẢ âm tiết rồi gõ lại từ đầu ("nghiêng"
// = 7 Backspace + 7 ký tự cho một phím), app chậm xử lý không kịp nên chữ hiện trễ,
// nhấp nháy. Giờ chỉ xoá/gõ PHẦN KHÁC. Kèm ca macOS tắt tap giữa chừng: phím lọt qua
// lúc đó bộ gõ không thấy -> âm tiết đang nhớ không còn khớp màn hình, phải bỏ.

import AppKit
import Testing
import VietEngine
@testable import BowGoApp

@MainActor
@Suite("Luồng phím: chỉ gõ phần khác, tap bị tắt thì quên âm tiết dở")
struct TypingLatencyFlowTests {

    /// Proxy giả: `handleLocked` chỉ xếp hàng output, không post qua proxy.
    private let proxy = OpaquePointer(bitPattern: 1)!

    /// Mã phím ANSI của các ký tự dùng trong test.
    private static let codes: [Character: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "w": 13, "e": 14, "r": 15,
        "t": 17, "o": 31, "u": 32, "i": 34, "l": 37, "n": 45, "m": 46, " ": 49, "\u{8}": 51,
    ]

    private func makeController(config: BowConfig = BowConfig()) -> EventTapController {
        let c = EventTapController()
        c.apply(config: config)
        c.accessFlag = BackgroundFlag(ttl: .infinity, initial: true) { true }
        c.hardwareKeyDownCount = { 100 }
        c.frontAppBox.bundleID = "com.apple.TextEdit"
        return c
    }

    /// Màn hình giả: áp đúng thứ bộ gõ định post (xoá N ký tự rồi chèn), hoặc phím gốc
    /// nếu nó được cho qua. Trả về số Backspace + ký tự đã post cho phím đó.
    @discardableResult
    private func press(_ ch: Character, _ c: EventTapController, _ screen: inout String) -> Int {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: Self.codes[ch]!, keyDown: true)!
        e.flags = []
        let result = c.handleLocked(proxy: proxy, type: .keyDown, event: e)
        if result != nil {
            if ch == "\u{8}" { if !screen.isEmpty { screen.removeLast() } } else { screen.append(ch) }
            return 0
        }
        guard let out = c.pendingOutput else { Issue.record("nuốt phím mà không gõ gì"); return 0 }
        screen.removeLast(min(out.backspaces, screen.count))
        screen += out.text
        return out.backspaces + out.text.count
    }

    @Test("Phím không đổi dấu: không xoá gì, chỉ gõ đúng ký tự mới")
    func plainLetterOnlyAppends() {
        let c = makeController()
        var screen = ""
        for ch in "ngh" { press(ch, c, &screen) }
        press("i", c, &screen)
        #expect(screen == "nghi")
        #expect(c.pendingOutput?.backspaces == 0)
        #expect(c.pendingOutput?.text == "i")
    }

    @Test("Phím đổi dấu: chỉ xoá từ ký tự đầu tiên bị đổi")
    func diacriticReplacesOnlyChangedTail() {
        let c = makeController()
        var screen = ""
        for ch in "tieeng" { press(ch, c, &screen) }
        #expect(screen == "tiêng")
        press("s", c, &screen)
        #expect(screen == "tiếng")
        #expect(c.pendingOutput?.backspaces == 3)   // "êng" -> "ếng"
        #expect(c.pendingOutput?.text == "ếng")
    }

    @Test("Backspace giữa âm tiết: chỉ xoá phần khác, màn hình vẫn khớp engine")
    func backspaceOnlyTouchesTail() {
        let c = makeController()
        var screen = ""
        for ch in "tieengs" { press(ch, c, &screen) }
        press("\u{8}", c, &screen)
        #expect(screen == "tiêng")   // engine lùi theo phím thô: chỉ tháo dấu sắc
        #expect(c.pendingOutput?.backspaces == 3, "từng xoá cả 5 ký tự")
        #expect(c.pendingOutput?.text == "êng")
        press("f", c, &screen)
        #expect(screen == "tiềng")
    }

    @Test("Cả câu có dấu, tự sửa, khôi phục tiếng Anh: chữ trên màn hình đúng",
          arguments: [("nghieengs ", "nghiếng "), ("dduwowngf ", "đường "),
                      ("hoaf ", "hoà "), ("terminal ", "terminal ")])
    func wholeWordsStillCorrect(keys: String, expected: String) {
        var cfg = BowConfig()
        cfg.autoRestoreEnglish = true
        let c = makeController(config: cfg)
        var screen = ""
        for ch in keys { press(ch, c, &screen) }
        #expect(screen == expected)
    }

    /// Đối chiếu ngẫu nhiên (hạt giống cố định): gõ + Backspace lộn xộn, màn hình giả
    /// phải luôn bằng đúng chuỗi engine cho ra — gõ phần khác không được làm lệch chữ.
    @Test("2000 âm tiết ngẫu nhiên kèm Backspace: màn hình luôn khớp engine")
    func randomKeysMatchEngine() {
        let letters = Array("asdfhgwertouinlm")
        var seed: UInt64 = 42
        func next(_ n: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(n))
        }
        for _ in 0..<2000 {
            let c = makeController()
            let reference = VietEngine()
            var screen = ""
            var keys = ""
            for _ in 0..<(2 + next(9)) {
                if next(6) == 0, !screen.isEmpty {
                    keys += "⌫"
                    press("\u{8}", c, &screen)
                    guard let rebuilt = reference.backspace() else { break }
                    #expect(screen == rebuilt, "\(keys)")
                } else {
                    let ch = letters[next(letters.count)]
                    keys.append(ch)
                    press(ch, c, &screen)
                    guard let rendered = reference.process(ch) else { break }
                    #expect(screen == rendered, "\(keys)")
                }
            }
        }
    }

    @Test("macOS tắt tap giữa âm tiết: phím sau KHÔNG xoá chữ theo trí nhớ cũ",
          arguments: [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput])
    func tapDisabledForgetsSyllable(kind: CGEventType) {
        let c = makeController()
        var screen = ""
        for ch in "tie" { press(ch, c, &screen) }

        // Tap tắt: người dùng gõ " da" lọt thẳng vào app, bộ gõ không thấy.
        let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)!
        _ = c.handleLocked(proxy: proxy, type: kind, event: e)
        screen += " da"

        press("s", c, &screen)
        #expect(screen == "tie das", "ký tự lọt qua lúc tap tắt không được bị xoá")
    }

    /// Spotlight / Raycast ghi thẳng giá trị ô: trộn với ký tự gửi bằng phím là mất chữ.
    @Test("Raycast / Alfred: vẫn thay cả âm tiết bằng một đường duy nhất",
          arguments: ["com.raycast.macos", "com.runningwithcrayons.Alfred"])
    func launcherKeepsWholeSyllableReplacement(app: String) {
        let c = makeController()
        c.frontAppBox.bundleID = app
        var screen = ""
        for ch in "tien" { press(ch, c, &screen) }
        #expect(c.pendingOutput?.backspaces == 3)
        #expect(c.pendingOutput?.text == "tien")
        #expect(c.pendingOutput?.erase == .selectionReplacement)
        #expect(screen == "tien")
    }

    @Test("overlay chụp mở trên máy ảo: gõ chú thích ra tiếng Việt, đóng lại thì nhả phím")
    func ownPanelOverVirtualMachine() {
        let c = makeController()
        c.frontAppBox.bundleID = "com.parallels.desktop.console"
        c.frontAppBox.ownPanelHasKeyboard = true
        var screen = ""
        for ch in "tieengs" { press(ch, c, &screen) }
        #expect(screen == "tiếng")

        c.frontAppBox.ownPanelHasKeyboard = false
        screen = ""
        for ch in "as" { press(ch, c, &screen) }
        #expect(screen == "as")
    }

    @Test("tắt rồi bật bộ gõ (Smart Switch): không xoá chữ theo âm tiết cũ")
    func toggledEnabledForgetsSyllable() {
        let c = makeController()
        var screen = ""
        for ch in "tie" { press(ch, c, &screen) }
        c.enabled = false
        for ch in " da" { press(ch, c, &screen) }
        c.enabled = true
        press("s", c, &screen)
        #expect(screen == "tie das")
    }

    @Test("vừa tự khôi phục từ, tắt rồi bật bộ gõ: Backspace chỉ xoá 1 ký tự, không undo chữ cũ")
    func toggledEnabledDisarmsUndo() {
        var cfg = BowConfig()
        cfg.autoRestoreEnglish = true
        let c = makeController(config: cfg)
        var screen = ""
        for ch in "terminal " { press(ch, c, &screen) }
        #expect(screen == "terminal ")
        c.enabled = false
        for ch in "da" { press(ch, c, &screen) }
        c.enabled = true
        press("\u{8}", c, &screen)
        #expect(screen == "terminal d")
    }
}
