// ScreenshotController.swift
// --------------------------
// Điều phối tính năng CHỤP MÀN HÌNH:
//
//   1. Phím tắt (mặc định ⌃⇧S) -> kiểm tra quyền Ghi màn hình (Screen Recording).
//   2. Chụp "đóng băng" màn hình chứa con trỏ chuột bằng ScreenCaptureKit.
//   3. Hiện overlay chọn vùng + vẽ chú thích (ScreenshotOverlayView).
//   4. Kết thúc: COPY ảnh vào clipboard (lịch sử Clipboard tự bắt), COPY TEXT
//      (OCR tiếng Việt qua Vision), hoặc LƯU ra file PNG.
//
// Quyền Ghi màn hình là quyền TCC RIÊNG (ngoài Accessibility/Input Monitoring),
// chỉ cần cho tính năng này — thiếu quyền thì bộ gõ vẫn chạy bình thường.

import AppKit
import ScreenCaptureKit
import SwiftUI

@MainActor
final class ScreenshotController {

    private var overlayWindow: NSWindow?

    /// Đang chụp dở (await ScreenCaptureKit) — `overlayWindow` vẫn nil trong lúc
    /// này, nên thiếu cờ này thì nhấn phím tắt lần nữa (hoặc auto-repeat khi giữ
    /// phím) sẽ mở phiên chụp THỨ HAI: overlay cũ mất tham chiếu, ở lại màn hình
    /// dưới dạng một "màn đen" không đóng được.
    private var preparingID: Int?
    private var lastCaptureID = 0

    /// Quá ngần này mà ScreenCaptureKit chưa trả ảnh (replayd treo / đang khởi động
    /// lại) thì bỏ phiên đó. Cờ "đang chụp dở" mà kẹt thì MỌI lần bấm sau bị bỏ qua
    /// im lặng — phím tắt "bấm không thấy gì" tới khi khởi động lại app.
    private let captureTimeout: TimeInterval
    private let capture: @Sendable (CGDirectDisplayID, Int, Int) async throws -> CGImage
    private let hasPermission: () -> Bool

    /// Bấm lại trong ngần này sau khi overlay hiện thì KHÔNG phải ý muốn huỷ: người dùng
    /// bấm dồn vì lần đầu chưa thấy gì, và lần bấm đó rơi đúng lúc overlay vừa lên. Coi
    /// là huỷ thì overlay chớp rồi mất -> "ấn mãi mới chụp được".
    private let repressGrace: TimeInterval
    private var overlayShownAt: CFTimeInterval = 0

    init(
        captureTimeout: TimeInterval = 5,
        repressGrace: TimeInterval = 0.5,
        capture: @escaping @Sendable (CGDirectDisplayID, Int, Int) async throws -> CGImage
            = ScreenshotController.captureDisplay,
        hasPermission: @escaping () -> Bool = Permissions.hasScreenRecording
    ) {
        self.captureTimeout = captureTimeout
        self.repressGrace = repressGrace
        self.capture = capture
        self.hasPermission = hasPermission
    }

    /// App đang focus TRƯỚC khi mở overlay — để trả lại focus khi đóng (giống
    /// hành vi của cửa sổ lịch sử Clipboard) mà vẫn hiện được toast của ta.
    private var previousApp: NSRunningApplication?

    private var screenObserver: NSObjectProtocol?

    /// Overlay hiện / đóng — bộ gõ cần biết vì overlay nhận phím mà không kích hoạt app.
    var onOverlayVisible: ((Bool) -> Void)?

    /// Liệt kê sẵn màn hình để lần bấm đầu tiên cũng nhanh, và liệt kê lại khi cắm/rút
    /// màn hình. Gọi nhiều lần vô hại (chỉ lần đầu làm).
    func prewarm() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDisplays() }
        }
        refreshDisplays()
    }

    /// Chưa có quyền thì chỉ bỏ bản nhớ (gọi ScreenCaptureKit sẽ bật hộp thoại xin quyền).
    private func refreshDisplays() {
        let allowed = hasPermission()
        Task.detached(priority: .utility) {
            let cache = DisplayCaptureCache.screenCaptureKit
            if allowed { await cache.refresh() } else { await cache.forget() }
        }
    }

    /// Bắt đầu phiên chụp. Nhấn phím tắt lần nữa khi overlay đang mở -> huỷ.
    func beginCapture() {
        if let window = overlayWindow {
            // Overlay đang HIỆN -> nhấn lại = huỷ. Còn giữ mà không hiện (bị giấu) thì
            // nhấn lại chỉ dọn nó -> người dùng thấy "bấm không ăn"; dọn rồi chụp mới.
            if window.isVisible {
                if CACurrentMediaTime() - overlayShownAt < repressGrace { return }
                dismiss()
                return
            }
            bowLog("[Screenshot] Overlay cũ bị giấu — dọn rồi chụp mới.")
            teardownOverlay()
        }
        guard preparingID == nil else {
            bowLog("[Screenshot] Bỏ qua: phiên trước còn đang chụp.")
            return
        }

        guard hasPermission() else {
            bowLog("[Screenshot] Thiếu quyền Ghi màn hình.")
            // Prompt hệ thống chỉ hiện MỘT LẦN cho mỗi app; kèm alert hướng dẫn
            // cho các lần sau (phải bật thủ công trong System Settings).
            Permissions.requestScreenRecording()
            showPermissionAlert()
            return
        }

        // Chụp màn hình chứa con trỏ chuột, TRƯỚC khi hiện overlay (freeze-frame).
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
                ?? NSScreen.main,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else {
            bowLog("[Screenshot] Không xác định được màn hình chứa con trỏ.")
            return
        }

        let displayID = CGDirectDisplayID(number.uint32Value)
        let frame = screen.frame
        let scale = screen.backingScaleFactor

        // Đóng TRƯỚC khi chụp (không lọt vào ảnh) và KHÔNG trả focus: overlay sắp lấy
        // key, panel nào mất key sẽ tự đóng bằng NSApp.hide -> giấu luôn overlay
        // (bấm phím tắt chụp khi đang mở bảng ký tự / lịch sử copy / menu = "không ăn").
        Self.closeTransientPanels()

        lastCaptureID += 1
        let id = lastCaptureID
        preparingID = id
        DispatchQueue.main.asyncAfter(deadline: .now() + captureTimeout) { [weak self] in
            guard let self, self.preparingID == id else { return }
            bowLog("[Screenshot] ScreenCaptureKit không trả ảnh sau \(self.captureTimeout)s — bỏ phiên.")
            self.preparingID = nil
            Task { await DisplayCaptureCache.screenCaptureKit.forget() }   // lần sau liệt kê lại
            ToastHUD.show("CHỤP MÀN HÌNH KHÔNG PHẢN HỒI — BẤM LẠI")
        }
        let capture = self.capture
        let startedAt = CACurrentMediaTime()
        let panelWait = OwnOverlays.panelWait()
        Task { @MainActor [weak self] in
            do {
                if panelWait > 0 { try await Task.sleep(for: .seconds(panelWait)) }
                let image = try await capture(
                    displayID, Int(frame.width * scale), Int(frame.height * scale)
                )
                // Phiên đã bị bỏ vì quá hạn (người dùng có thể đã chụp phiên mới).
                guard let self, self.preparingID == id else { return }
                self.preparingID = nil
                self.presentOverlay(screenshot: image, screenFrame: frame)
                bowLog("[Screenshot] Overlay hiện sau \(Int((CACurrentMediaTime() - startedAt) * 1000))ms.")
            } catch {
                guard let self, self.preparingID == id else { return }
                self.preparingID = nil
                bowLog("[Screenshot] Chụp màn hình thất bại: \(error)")
                ToastHUD.show("CHỤP MÀN HÌNH THẤT BẠI")
            }
        }
    }

    /// Chụp một display ra CGImage full-resolution (dùng lại danh sách màn hình đã nhớ).
    nonisolated static func captureDisplay(
        _ displayID: CGDirectDisplayID, pixelWidth: Int, pixelHeight: Int
    ) async throws -> CGImage {
        try await DisplayCaptureCache.screenCaptureKit.capture(
            displayID, pixelWidth: pixelWidth, pixelHeight: pixelHeight,
            ownOverlayOnScreen: await OwnOverlays.mayBeOnScreen()
        )
    }

    // MARK: - Overlay

    private func presentOverlay(screenshot: CGImage, screenFrame: NSRect) {
        teardownOverlay()  // không bao giờ để 2 overlay chồng nhau
        // Panel mở ra TRONG LÚC chờ ảnh (bấm icon menu bar khi ScreenCaptureKit chậm)
        // lọt qua lần đóng ở beginCapture: overlay giật key -> panel tự đóng bằng
        // NSApp.hide ngay khi overlay vừa hiện. Đóng lại trước khi hiện overlay.
        Self.closeTransientPanels()
        // Đang ở panel của chính Bow Go (vừa bị đóng ở beginCapture) thì "app trước"
        // là Bow Go — trả focus về đó là kẹt. Để nil -> dismiss dùng NSApp.hide.
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        // Tỉ lệ pixel-ảnh / điểm-view tính từ ảnh THẬT trả về (không giả định 2x).
        let imageScale = CGFloat(screenshot.width) / screenFrame.width

        let view = ScreenshotOverlayView(
            screenshot: screenshot,
            viewSize: screenFrame.size,
            onAction: { [weak self] action, sel, annotations in
                self?.finish(action: action, screenshot: screenshot,
                             selection: sel, annotations: annotations, scale: imageScale)
            },
            onCancel: { [weak self] in self?.dismiss() }
        )

        let window = ScreenshotOverlayWindow(
            contentRect: screenFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.contentView = CrosshairHostingView(rootView: view)
        window.setFrame(screenFrame, display: true)
        window.level = .screenSaver
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.isOpaque = true
        window.hasShadow = false
        window.backgroundColor = .black
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isReleasedWhenClosed = false  // ARC giữ vòng đời -> close() an toàn

        overlayWindow = window
        overlayShownAt = CACurrentMediaTime()
        OwnOverlays.shown()
        // KHÔNG NSApp.activate: từ macOS 14 hệ thống được quyền từ chối (overlay hiện mà
        // Esc/Enter không ăn), và app đang dùng mất focus rồi phải giành lại. Panel
        // nonactivating nhận phím ngay mà app kia vẫn ở phía trước.
        window.orderFrontRegardless()
        window.makeKey()
        onOverlayVisible?(true)

        // Panel khác (bảng ký hiệu, AI…) giật key thì Esc không còn tới overlay, và
        // NSApp.hide khi panel đó đóng giấu luôn overlay mà `overlayWindow` vẫn giữ
        // -> lần kích hoạt sau ảnh đông cứng hiện lại. Mất key / app bị ẩn = huỷ phiên.
        let center = NotificationCenter.default
        let watched: [(Notification.Name, AnyObject?)] = [
            (NSWindow.didResignKeyNotification, window),
            (NSApplication.didHideNotification, nil),
        ]
        overlayObservers = watched.map { name, object in
            // Chỉ gỡ overlay, KHÔNG trả focus như dismiss(): panel vừa giật key cần
            // giữ focus, kéo app cũ lên lúc này sẽ đóng luôn panel đó.
            // Gỡ ở vòng lặp SAU: mất key vì NSApp.hide thì thông báo tới GIỮA lúc hide,
            // AppKit đã ghi overlay vào danh sách hiện-lại-khi-unhide nên orderOut/close
            // lúc đó không ăn -> overlay mồ côi mang ảnh CŨ tự hiện lại mỗi lần kích hoạt.
            center.addObserver(forName: name, object: object, queue: .main) { [weak self, weak window] _ in
                DispatchQueue.main.async { [weak self, weak window] in
                    MainActor.assumeIsolated {
                        guard let self, let window, self.overlayWindow === window else { return }
                        self.teardownOverlay()
                        self.previousApp = nil
                    }
                }
            }
        }
    }

    private var overlayObservers: [NSObjectProtocol] = []

    /// Đóng các panel tạm của Bow Go mà không gọi NSApp.hide (xem beginCapture).
    private static func closeTransientPanels() {
        if SymbolPickerWindow.shared != nil || StickerPickerWindow.shared != nil
            || AIResultWindow.shared != nil || ClipboardHistoryWindow.shared != nil
            || LiveTextWindow.shared != nil {
            OwnOverlays.panelClosed()
        }
        PixelMenuWindow.closeAll(restoreFocus: false)
        SymbolPickerWindow.shared?.close(restoreFocus: false)
        StickerPickerWindow.shared?.close(restoreFocus: false)
        AIResultWindow.shared?.close(restoreFocus: false)
        if let w = ClipboardHistoryWindow.shared {
            NotificationCenter.default.removeObserver(w)   // tránh handleResignKey -> hide
            w.orderOut(nil)
            ClipboardHistoryWindow.shared = nil
        }
        if let w = LiveTextWindow.shared {
            NotificationCenter.default.removeObserver(w)
            w.orderOut(nil)
            LiveTextWindow.shared = nil
        }
    }

    /// Gỡ hẳn overlay khỏi màn hình. `close()` (không chỉ `orderOut`) để chắc chắn
    /// WindowServer bỏ cửa sổ, kể cả khi còn tham chiếu nào đó giữ nó lại.
    private func teardownOverlay() {
        guard let window = overlayWindow else { return }
        overlayWindow = nil
        overlayObservers.forEach(NotificationCenter.default.removeObserver)
        overlayObservers = []
        window.orderOut(nil)
        window.close()
        OwnOverlays.removed()
        onOverlayVisible?(false)
    }

    private func dismiss() {
        teardownOverlay()
        // Trả focus cho app trước đó (không NSApp.hide để toast còn hiện được). App đó vẫn
        // ở phía trước, nhưng bàn phím thì overlay vừa giữ: không trả rõ ràng, AppKit có
        // thể chuyển phím sang cửa sổ khác của Bow Go (vd chat AI đang mở).
        if let app = previousApp, app.isTerminated == false {
            app.activate()
        } else {
            NSApp.hide(nil)
        }
        previousApp = nil
    }

    // MARK: - Kết thúc phiên chụp

    private func finish(action: ScreenshotAction, screenshot: CGImage,
                        selection: CGRect, annotations: [Annotation], scale: CGFloat) {
        // Toạ độ view (điểm) -> pixel ảnh. Gốc trên-trái ở CẢ HAI hệ (CGImage
        // cropping cũng tính từ góc trên-trái) nên không cần lật trục ở bước này.
        let pixelRect = CGRect(
            x: selection.minX * scale, y: selection.minY * scale,
            width: selection.width * scale, height: selection.height * scale
        ).integral
        guard let crop = screenshot.cropping(to: pixelRect) else {
            dismiss()
            return
        }

        // Hai nhánh này mở cửa sổ thường (chữ trong ảnh, hộp lưu file) -> kích hoạt Bow Go
        // ngay khi overlay còn giữ bàn phím, để cửa sổ đó nhận phím.
        if action != .copy { NSApp.activate(ignoringOtherApps: true) }

        switch action {
        case .ocr:
            // Mở cửa sổ bôi-đen-chữ kiểu Preview (Live Text) trên vùng vừa chọn —
            // trỏ vào chữ để copy đúng đoạn cần. Đóng overlay nhưng GIỮ previousApp
            // để trả focus sau khi cửa sổ Live Text đóng.
            teardownOverlay()
            let prev = previousApp
            previousApp = nil
            let image = NSImage(cgImage: crop, size: selection.size)
            LiveTextWindow.present(image: image) {
                if let app = prev, app.isTerminated == false {
                    app.activate()
                } else {
                    NSApp.hide(nil)
                }
            }

        case .copy:
            let image = ScreenshotRenderer.render(
                crop: crop, annotations: annotations, selection: selection, scale: scale
            )
            dismiss()
            guard let image else { return }
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.writeObjects([image])
            // Lịch sử Clipboard (nếu bật) tự bắt ảnh này qua vòng poll pasteboard.
            ToastHUD.show("ĐÃ COPY ẢNH VÀO CLIPBOARD")

        case .save:
            let image = ScreenshotRenderer.render(
                crop: crop, annotations: annotations, selection: selection, scale: scale
            )
            teardownOverlay()
            guard let image else { return }
            saveToFile(image)
        }
    }

    private func saveToFile(_ image: NSImage) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd 'lúc' HH.mm.ss"
        panel.nameFieldStringValue = "Chụp màn hình \(stamp.string(from: Date())).png"
        panel.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)

        let saved: Bool
        if panel.runModal() == .OK, let url = panel.url,
           let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            saved = (try? png.write(to: url)) != nil
        } else {
            saved = false
        }

        if let app = previousApp, app.isTerminated == false {
            app.activate()
        } else {
            NSApp.hide(nil)
        }
        previousApp = nil
        if saved { ToastHUD.show("ĐÃ LƯU ẢNH") }
    }

    // MARK: - Quyền

    private func showPermissionAlert() {
        PixelAlertWindow.present(
            title: "Cần quyền Ghi màn hình",
            message: """
            Tính năng chụp màn hình cần quyền "Screen Recording" (Ghi màn hình) — quyền riêng, ngoài 2 quyền gõ phím đã cấp.

              1. Bấm "Mở System Settings" rồi BẬT Bow Go trong danh sách.
              2. macOS sẽ đề nghị mở lại app — chọn "Quit & Reopen".
              3. Nhấn lại phím tắt chụp màn hình.
            """,
            buttons: [
                PixelAlertButton("ĐỂ SAU", kind: .normal) {},
                PixelAlertButton("MỞ SYSTEM SETTINGS", kind: .primary) {
                    Permissions.openSettings(.screenRecording)
                },
            ]
        )
    }

}

// MARK: - Toast HUD dùng chung

/// HUD nhỏ giữa-dưới màn hình, tự biến mất — xác nhận đã copy/lưu xong.
/// Dùng chung cho chụp màn hình + OCR ảnh trong lịch sử Clipboard.
@MainActor
enum ToastHUD {
    private static var panel: NSPanel?

    static func show(_ message: String, duration: TimeInterval = 1.8) {
        if let panel {
            panel.orderOut(nil)
            OwnOverlays.removed()
        }

        let host = NSHostingView(rootView: ScreenshotToastView(message: message))
        host.frame.size = host.fittingSize

        let toast = NSPanel(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        toast.contentView = host
        toast.level = .statusBar
        toast.backgroundColor = .clear
        toast.isOpaque = false
        toast.hasShadow = false
        toast.ignoresMouseEvents = true
        toast.hidesOnDeactivate = false

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let f = screen?.visibleFrame {
            toast.setFrameOrigin(NSPoint(
                x: f.midX - host.fittingSize.width / 2,
                y: f.minY + 60
            ))
        }

        toast.orderFrontRegardless()
        panel = toast
        OwnOverlays.shown()

        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            guard panel === toast else { return }
            toast.orderOut(nil)
            panel = nil
            OwnOverlays.removed()
        }
    }
}

// MARK: - Cửa sổ overlay

/// Cửa sổ borderless phải tự nhận key để bắt Esc/Enter + gõ chữ chú thích.
private final class ScreenshotOverlayWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// HostingView đổi con trỏ thành crosshair trong lúc chọn vùng.
private final class CrosshairHostingView<Content: View>: NSHostingView<Content> {
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .crosshair)
    }

    /// Cursor rect chỉ chắc ăn khi app active, mà overlay cố ý không kích hoạt Bow Go ->
    /// đặt lại theo chuyển động chuột (.cursorUpdate không đi được với .activeAlways).
    /// Chỉ thay mũi tên thường: trên ô nhập chữ con trỏ soạn thảo phải giữ nguyên.
    private lazy var cursorArea = NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved], owner: self
    )

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if !trackingAreas.contains(cursorArea) { addTrackingArea(cursorArea) }
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        if NSCursor.current == .arrow { NSCursor.crosshair.set() }
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if NSCursor.current == .arrow { NSCursor.crosshair.set() }
    }
}

// MARK: - Toast view

private struct ScreenshotToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.pixelHead(8))
            .foregroundColor(Color(hex: 0xF0E8CE))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(hex: 0x243524))
            .overlay(Rectangle().strokeBorder(Color(hex: 0x0E1A0C), lineWidth: 2))
            .fixedSize()
    }
}

// MARK: - Render ảnh cuối (crop + chú thích)

enum ScreenshotRenderer {

    /// Vẽ chú thích lên ảnh đã crop, trả về NSImage kích thước pixel gốc.
    /// Toạ độ chú thích ở hệ VIEW (điểm, gốc trên-trái) -> đổi sang hệ CG của ảnh
    /// (pixel, gốc dưới-trái): dời theo góc vùng chọn, nhân `scale`, lật trục y.
    static func render(crop: CGImage, annotations: [Annotation],
                       selection: CGRect, scale: CGFloat) -> NSImage? {
        let w = crop.width
        let h = crop.height
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: w, height: h)  // 1 điểm = 1 pixel

        guard let gctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gctx
        defer { NSGraphicsContext.restoreGraphicsState() }

        let ctx = gctx.cgContext
        ctx.interpolationQuality = .high
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)))

        // Điểm view -> pixel CG (lật y).
        func px(_ p: CGPoint) -> CGPoint {
            CGPoint(x: (p.x - selection.minX) * scale,
                    y: (selection.maxY - p.y) * scale)
        }

        ctx.setLineWidth(3 * scale)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for a in annotations {
            ctx.setStrokeColor(a.color.nsColor.cgColor)
            switch a.tool {
            case .pen:
                guard a.points.count >= 2 else { continue }
                ctx.beginPath()
                ctx.move(to: px(a.points[0]))
                for p in a.points.dropFirst() { ctx.addLine(to: px(p)) }
                ctx.strokePath()

            case .arrow:
                guard a.points.count == 2 else { continue }
                let s = px(a.points[0])
                let e = px(a.points[1])
                let angle = atan2(e.y - s.y, e.x - s.x)
                let len = 14 * scale
                ctx.beginPath()
                ctx.move(to: s)
                ctx.addLine(to: e)
                for delta in [CGFloat.pi * 5 / 6, -CGFloat.pi * 5 / 6] {
                    ctx.move(to: e)
                    ctx.addLine(to: CGPoint(x: e.x + len * cos(angle + delta),
                                            y: e.y + len * sin(angle + delta)))
                }
                ctx.strokePath()

            case .rect:
                guard a.points.count == 2 else { continue }
                let p1 = px(a.points[0])
                let p2 = px(a.points[1])
                ctx.stroke(CGRect(x: min(p1.x, p2.x), y: min(p1.y, p2.y),
                                  width: abs(p1.x - p2.x), height: abs(p1.y - p2.y)))

            case .text:
                let font = NSFont(name: Pixel.body, size: screenshotTextSize * scale)
                    ?? NSFont.systemFont(ofSize: screenshotTextSize * scale, weight: .medium)
                let attr = NSAttributedString(string: a.text, attributes: [
                    .font: font,
                    .foregroundColor: a.color.nsColor,
                ])
                // origin là góc TRÊN-trái của chữ -> draw(at:) cần góc DƯỚI-trái.
                let top = px(a.origin)
                attr.draw(at: NSPoint(x: top.x, y: top.y - attr.size().height))
            }
        }

        // Vẽ xong theo pixel; giờ mới gắn kích thước ĐIỂM thật (pixel / scale) — giữ
        // 1 điểm = 1 pixel thì trên Retina ảnh dán ra to gấp đôi vùng đã chọn.
        rep.size = NSSize(width: CGFloat(w) / scale, height: CGFloat(h) / scale)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}
