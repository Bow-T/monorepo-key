// ClipboardThumbnail.swift
// ------------------------
// Ảnh thu nhỏ trong danh sách lịch sử clipboard. Nạp nguyên ảnh gốc (ảnh chụp Retina
// ~20ms mỗi tấm) ngay trong `body` thì mỗi lần rê chuột / cuộn / gõ tìm kiếm đều nạp lại
// mọi ảnh đang thấy -> danh sách giật. Ở đây giải mã bản nhỏ ở nền, một lần mỗi file.

import ImageIO
import os
import SwiftUI

enum ThumbnailCache {
    /// Đủ nét cho ô 28pt @2x kể cả ảnh rất dài bị cắt giữa.
    static let maxPixels = 160

    /// File ảnh đặt tên theo UUID và không bao giờ bị sửa -> khoá theo đường dẫn là đủ.
    /// Không dùng NSCache: nó tự xoá lúc nào tuỳ ý, danh sách lại nháy ô trống.
    private static let store = OSAllocatedUnfairLock(initialState: [String: CGImage]())

    /// Trần số ảnh nhớ (~100KB/ảnh). Quá thì bỏ hết — ảnh đang xem tự nạp lại ở nền.
    private static let limit = 200

    static func cached(_ path: String) -> CGImage? { store.withLock { $0[path] } }

    static func load(_ path: String) -> CGImage? {
        if let hit = cached(path) { return hit }
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
              ] as CFDictionary) else { return nil }
        store.withLock {
            if $0.count >= limit { $0.removeAll() }
            $0[path] = image
        }
        return image
    }
}

struct ClipboardThumbnail: View {
    let path: String
    let placeholder: Color
    @State private var loaded: CGImage?

    var body: some View {
        ZStack {
            if let image = loaded ?? ThumbnailCache.cached(path) {
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill)
            } else {
                placeholder
                Image(systemName: "photo").font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary)
            }
        }
        .task(id: path) {
            loaded = await Task.detached(priority: .userInitiated) { ThumbnailCache.load(path) }.value
        }
    }
}
