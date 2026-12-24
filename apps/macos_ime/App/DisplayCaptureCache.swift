// DisplayCaptureCache.swift
// -------------------------
// Nhớ sẵn "chụp màn hình nào" để bấm phím tắt là chụp ngay.
//
// ScreenCaptureKit bắt phải liệt kê nội dung chia sẻ (mọi màn hình + mọi cửa sổ) trước
// khi chụp. Bước đó chạy qua tiến trình hệ thống `replayd` và chậm thất thường — thường
// vài chục tới vài trăm ms, lúc máy bận hoặc replayd vừa khởi động lại thì tới vài giây.
// Danh sách MÀN HÌNH gần như không đổi, nên liệt kê một lần lúc khởi động rồi dùng lại;
// chỉ liệt kê lại khi cắm/rút màn hình hoặc khi bản đã nhớ chụp hỏng.
//
// `Target` là generic để test kiểm được luật nhớ/bỏ mà không cần quyền Ghi màn hình.

import AppKit
import ScreenCaptureKit

actor DisplayCaptureCache<Target: Sendable> {

    /// Liệt kê mọi màn hình. Tham số: có loại lớp phủ của chính Bow Go khỏi ảnh không.
    typealias Enumerate = @Sendable (_ excludingOwnOverlays: Bool) async throws -> [CGDirectDisplayID: Target]
    typealias Grab = @Sendable (Target, _ pixelWidth: Int, _ pixelHeight: Int) async throws -> CGImage

    private let enumerate: Enumerate
    private let grab: Grab
    private var targets: [CGDirectDisplayID: Target] = [:]
    /// Tăng mỗi lần bỏ bản nhớ — lượt liệt kê bắt đầu TRƯỚC đó không được ghi đè lại.
    private var generation = 0

    init(enumerate: @escaping Enumerate, grab: @escaping Grab) {
        self.enumerate = enumerate
        self.grab = grab
    }

    /// `ownOverlayOnScreen`: toast/overlay của Bow Go có thể còn trên màn hình -> phải
    /// liệt kê cửa sổ để loại nó khỏi ảnh; bộ lọc đó chỉ đúng cho lần này nên không nhớ.
    func capture(_ displayID: CGDirectDisplayID, pixelWidth: Int, pixelHeight: Int,
                 ownOverlayOnScreen: Bool) async throws -> CGImage {
        if !ownOverlayOnScreen, let target = targets[displayID] {
            do {
                return try await grab(target, pixelWidth, pixelHeight)
            } catch {
                bowLog("[Screenshot] Màn hình đã nhớ chụp hỏng, liệt kê lại: \(error)")
                forget()
            }
        }
        let current = generation
        let fresh = try await enumerate(ownOverlayOnScreen)
        guard let target = fresh[displayID] else {
            throw NSError(domain: "BowGo.Screenshot", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Không tìm thấy màn hình để chụp",
            ])
        }
        if !ownOverlayOnScreen, current == generation { targets = fresh }
        return try await grab(target, pixelWidth, pixelHeight)
    }

    func forget() {
        generation += 1
        targets = [:]
    }

    /// Bỏ bản cũ rồi liệt kê sẵn. Hỏng thì thôi — lần chụp kế tiếp tự liệt kê.
    func refresh() async {
        forget()
        let current = generation
        if let fresh = try? await enumerate(false), current == generation { targets = fresh }
    }
}

/// `SCContentFilter` không khai Sendable, nhưng ta tạo xong chỉ đọc.
struct DisplayFilter: @unchecked Sendable {
    let filter: SCContentFilter
}

extension DisplayCaptureCache where Target == DisplayFilter {

    static let screenCaptureKit = DisplayCaptureCache(
        enumerate: { excludingOwnOverlays in
            let content = try await SCShareableContent.excludingDesktopWindows(
                false, onScreenWindowsOnly: true
            )
            // Loại lớp phủ của CHÍNH ta (overlay phiên trước + toast): WindowServer có thể
            // chưa kịp bỏ chúng khỏi màn hình khi ta chụp -> ảnh dính nền đen. Chỉ lọc theo
            // LEVEL cao (>= statusBar): cửa sổ nội dung của app (chat AI, lịch sử
            // clipboard… đều .floating) vẫn chụp được bình thường.
            let overlayLayer = Int(CGWindowLevelForKey(.statusWindow))
            let bundleID = Bundle.main.bundleIdentifier
            let excluded = !excludingOwnOverlays ? [] : content.windows.filter {
                $0.owningApplication?.bundleIdentifier == bundleID && $0.windowLayer >= overlayLayer
            }
            return Dictionary(uniqueKeysWithValues: content.displays.map {
                ($0.displayID, DisplayFilter(filter: SCContentFilter(display: $0, excludingWindows: excluded)))
            })
        },
        grab: { target, pixelWidth, pixelHeight in
            let config = SCStreamConfiguration()
            config.width = pixelWidth
            config.height = pixelHeight
            config.showsCursor = false
            config.captureResolution = .best
            return try await SCScreenshotManager.captureImage(
                contentFilter: target.filter, configuration: config
            )
        }
    )
}

/// Lớp phủ (toast, overlay chụp) của Bow Go có thể đang nằm trên màn hình không?
/// Gỡ xong vẫn tính thêm một nhịp vì WindowServer bỏ cửa sổ không đồng bộ.
@MainActor
enum OwnOverlays {
    static let settle: TimeInterval = 0.3
    private static var visible = 0
    private static var removedAt: CFTimeInterval = -.greatestFiniteMagnitude

    static func shown() { visible += 1 }

    static func removed(now: CFTimeInterval = CACurrentMediaTime()) {
        visible = max(0, visible - 1)
        removedAt = now
    }

    /// Menu / bảng chọn (mức .floating, không thuộc diện bị lọc khỏi ảnh) vừa đóng. Chụp
    /// ngay lập tức thì nó còn nguyên trong ảnh -> lần chụp phải chờ nốt `panelSettle`.
    static let panelSettle: TimeInterval = 0.1
    private static var panelClosedAt: CFTimeInterval = -.greatestFiniteMagnitude

    static func panelClosed(now: CFTimeInterval = CACurrentMediaTime()) { panelClosedAt = now }

    static func panelWait(now: CFTimeInterval = CACurrentMediaTime()) -> TimeInterval {
        max(0, panelSettle - (now - panelClosedAt))
    }

    static func mayBeOnScreen(now: CFTimeInterval = CACurrentMediaTime()) -> Bool {
        visible > 0 || now - removedAt < settle
    }
}
