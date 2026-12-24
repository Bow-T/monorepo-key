// ClipboardImageTests.swift
// -------------------------
// Copy ảnh vào lịch sử clipboard: đổi TIFF -> PNG, so trùng, ghi đĩa từng chạy trên main
// (ảnh Retina ~0,1s) nên app khựng đúng lúc bấm COPY. Giờ chạy nền — test giữ kết quả
// cuối như cũ. Dùng thư mục tạm + pasteboard riêng, không đụng lịch sử thật.

import AppKit
import Testing
@testable import BowGoApp

@MainActor
@Suite("Lịch sử clipboard: ảnh xử lý ngoài main", .serialized)
struct ClipboardImageTests {

    private let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("bowgo-clip-\(UUID().uuidString)", isDirectory: true)
    private let pasteboard = NSPasteboard(name: .init("bowgo-test-\(UUID().uuidString)"))

    private func tiff(_ color: NSColor, width: Int = 400, height: Int = 200) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.tiffRepresentation!
    }

    private func copy(_ data: Data, _ m: ClipboardManager) {
        pasteboard.clearContents()
        pasteboard.setData(data, forType: .tiff)
        m.checkClipboard()
    }

    private func files() -> [String] {
        (try? FileManager.default.contentsOfDirectory(
            atPath: dir.appendingPathComponent("clipboard_images").path)) ?? []
    }

    @Test("main không chờ: checkClipboard trả về trước, ảnh PNG vào lịch sử sau")
    func imageIsStoredOffMain() async throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = ClipboardManager(directory: dir, pasteboard: pasteboard)
        copy(tiff(.red), m)
        #expect(m.history.isEmpty, "xử lý xong ngay trong lời gọi = đang chặn main")
        await m.imageTask?.value

        let path = try #require(m.history.first?.imagePath)
        #expect(try Data(contentsOf: URL(fileURLWithPath: path)).starts(with: [0x89, 0x50, 0x4E, 0x47]))
        // Mở lại app vẫn thấy mục ảnh.
        #expect(ClipboardManager(directory: dir, pasteboard: pasteboard).history.first?.imagePath == path)
    }

    @Test("copy dồn A, B, A: không nhân bản, A lên đầu")
    func duplicateMovesToTop() async throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = ClipboardManager(directory: dir, pasteboard: pasteboard)
        for color: NSColor in [.red, .blue, .red] { copy(tiff(color), m) }
        await m.imageTask?.value
        #expect(m.history.count == 2)
        #expect(files().count == 2)
        // A vào trước nên id của A khác mục còn lại; A phải ở đầu.
        let top = try #require(m.history.first?.imagePath)
        let rep = try #require(NSBitmapImageRep(data: Data(contentsOf: URL(fileURLWithPath: top))))
        #expect(try #require(rep.colorAt(x: 5, y: 5)).redComponent > 0.8)
    }

    @Test("copy ảnh rồi copy chữ ngay: chữ (mới hơn) vẫn ở đầu")
    func textCopiedWhileImageProcessingStaysOnTop() async {
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = ClipboardManager(directory: dir, pasteboard: pasteboard)
        copy(tiff(.red), m)
        pasteboard.clearContents()
        pasteboard.setString("chữ mới", forType: .string)
        m.checkClipboard()
        await m.imageTask?.value
        #expect(m.history.count == 2)
        #expect(m.history.first?.text == "chữ mới")
    }

    @Test("xoá hết lịch sử lúc ảnh đang xử lý: ảnh không chui lại vào, không để rác")
    func clearDuringProcessing() async {
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = ClipboardManager(directory: dir, pasteboard: pasteboard)
        copy(tiff(.green), m)
        m.clearHistory()
        await m.imageTask?.value
        #expect(m.history.isEmpty)
        #expect(files().isEmpty)
    }

    @Test("thumbnail nhỏ, đúng tỉ lệ, và chỉ giải mã một lần mỗi file")
    func thumbnailIsSmallAndCached() async throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = ClipboardManager(directory: dir, pasteboard: pasteboard)
        copy(tiff(.red, width: 1600, height: 800), m)
        await m.imageTask?.value
        let path = try #require(m.history.first?.imagePath)
        #expect(ThumbnailCache.cached(path) == nil)
        let image = try #require(ThumbnailCache.load(path))
        #expect(image.width == ThumbnailCache.maxPixels)
        #expect(image.height == ThumbnailCache.maxPixels / 2)
        #expect(ThumbnailCache.cached(path) === image)
        #expect(ThumbnailCache.load("/khong/co/file.png") == nil)
    }
}
