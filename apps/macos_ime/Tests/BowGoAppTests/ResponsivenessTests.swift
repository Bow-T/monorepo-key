// ResponsivenessTests.swift
// -------------------------
// Đo thời gian người dùng phải chờ: bấm chụp khi hệ thống liệt kê màn hình CHẬM, và phần
// Bow Go tự tốn cho mỗi phím. Ngưỡng để rộng (máy CI chậm) nhưng luôn nhỏ hơn hẳn độ
// chậm giả lập, nên quay lại cách chờ cũ là đỏ.
//
// XCTest đồng bộ vì phải tự bơm main thread (xem ScreenshotOverlayLifecycleTests).

import AppKit
import XCTest
@testable import BowGoApp

private final class Box<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

private func image(width: Int, height: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()!
}

@MainActor
final class ResponsivenessTests: XCTestCase {

    // MARK: - Chụp màn hình

    private func pump(_ seconds: TimeInterval, until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition(), Date() < deadline {
            if let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.005),
                                           inMode: .default, dequeue: true) {
                NSApp.sendEvent(event)
            }
        }
    }

    private var overlayVisible: Bool {
        NSApp.windows.contains { $0.level == .screenSaver && $0.isVisible }
    }

    /// Bấm phím tắt -> overlay hiện, ảnh đúng cỡ màn hình thật, liệt kê mất `listing` giây.
    private func pressToOverlay(listing: TimeInterval, prewarmed: Bool) throws -> TimeInterval {
        let screen = try XCTUnwrap(NSScreen.main)
        let shot = image(width: Int(screen.frame.width * screen.backingScaleFactor),
                         height: Int(screen.frame.height * screen.backingScaleFactor))
        let ids = NSScreen.screens.compactMap {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        }
        let cache = DisplayCaptureCache<Int>(
            enumerate: { _ in
                try await Task.sleep(for: .seconds(listing))
                return Dictionary(uniqueKeysWithValues: ids.map { ($0, 0) })
            },
            grab: { _, _, _ in shot }
        )
        if prewarmed {
            let ready = Box(false)
            Task { await cache.refresh(); ready.value = true }
            pump(listing + 3) { ready.value }
        }
        let controller = ScreenshotController(
            repressGrace: 0,
            capture: { id, w, h in
                try await cache.capture(id, pixelWidth: w, pixelHeight: h, ownOverlayOnScreen: false)
            },
            hasPermission: { true }
        )
        let start = CACurrentMediaTime()
        controller.beginCapture()
        pump(listing + 5) { overlayVisible }
        let elapsed = CACurrentMediaTime() - start
        XCTAssertTrue(overlayVisible, "overlay không hiện")
        controller.beginCapture()   // huỷ
        pump(2) { !overlayVisible }
        return elapsed
    }

    func testSlowDisplayListingNoLongerDelaysOverlay() throws {
        try XCTSkipIf(NSScreen.screens.isEmpty, "cần màn hình (phiên đồ hoạ)")
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.finishLaunching()

        let cold = try pressToOverlay(listing: 1.5, prewarmed: false)   // như trước khi sửa
        let warm = try pressToOverlay(listing: 1.5, prewarmed: true)
        print("[đo] bấm -> overlay, liệt kê mất 1,5s: chưa nhớ \(Int(cold * 1000))ms, đã nhớ \(Int(warm * 1000))ms")
        XCTAssertGreaterThan(cold, 1.5)
        XCTAssertLessThan(warm, 1.0, "bấm chụp vẫn phải chờ liệt kê màn hình")
    }

    // MARK: - Gõ phím

    /// Phần Bow Go tự tốn cho mỗi phím (không tính app đích).
    func testKeystrokeHandlingStaysWellUnderOneFrame() {
        let c = EventTapController()
        c.apply(config: BowConfig())
        c.accessFlag = BackgroundFlag(ttl: .infinity, initial: true) { true }
        c.hardwareKeyDownCount = { 100 }
        c.frontAppBox.bundleID = "com.apple.TextEdit"
        let proxy = OpaquePointer(bitPattern: 1)!
        let word: [CGKeyCode] = [17, 34, 14, 14, 45, 5, 1, 49]   // "tieengs "
        var times: [TimeInterval] = []
        for _ in 0..<250 {
            for code in word {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
                e.flags = []
                let start = CACurrentMediaTime()
                _ = c.handleLocked(proxy: proxy, type: .keyDown, event: e)
                times.append(CACurrentMediaTime() - start)
            }
        }
        times.sort()
        let median = times[times.count / 2], p99 = times[times.count * 99 / 100]
        print(String(format: "[đo] mỗi phím: giữa %.3fms, p99 %.3fms, lâu nhất %.3fms",
                     median * 1000, p99 * 1000, times.last! * 1000))
        XCTAssertLessThan(p99, 0.016)
    }
}
