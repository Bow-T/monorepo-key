// KeycodeOnlyTypingFlowTests.swift
// --------------------------------
// Lái thẳng luồng phím của EventTapController (handleLocked) bằng CGEvent thật, với
// app đang focus là máy ảo / remote: phím gõ phải đi NGUYÊN BẢN (không gõ thay bằng
// virtualKey 0 -> "a"), còn phím tắt (chụp màn hình, bật/tắt) vẫn phải chạy.
// Đối chứng: cùng chuỗi phím ở app thường thì bộ gõ có gõ thay ("as" -> "á").

import AppKit
import Testing
@testable import BowGoApp

@MainActor
@Suite("Luồng phím ở máy ảo / remote: nhả phím, phím tắt vẫn chạy")
struct KeycodeOnlyTypingFlowTests {

    /// Proxy giả: các nhánh được test không post sự kiện nào qua proxy.
    private let proxy = OpaquePointer(bitPattern: 1)!

    private func makeController(frontApp: String, config: BowConfig = BowConfig()) -> EventTapController {
        let c = EventTapController()
        c.apply(config: config)
        c.accessFlag = BackgroundFlag(ttl: .infinity, initial: true) { true }
        c.hardwareKeyDownCount = { 100 }
        c.frontAppBox.bundleID = frontApp
        return c
    }

    private func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) -> CGEvent {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
        e.flags = flags
        return e
    }

    private func modifiers(_ flags: CGEventFlags) -> CGEvent {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: 56, keyDown: true)!
        e.type = .flagsChanged
        e.flags = flags
        return e
    }

    /// Gõ phím, trả về (sự kiện có đi nguyên bản không, chuỗi bộ gõ định gõ thay).
    private func type(_ c: EventTapController, _ code: CGKeyCode) -> (passed: Bool, output: String?) {
        let e = key(code)
        let result = c.handleLocked(proxy: proxy, type: .keyDown, event: e)
        return (result?.takeUnretainedValue() === e, c.pendingOutput?.text)
    }

    @Test("Máy ảo / remote: gõ 'a' 's' Space đều đi nguyên bản, không gõ thay",
          arguments: ["com.parallels.desktop.console", "com.vmware.fusion",
                      "com.philandro.anydesk", "com.microsoft.rdc.macos",
                      "com.teamviewer.TeamViewer", "com.deskin.client",
                      "qemu-system-aarch64"])
    func keysPassThrough(app: String) {
        let c = makeController(frontApp: app)
        for code: CGKeyCode in [0, 1, 49] {   // a, s, Space
            let r = type(c, code)
            #expect(r.passed, "\(app) keyCode \(code)")
            #expect(r.output == nil, "\(app) keyCode \(code)")
        }
    }

    @Test("Đối chứng app thường: 'a' 's' -> bộ gõ gõ thay 'á'")
    func normalAppStillReplaces() {
        let c = makeController(frontApp: "com.apple.TextEdit")
        _ = type(c, 0)
        let r = type(c, 1)
        #expect(!r.passed)
        #expect(r.output == "á")
    }

    /// Sự kiện kiểu app khác bơm chữ vào máy này: keyCode 0 + chuỗi Unicode, không marker.
    private func injected(_ text: String) -> CGEvent {
        let e = key(0)
        let utf16 = Array(text.utf16)
        e.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        return e
    }

    @Test("Máy bị điều khiển: chữ app remote bơm vào được giữ nguyên, không thành 'a'",
          arguments: [" ", "s", "1", "ế", "xin chào", "😀"])
    func injectedTextPassesThrough(text: String) {
        let c = makeController(frontApp: "com.apple.TextEdit")
        let e = injected(text)
        let result = c.handleLocked(proxy: proxy, type: .keyDown, event: e)
        #expect(result?.takeUnretainedValue() === e)
        #expect(c.pendingOutput == nil)
    }

    @Test("Chữ bơm vào giữa từ -> quên âm tiết dở, phím kế không xoá nhầm")
    func injectedTextEndsSyllable() {
        let c = makeController(frontApp: "com.apple.TextEdit")
        _ = type(c, 0)                                   // "a"
        _ = c.handleLocked(proxy: proxy, type: .keyDown, event: injected("ế"))
        _ = type(c, 1)                                   // "s" không được bỏ dấu cho "a"
        #expect(c.pendingOutput?.text == "s")
        #expect(c.pendingOutput?.backspaces == 0)
    }

    @Test("Phím A thật (thường, Shift, CapsLock, cả hai) vẫn qua bộ gõ")
    func realAKeyStillTyped() {
        for (flags, carried, text) in [
            ([], "a", "a"), (.maskShift, "A", "A"), (.maskAlphaShift, "A", "A"),
            ([.maskShift, .maskAlphaShift], "A", "a"), ([.maskShift, .maskAlphaShift], "a", "a"),
        ] as [(CGEventFlags, String, String)] {
            let c = makeController(frontApp: "com.apple.TextEdit")
            let e = injected(carried)
            e.flags = flags
            #expect(c.handleLocked(proxy: proxy, type: .keyDown, event: e) == nil)
            #expect(c.pendingOutput?.text == text)
        }
    }

    @Test("Chữ 'A' bơm vào không kèm Shift/CapsLock không bị hạ thành 'a'")
    func injectedCapitalAKeepsCase() {
        let c = makeController(frontApp: "com.apple.TextEdit")
        let e = injected("A")
        #expect(c.handleLocked(proxy: proxy, type: .keyDown, event: e)?.takeUnretainedValue() === e)
        #expect(c.pendingOutput == nil)
    }

    /// Đưa sự kiện của tiến trình `pid` vào, trả về nó có đi nguyên bản không.
    private func send(_ e: CGEvent, pid: Int64, _ c: EventTapController) -> Bool {
        e.setIntegerValueField(.eventSourceUnixProcessID, value: pid)
        return c.handleLocked(proxy: proxy, type: .keyDown, event: e)?.takeUnretainedValue() === e
    }

    @Test("Dòng chữ bơm vào có 'aa' (Isaac) không bị Telex gộp thành 'â'")
    func injectedStreamKeepsDoubleA() {
        let c = makeController(frontApp: "com.apple.TextEdit")
        for ch in "Isaac" {
            #expect(send(injected(String(ch)), pid: 4242, c), "\(ch)")
        }
    }

    @Test("Điều khiển từ xa gõ bằng MÃ PHÍM thật: Telex vẫn chạy, kể cả sau một dòng chữ bơm")
    func remoteKeycodesStillTelex() {
        let c = makeController(frontApp: "com.apple.TextEdit")
        #expect(send(injected("ế"), pid: 4242, c))
        #expect(send(key(49), pid: 4242, c))             // Space thật chốt dòng chữ bơm
        #expect(!send(key(0), pid: 4242, c))
        #expect(!send(key(0), pid: 4242, c))
        #expect(c.pendingOutput?.text == "â")
    }

    @Test("Click, ⌘V, tắt/bật bộ gõ kết thúc dòng chữ bơm: phím A sau đó lại qua Telex",
          arguments: ["click", "cmd-v", "toggle"])
    func boundaryEndsInjectedStream(boundary: String) {
        let c = makeController(frontApp: "com.apple.TextEdit")
        #expect(send(injected("ế"), pid: 4242, c))
        switch boundary {
        case "click":
            let click = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                mouseCursorPosition: .zero, mouseButton: .left)!
            _ = c.handleLocked(proxy: proxy, type: .leftMouseDown, event: click)
        case "cmd-v":
            _ = send(key(9, .maskCommand), pid: 4242, c)
        default:
            c.enabled = false
            c.enabled = true
        }
        #expect(!send(key(0), pid: 4242, c))
        #expect(!send(key(0), pid: 4242, c))
        #expect(c.pendingOutput?.text == "â")
    }

    @Test("Người ngồi tại máy nhấn A ngay sau chữ bơm: vẫn qua bộ gõ")
    func hardwareKeyAfterInjectedText() {
        let c = makeController(frontApp: "com.apple.TextEdit")
        #expect(send(injected("s"), pid: 4242, c))
        #expect(!send(key(0), pid: 0, c))
    }

    @Test("Máy ảo: phím tắt chụp màn hình ⌃⇧S vẫn được bắt (nuốt phím)")
    func screenshotHotkeyInVM() {
        let c = makeController(frontApp: "com.parallels.desktop.console")
        let result = c.handleLocked(proxy: proxy, type: .keyDown,
                                    event: key(1, [.maskControl, .maskShift]))
        #expect(result == nil)
    }

    @Test("Máy ảo: phím tắt bật/tắt có phím (⌃⌥Space) vẫn tắt được tiếng Việt")
    func keyedToggleInVM() {
        var cfg = BowConfig()
        cfg.hotkeyKeyCode = 49
        cfg.hotkeyModifiers = ["control", "option"]
        let c = makeController(frontApp: "com.vmware.fusion", config: cfg)
        #expect(c.enabled)
        let result = c.handleLocked(proxy: proxy, type: .keyDown,
                                    event: key(49, [.maskControl, .maskAlternate]))
        #expect(result == nil)
        #expect(!c.enabled)
    }

    @Test("Máy ảo: phím tắt chỉ-modifier ⌃⇧ (mặc định) vẫn bật/tắt")
    func modifierToggleInVM() {
        let c = makeController(frontApp: "com.philandro.anydesk")
        #expect(c.enabled)
        for f: CGEventFlags in [[.maskControl], [.maskControl, .maskShift], [.maskControl], []] {
            _ = c.handleLocked(proxy: proxy, type: .flagsChanged, event: modifiers(f))
        }
        #expect(!c.enabled)
    }
}
