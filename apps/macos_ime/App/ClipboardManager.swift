// ClipboardManager.swift
// --------------------
// Quản lý lịch sử clipboard:
//   - Theo dõi sự thay đổi của NSPasteboard.general bằng Timer.
//   - Bỏ qua dữ liệu nhạy cảm từ các trình quản lý mật khẩu (1Password, Bitwarden, v.v.).
//   - Bỏ qua các kiểu pasteboard nhạy cảm (transient, concealed).
//   - Giới hạn số mục tối đa.
//   - Ghi/đọc lịch sử ra file JSON dùng chung chứa text, appName và timestamp.

import AppKit
import Foundation

struct ClipboardEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let text: String
    let appName: String
    let timestamp: Date
    /// Đường dẫn file ảnh PNG trên đĩa (nil nếu mục này là text).
    /// Ảnh lưu ra file thay vì nhồi raw bytes vào JSON để tránh phình lịch sử.
    var imagePath: String?

    var isImage: Bool { imagePath != nil }

    // Decode tương thích ngược: file lịch sử cũ không có khoá imagePath.
    enum CodingKeys: String, CodingKey {
        case id, text, appName, timestamp, imagePath
    }

    init(id: UUID, text: String, appName: String, timestamp: Date, imagePath: String? = nil) {
        self.id = id
        self.text = text
        self.appName = appName
        self.timestamp = timestamp
        self.imagePath = imagePath
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        text = try c.decode(String.self, forKey: .text)
        appName = try c.decode(String.self, forKey: .appName)
        timestamp = try c.decode(Date.self, forKey: .timestamp)
        imagePath = try c.decodeIfPresent(String.self, forKey: .imagePath)
    }
}

@MainActor
final class ClipboardManager {
    static let shared = ClipboardManager()

    private var timer: Timer?
    private var lastChangeCount: Int
    private(set) var history: [ClipboardEntry] = []

    var limit = 40
    var enabled = true

    private static var defaultDirectory: URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!
        return appSupport.appendingPathComponent("BowGo", isDirectory: true)
    }

    private let bowGoDir: URL
    private let watched: NSPasteboard

    private var historyFileURL: URL {
        bowGoDir.appendingPathComponent("clipboard_history.json")
    }

    /// Thư mục chứa ảnh đã copy (mỗi ảnh một file PNG theo UUID của entry).
    private var imagesDir: URL {
        bowGoDir.appendingPathComponent("clipboard_images", isDirectory: true)
    }

    /// Test truyền thư mục tạm + pasteboard riêng để không đụng lịch sử thật.
    init(directory: URL = ClipboardManager.defaultDirectory, pasteboard: NSPasteboard = .general) {
        bowGoDir = directory
        watched = pasteboard
        lastChangeCount = pasteboard.changeCount
        loadHistory()
    }

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkClipboard()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Đang tự ⌘C để đọc vùng chọn -> timer không được ghi nội dung tạm vào lịch sử
    /// (vòng chờ ⌘C bơm run loop nên timer vẫn chạy giữa chừng).
    private var readingSelection = false

    /// ⌘C để lấy vùng chọn ở app phía trước (chờ tối đa ~0.4s). Nội dung tạm và lần
    /// khôi phục KHÔNG vào lịch sử. Không chép được gì thì trả clipboard cũ (chỉ khi
    /// ⌘C thực sự đã đổi nó); chép được thì trả lại khi `restoreAfter`.
    func copySelection(restoreAfter: Bool) -> String? {
        let pasteboard = NSPasteboard.general
        let savedItems = Self.snapshot(pasteboard)

        readingSelection = true
        defer {
            readingSelection = false
            lastChangeCount = pasteboard.changeCount
        }
        let before = pasteboard.changeCount
        KeyOutput.simulateCopy()

        // ⌘C là bất đồng bộ — chờ pasteboard đổi rồi mới đọc.
        let deadline = Date().addingTimeInterval(0.4)
        while pasteboard.changeCount == before, Date() < deadline {
            // Bơm run loop để không chặn cứng main thread trong lúc chờ.
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
        let changed = pasteboard.changeCount != before
        let text = changed ? pasteboard.string(forType: .string) : nil

        let ok = !(text?.isEmpty ?? true)
        if changed, !savedItems.isEmpty, !ok || restoreAfter {
            pasteboard.clearContents()
            pasteboard.writeObjects(savedItems)
        }
        return ok ? text : nil
    }

    /// Dán `text` vào app phía trước bằng ⌘V rồi TRẢ LẠI clipboard cũ nguyên vẹn
    /// (kể cả file / chữ có định dạng). Nội dung tạm và lần trả lại không vào lịch sử.
    func pasteKeepingClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        let savedItems = Self.snapshot(pasteboard)
        readingSelection = true
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        KeyOutput.simulatePaste()
        // Chờ app đích đọc xong mới trả — trả sớm thì nó dán nhầm nội dung cũ.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in
            pasteboard.clearContents()
            if !savedItems.isEmpty { pasteboard.writeObjects(savedItems) }
            lastChangeCount = pasteboard.changeCount
            readingSelection = false
        }
    }

    /// Sao lưu toàn bộ item hiện có để khôi phục nguyên vẹn (kể cả ảnh/định dạng).
    private static func snapshot(_ pasteboard: NSPasteboard) -> [NSPasteboardItem] {
        pasteboard.pasteboardItems?.compactMap { item -> NSPasteboardItem? in
            let copy = NSPasteboardItem()
            var wroteAny = false
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type); wroteAny = true }
            }
            return wroteAny ? copy : nil
        } ?? []
    }

    func checkClipboard() {
        guard enabled, !readingSelection else { return }
        let pasteboard = watched
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        // 1. Kiểm tra ứng dụng nhạy cảm (password managers) đang active
        var appName = "System"
        if let frontApp = NSWorkspace.shared.frontmostApplication {
            appName = frontApp.localizedName ?? "Unknown"
            let bundleId = frontApp.bundleIdentifier ?? ""
            let sensitiveBundles = [
                "com.agilebits.onepassword",
                "com.bitwarden.desktop",
                "com.dashlane.dashlane",
                "com.elpass.elpass",
                "com.keepersecurity.Keeper",
                "org.keepassxc.keepassxc",
                "com.apple.keychainaccess"
            ]
            if sensitiveBundles.contains(where: { bundleId.lowercased().contains($0) }) {
                return
            }
        }

        // 2. Kiểm tra các kiểu dữ liệu transient/concealed của pasteboard
        let types = pasteboard.types ?? []
        let ignoredTypes = [
            "org.nspasteboard.TransientType",
            "org.nspasteboard.ConcealedType",
            "org.nspasteboard.AutoGeneratedType",
            "com.agilebits.onepassword",
            "de.petermaurer.TransientPasteboardType"
        ]
        let containsSensitiveType = types.map { $0.rawValue }.contains { type in
            ignoredTypes.contains { ignored in type.contains(ignored) }
        }
        if containsSensitiveType {
            return
        }

        // 3. Đọc dữ liệu text (ưu tiên — copy text đôi khi kèm cả ảnh RTF)
        if let text = pasteboard.string(forType: .string),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Bỏ qua các đoạn text quá lớn (> 10,000 ký tự) để tránh tốn RAM
            guard text.count < 10000 else { return }
            addEntry(text, appName: appName)
            return
        }

        // 4. Không có text -> thử đọc ẢNH (chụp màn hình / copy ảnh).
        // Ưu tiên PNG, sau đó TIFF (định dạng chụp màn hình macOS hay dùng).
        if let png = pasteboard.data(forType: .png) {
            addImage(appName: appName) { png }
        } else if let tiff = pasteboard.data(forType: .tiff) {
            addImage(appName: appName) {
                NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
            }
        }
    }

    private func addEntry(_ text: String, appName: String) {
        // Nếu đã tồn tại trong lịch sử, xoá phần tử cũ để đẩy bản mới lên đầu
        if let index = history.firstIndex(where: { !$0.isImage && $0.text == text }) {
            history.remove(at: index)
        }

        let newEntry = ClipboardEntry(id: UUID(), text: text, appName: appName, timestamp: Date())
        history.insert(newEntry, at: 0)
        enforceLimit()
        saveHistory()
    }

    /// Lượt lưu ảnh đang chạy — lượt sau chờ lượt trước để so trùng đúng.
    private(set) var imageTask: Task<Void, Never>?
    /// Tăng khi xoá hết lịch sử: ảnh đang xử lý dở lúc đó không được chui lại vào.
    private var historyGeneration = 0

    /// Lưu ảnh ra file PNG rồi thêm một mục ảnh vào đầu lịch sử. Đổi TIFF -> PNG, so
    /// trùng và ghi đĩa chạy NGOÀI main: ảnh chụp cỡ Retina mất cỡ 0,1 giây, làm trên
    /// main là menu, cửa sổ và toast khựng đúng lúc vừa bấm COPY.
    private func addImage(appName: String, png: @escaping @Sendable () -> Data?) {
        let previous = imageTask
        let generation = historyGeneration
        let dir = imagesDir
        let copiedAt = Date()
        imageTask = Task { [weak self] in
            await previous?.value
            guard let known = self?.history.compactMap(\.imagePath) else { return }
            let stored = await Task.detached(priority: .utility) {
                png().flatMap { Self.storeImage($0, in: dir, known: known) }
            }.value
            guard let self, let stored else { return }
            guard generation == self.historyGeneration, self.enabled else {
                if stored.isNew { try? FileManager.default.removeItem(atPath: stored.path) }
                return
            }
            let entry: ClipboardEntry
            if let index = self.history.firstIndex(where: { $0.imagePath == stored.path }) {
                entry = self.history.remove(at: index)
            } else if stored.isNew {
                // text dùng làm nhãn hiển thị/tìm kiếm cho mục ảnh.
                entry = ClipboardEntry(
                    id: stored.id, text: "[Hình ảnh]", appName: appName,
                    timestamp: copiedAt, imagePath: stored.path
                )
            } else {
                return   // ảnh trùng vừa bị xoá khỏi lịch sử
            }
            // Mục copy SAU ảnh này (trong lúc nó còn xử lý) phải nằm trên nó.
            let newer = self.history.prefix { $0.timestamp > copiedAt }.count
            self.history.insert(entry, at: newer)
            self.enforceLimit()
            self.saveHistory()
        }
    }

    /// Ghi `png` thành file mới, hoặc trả về ảnh đã có y hệt (dán lại sticker, chọn lại từ
    /// lịch sử…) để đẩy mục cũ lên đầu thay vì thêm một bản nữa.
    private nonisolated static func storeImage(
        _ png: Data, in dir: URL, known: [String]
    ) -> (id: UUID, path: String, isNew: Bool)? {
        let id = UUID()
        // So kích thước file trước để khỏi đọc mọi ảnh.
        if let same = known.first(where: { path in
            let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int
            return size == png.count && FileManager.default.contents(atPath: path) == png
        }) {
            return (id, same, false)
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent("\(id.uuidString).png")
        guard (try? png.write(to: fileURL, options: .atomic)) != nil else { return nil }
        return (id, fileURL.path, true)
    }

    /// Cắt lịch sử về `limit`, xoá kèm file ảnh của các mục bị loại.
    private func enforceLimit() {
        guard history.count > limit else { return }
        let dropped = history[limit...]
        for entry in dropped { deleteImageFile(for: entry) }
        history = Array(history.prefix(limit))
    }

    /// Xoá file ảnh trên đĩa của một entry (nếu có).
    private func deleteImageFile(for entry: ClipboardEntry) {
        guard let path = entry.imagePath else { return }
        try? FileManager.default.removeItem(atPath: path)
    }

    func clearHistory() {
        historyGeneration += 1
        for entry in history { deleteImageFile(for: entry) }
        history.removeAll()
        saveHistory()
    }

    /// Xoá một mục lẻ khỏi lịch sử (dùng cho phím Delete trong cửa sổ lịch sử).
    func removeEntry(id: UUID) {
        if let entry = history.first(where: { $0.id == id }) {
            deleteImageFile(for: entry)
        }
        history.removeAll { $0.id == id }
        saveHistory()
    }

    private func loadHistory() {
        guard let data = try? Data(contentsOf: historyFileURL) else { return }
        if let loaded = try? JSONDecoder().decode([ClipboardEntry].self, from: data) {
            self.history = loaded
        } else {
            // Nếu decode kiểu mới lỗi (do định dạng cũ là [String]), reset
            self.history = []
        }
    }

    private func saveHistory() {
        let url = historyFileURL
        let dir = url.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        guard let data = try? JSONEncoder().encode(history) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
