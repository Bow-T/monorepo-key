// DisplayCaptureCacheTests.swift
// ------------------------------
// "Chụp ảnh ấn mãi mới được": mỗi lần bấm từng liệt kê lại toàn bộ cửa sổ qua replayd
// (có lúc vài giây) rồi mới chụp. Giờ nhớ sẵn màn hình; test giữ luật nhớ / bỏ bản nhớ.
// Kèm hình học lớp làm mờ của overlay và việc nhận ra lớp phủ của chính Bow Go.

import CoreGraphics
import Foundation
import QuartzCore
import Testing
@testable import BowGoApp

private struct Boom: Error {}

/// Ghi lại các bước đã chạy; `failTargets` = bản nhớ chụp hỏng.
private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _log: [String] = []
    private var _failTargets: Set<String> = []
    private var listed = 0
    var log: [String] { lock.withLock { _log } }
    var failTargets: Set<String> {
        get { lock.withLock { _failTargets } }
        set { lock.withLock { _failTargets = newValue } }
    }
    func list(_ excluding: Bool) -> [CGDirectDisplayID: String] {
        lock.withLock {
            listed += 1
            _log.append(excluding ? "liệt kê+loại" : "liệt kê")
            return [1: "m1-\(listed)", 2: "m2-\(listed)"]
        }
    }
    func grab(_ target: String) throws {
        try lock.withLock {
            _log.append("chụp \(target)")
            if _failTargets.contains(target) { throw Boom() }
        }
    }
}

private func pixel() -> CGImage {
    CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
}

@Suite("Chụp màn hình: nhớ sẵn danh sách màn hình")
struct DisplayCaptureCacheTests {

    private let recorder = Recorder()

    private func makeCache() -> DisplayCaptureCache<String> {
        let r = recorder
        return DisplayCaptureCache(
            enumerate: { r.list($0) },
            grab: { target, _, _ in try r.grab(target); return pixel() }
        )
    }

    private func shoot(_ cache: DisplayCaptureCache<String>, _ id: CGDirectDisplayID = 1,
                       overlay: Bool = false) async throws {
        _ = try await cache.capture(id, pixelWidth: 1, pixelHeight: 1, ownOverlayOnScreen: overlay)
    }

    @Test("lần sau chụp thẳng, không liệt kê lại — kể cả màn hình khác")
    func secondCaptureSkipsListing() async throws {
        let cache = makeCache()
        try await shoot(cache)
        try await shoot(cache)
        try await shoot(cache, 2)
        #expect(recorder.log == ["liệt kê", "chụp m1-1", "chụp m1-1", "chụp m2-1"])
    }

    @Test("đã làm nóng: ngay lần bấm ĐẦU TIÊN cũng chụp thẳng")
    func prewarmedFirstCapture() async throws {
        let cache = makeCache()
        await cache.refresh()
        try await shoot(cache)
        #expect(recorder.log == ["liệt kê", "chụp m1-1"])
    }

    @Test("bản nhớ chụp hỏng: tự liệt kê lại và chụp được trong CÙNG lần bấm")
    func staleTargetRecovers() async throws {
        let cache = makeCache()
        await cache.refresh()
        recorder.failTargets = ["m1-1"]
        try await shoot(cache)
        #expect(recorder.log == ["liệt kê", "chụp m1-1", "liệt kê", "chụp m1-2"])
    }

    @Test("toast / overlay của Bow Go còn trên màn hình: liệt kê để loại, không nhớ bộ lọc đó")
    func ownOverlayIsExcludedOnce() async throws {
        let cache = makeCache()
        await cache.refresh()
        try await shoot(cache, overlay: true)
        try await shoot(cache)
        #expect(recorder.log == ["liệt kê", "liệt kê+loại", "chụp m1-2", "chụp m1-1"])
    }

    @Test("màn hình không có trong danh sách: báo lỗi, không chụp nhầm màn khác")
    func unknownDisplayThrows() async throws {
        let cache = makeCache()
        await #expect(throws: (any Error).self) { try await shoot(cache, 9) }
        #expect(recorder.log == ["liệt kê"])
    }

    @MainActor
    @Test("lớp phủ vừa gỡ vẫn tính là còn trên màn hình thêm một nhịp")
    func ownOverlaysSettle() {
        let now = CACurrentMediaTime() + 1000   // xa các test khác
        #expect(!OwnOverlays.mayBeOnScreen(now: now))
        OwnOverlays.shown()
        #expect(OwnOverlays.mayBeOnScreen(now: now))
        OwnOverlays.removed(now: now)
        #expect(OwnOverlays.mayBeOnScreen(now: now + 0.1))
        #expect(!OwnOverlays.mayBeOnScreen(now: now + 0.5))
    }

    @MainActor
    @Test("menu / bảng chọn vừa đóng: chờ nốt cho nó biến mất rồi mới chụp")
    func panelSettles() {
        let now = CACurrentMediaTime() + 5000
        #expect(OwnOverlays.panelWait(now: now) == 0)
        OwnOverlays.panelClosed(now: now)
        #expect(OwnOverlays.panelWait(now: now) == OwnOverlays.panelSettle)
        #expect(OwnOverlays.panelWait(now: now + 1) == 0)
        OwnOverlays.panelClosed(now: 0)   // trả lại cho test khác
    }
}

@Suite("Overlay chụp: lớp làm mờ quanh vùng chọn")
struct DimmingRectsTests {
    private let size = CGSize(width: 100, height: 80)

    private func area(_ rects: [CGRect]) -> CGFloat { rects.reduce(0) { $0 + $1.width * $1.height } }

    @Test("phủ kín mọi thứ trừ vùng chọn, không chồng nhau", arguments: [
        CGRect(x: 10, y: 20, width: 30, height: 40),
        CGRect(x: 0, y: 0, width: 100, height: 80),
        CGRect(x: 90, y: 70, width: 50, height: 50),   // kéo ra ngoài mép
        CGRect(x: 50, y: 50, width: 0, height: 0),
    ])
    func coversOutside(sel: CGRect) {
        let rects = ScreenshotOverlayView.dimmingRects(around: sel, in: size)
        let inside = sel.intersection(CGRect(origin: .zero, size: size))
        #expect(area(rects) == 100 * 80 - inside.width * inside.height)
        #expect(rects.allSatisfy { $0.width >= 0 && $0.height >= 0 })
        for r in rects { #expect(r.intersection(inside).isEmpty) }
    }

    @Test("chưa chọn: mờ cả màn hình")
    func noSelection() {
        #expect(area(ScreenshotOverlayView.dimmingRects(around: nil, in: size)) == 8000)
    }
}

@Suite("Nhận ra ô tìm kiếm Spotlight")
struct SpotlightPanelTests {
    @Test("icon Spotlight trên menu bar không phải ô tìm kiếm")
    func menuBarIconIsNotPanel() {
        #expect(!EventTapController.isSpotlightPanel(owner: "Spotlight", layer: 25))
        #expect(EventTapController.isSpotlightPanel(owner: "Spotlight", layer: 23))
        #expect(!EventTapController.isSpotlightPanel(owner: "Safari", layer: 0))
    }
}
