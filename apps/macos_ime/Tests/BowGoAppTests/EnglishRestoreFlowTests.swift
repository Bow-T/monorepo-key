// EnglishRestoreFlowTests.swift
// -----------------------------
// "Gõ hay bị mất chữ / ra chữ đôi": bật Tự khôi phục tiếng Anh rồi nhấn Space thì chữ
// đang đúng trên màn hình bị thay bằng phím thô — "logword" thành "logwworrd", hoặc sau
// một lần Backspace thì mất gần hết từ ("hello" thành "o").

import AppKit
import Testing
import VietEngine
@testable import BowGoApp

@MainActor
@Suite("Luồng phím: khôi phục tiếng Anh không làm hỏng chữ đang hiện")
struct EnglishRestoreFlowTests {

    private let proxy = OpaquePointer(bitPattern: 1)!

    private static let codes: [Character: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "x": 7, "c": 8, "v": 9, "b": 11,
        "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35,
        "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, " ": 49, "<": 51,
    ]

    /// Gõ `keys` ("<" = Backspace), trả về chữ còn lại trên màn hình giả.
    private func type(_ keys: String, macros: [MacroDefinition] = []) -> String {
        var cfg = BowConfig()
        cfg.autoRestoreEnglish = true
        cfg.autoCorrect = true
        cfg.macros = macros
        let c = EventTapController()
        c.apply(config: cfg)
        c.accessFlag = BackgroundFlag(ttl: .infinity, initial: true) { true }
        c.hardwareKeyDownCount = { 100 }
        c.frontAppBox.bundleID = "com.apple.TextEdit"
        var screen = ""
        for ch in keys {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: Self.codes[ch]!, keyDown: true)!
            e.flags = []
            if c.handleLocked(proxy: proxy, type: .keyDown, event: e) != nil {
                if ch == "<" { screen = String(screen.dropLast()) } else { screen.append(ch) }
            } else if let out = c.pendingOutput {
                screen.removeLast(min(out.backspaces, screen.count))
                screen += out.text
            }
        }
        return screen
    }

    @Test("Gõ đúp để bỏ dấu: Space giữ nguyên chữ đang hiện, không gõ lại phím đúp",
          arguments: [("logwworrd ", "logword "), ("wworrk ", "work "), ("tesst ", "test "),
                      ("iff ", "if "), ("wwindows ", "windows ")])
    func escapedDiacriticStays(keys: String, expected: String) {
        #expect(type(keys) == expected)
    }

    @Test("Backspace giữa từ rồi gõ tiếp: Space không xoá mất phần đầu từ",
          arguments: [("hellp<o ", "hello "), ("terminak<l ", "terminal "),
                      ("helk<l<lo ", "hello "), ("worj<k ", "work ")])
    func backspaceKeepsWholeWord(keys: String, expected: String) {
        #expect(type(keys) == expected)
    }

    @Test("Tiếng Việt thật và chữ kéo dài: Space không trả về phím thô",
          arguments: [("gif ", "gì "), ("ruwowuj ", "rượu "), ("roofiiii ", "rồiiii "),
                      ("owiii ", "ơiii "), ("ddaauuu ", "đâuuu ")])
    func vietnameseStays(keys: String, expected: String) {
        #expect(type(keys) == expected)
    }

    @Test("Sau Backspace, gõ tắt khớp theo CẢ từ đang hiện, không theo mấy phím cuối")
    func macroAfterBackspaceMatchesWholeWord() {
        let vn = [MacroDefinition(keyword: "vn", content: "Việt Nam", type: .staticText)]
        #expect(type("abc<vn ", macros: vn) == "abvn ")
        #expect(type("vm<n ", macros: vn) == "Việt Nam ")
    }

    @Test("Tiếng Anh gõ thẳng và tiếng Việt: vẫn như trước",
          arguments: [("work ", "work "), ("sorry ", "sorry "), ("message ", "message "),
                      ("password ", "password "), ("off ", "off "), ("google ", "google "),
                      ("gift ", "gift "), ("next ", "next "),
                      ("tooi ", "tôi "), ("tieengs< ", "tiêng "), ("roofi ", "rồi ")])
    func unchanged(keys: String, expected: String) {
        #expect(type(keys) == expected)
    }
}
