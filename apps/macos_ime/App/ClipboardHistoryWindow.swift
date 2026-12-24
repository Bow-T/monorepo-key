// ClipboardHistoryWindow.swift
// ----------------------------
// Overlay panel hiển thị lịch sử clipboard bằng SwiftUI, kèm hệ thiết kế dùng chung cho
// mọi cửa sổ của bộ gõ, kiểu GUILDHALL (khớp app_theme.dart của app cài đặt):
//   - Nền giấy ấm / than ấm theo sáng-tối của hệ thống, một màu nhấn xanh chanh.
//   - Bo góc, viền mảnh 1pt, bóng mềm của cửa sổ. Chữ hệ thống, không viết HOA cả câu.

import SwiftUI
import AppKit

// MARK: - Design tokens (đồng bộ app_theme.dart)

/// Màu + hình học dùng chung. Giữ tên `Pixel` cho đỡ xáo trộn mọi nơi gọi.
enum Pixel {
    // Hình học
    static let line: CGFloat = 1
    static let windowRadius: CGFloat = 14
    static let radius: CGFloat = 8
    static let smallRadius: CGFloat = 6

    // Màu không đổi theo sáng/tối. Xanh chanh rất sáng: chữ trên nó luôn là `onAccent`,
    // còn chữ / icon xanh trên nền thường thì dùng `Tokens.accentText`.
    static let accent   = Color(hex: 0xB8F03C)
    static let onAccent = Color(hex: 0x1B1B18)
    static let red      = Color(hex: 0xC63D2A)

    struct Tokens {
        let panel: Color
        let inset: Color
        let selected: Color
        /// Ô đang chọn trong nhóm phân đoạn: nổi hơn nền `inset`.
        let segment: Color
        let outline: Color
        let textPrimary: Color
        let textSecondary: Color
        let textMuted: Color
        let accentText: Color
        let dangerText: Color
    }

    static let light = Tokens(
        panel:      Color(hex: 0xFAF9F5),
        inset:      Color(hex: 0xECEAE3),
        selected:   Color(hex: 0xDFDDD3),
        segment:    .white,
        outline:    Color(hex: 0xD9D6CA),
        textPrimary: Color(hex: 0x1B1B18),
        textSecondary: Color(hex: 0x4A483F),
        textMuted:  Color(hex: 0x66645A),
        accentText: Color(hex: 0x3F6B0B),
        dangerText: Color(hex: 0xB83222)
    )

    static let dark = Tokens(
        panel:      Color(hex: 0x1E1E1B),
        inset:      Color(hex: 0x2A2A26),
        selected:   Color(hex: 0x3A3933),
        segment:    Color(hex: 0x4A4942),
        outline:    Color(hex: 0x3D3C36),
        textPrimary: Color(hex: 0xF3F1E9),
        textSecondary: Color(hex: 0xCBC8BC),
        textMuted:  Color(hex: 0xA19E91),
        accentText: Color(hex: 0xB8F03C),
        dangerText: Color(hex: 0xF0806E)
    )

    static func tokens(for scheme: ColorScheme) -> Tokens {
        scheme == .dark ? dark : light
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red:   Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue:  Double(hex & 0xFF) / 255
        )
    }
}

// MARK: - Khối dùng chung

extension View {
    /// Nền bo góc + viền mảnh — mọi nút, ô nhập, thẻ đều đi qua đây.
    func surface(_ fill: Color, border: Color = .clear, radius: CGFloat = Pixel.radius) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(fill, in: shape)
            .overlay(shape.strokeBorder(border, lineWidth: Pixel.line))
    }
}

/// Khung cửa sổ: nền phẳng bo góc, viền mảnh. Bóng do NSPanel vẽ (`hasShadow`).
struct PixelPanel<Content: View>: View {
    let tokens: Pixel.Tokens
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Pixel.windowRadius, style: .continuous)
        content()
            .background(tokens.panel)
            .clipShape(shape)
            .overlay(shape.strokeBorder(tokens.outline, lineWidth: Pixel.line))
    }
}

/// Nút đóng ở góc trái tiêu đề cửa sổ.
struct PixelCloseButton: View {
    static let size: CGFloat = 20
    let tokens: Pixel.Tokens
    let onClose: () -> Void

    var body: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(tokens.textSecondary)
                .frame(width: Self.size, height: Self.size)
                .background(tokens.inset, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Đóng")
    }
}

// MARK: - Window

class ClipboardHistoryWindow: NSPanel {
    static var shared: ClipboardHistoryWindow?

    init(entries: [ClipboardEntry],
         onSelect: @escaping (ClipboardEntry) -> Void,
         onOCR: @escaping (ClipboardEntry) -> Void) {
        let contentView = NSHostingView(rootView: ClipboardHistoryView(
            entries: entries,
            onSelect: onSelect,
            onOCR: onOCR,
            onClose: {
                ClipboardHistoryWindow.shared?.orderOut(nil)
                ClipboardHistoryWindow.shared = nil
                NSApp.hide(nil)
            }
        ))

        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 480),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.contentView = contentView
        self.isFloatingPanel = true
        self.level = .floating
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.becomesKeyOnlyIfNeeded = false

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleResignKey),
            name: NSWindow.didResignKeyNotification,
            object: self
        )
    }

    @objc private func handleResignKey() {
        self.orderOut(nil)
        if ClipboardHistoryWindow.shared === self {
            ClipboardHistoryWindow.shared = nil
        }
        NSApp.hide(nil)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func showWindow() {
        let mouseLocation = NSEvent.mouseLocation
        let screens = NSScreen.screens
        let activeScreen = screens.first { NSMouseInRect(mouseLocation, $0.frame, false) } ?? NSScreen.main

        if let screen = activeScreen {
            var origin = mouseLocation
            origin.x -= 190
            origin.y -= 240

            let screenFrame = screen.visibleFrame
            if origin.x < screenFrame.minX { origin.x = screenFrame.minX }
            if origin.x + 380 > screenFrame.maxX { origin.x = screenFrame.maxX - 380 }
            if origin.y < screenFrame.minY { origin.y = screenFrame.minY }
            if origin.y + 480 > screenFrame.maxY { origin.y = screenFrame.maxY - 480 }

            self.setFrameOrigin(origin)
        }

        self.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

// MARK: - SwiftUI View

struct ClipboardHistoryView: View {
    @State var entries: [ClipboardEntry]
    let onSelect: (ClipboardEntry) -> Void
    let onOCR: (ClipboardEntry) -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText = ""
    @State private var selectedIndex = 0
    @State private var isHoveringIndex: Int? = nil
    @FocusState private var isFocused: Bool

    private var t: Pixel.Tokens { Pixel.tokens(for: colorScheme) }

    var filteredEntries: [ClipboardEntry] {
        if searchText.isEmpty {
            return entries
        }
        return entries.filter { $0.text.localizedCaseInsensitiveContains(searchText) }
    }

    private func deleteEntry(_ entry: ClipboardEntry) {
        ClipboardManager.shared.removeEntry(id: entry.id)
        entries.removeAll { $0.id == entry.id }
        if entries.isEmpty { onClose(); return }
        if selectedIndex >= filteredEntries.count {
            selectedIndex = max(0, filteredEntries.count - 1)
        }
    }

    var body: some View {
        PixelPanel(tokens: t) {
            VStack(spacing: 0) {
                header
                searchBar
                Rectangle().fill(t.outline).frame(height: Pixel.line)
                listOrEmpty
                Rectangle().fill(t.outline).frame(height: Pixel.line)
                footer
            }
        }
        .frame(width: 380, height: 480)
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(.upArrow) {
            if !filteredEntries.isEmpty {
                selectedIndex = (selectedIndex - 1 + filteredEntries.count) % filteredEntries.count
            }
            return .handled
        }
        .onKeyPress(.downArrow) {
            if !filteredEntries.isEmpty {
                selectedIndex = (selectedIndex + 1) % filteredEntries.count
            }
            return .handled
        }
        .onKeyPress(.tab) {
            if !filteredEntries.isEmpty {
                selectedIndex = (selectedIndex + 1) % filteredEntries.count
            }
            return .handled
        }
        .onKeyPress(.return) {
            if !filteredEntries.isEmpty { onSelect(filteredEntries[selectedIndex]) }
            return .handled
        }
        .onKeyPress(.escape) { onClose(); return .handled }
        .onKeyPress(.delete) {
            if searchText.isEmpty, !filteredEntries.isEmpty {
                deleteEntry(filteredEntries[selectedIndex]); return .handled
            }
            return .ignored
        }
        .onKeyPress(.deleteForward) {
            if !filteredEntries.isEmpty {
                deleteEntry(filteredEntries[selectedIndex]); return .handled
            }
            return .ignored
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "123456789")) { keyPress in
            if let num = Int(keyPress.characters), num >= 1 && num <= filteredEntries.count {
                onSelect(filteredEntries[num - 1]); return .handled
            }
            return .ignored
        }
        .onChange(of: searchText) { selectedIndex = 0 }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 9) {
            PixelCloseButton(tokens: t, onClose: onClose)

            Text("Lịch sử copy")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(t.textPrimary)
                .lineLimit(1)

            Spacer()

                        Button(action: {
                ClipboardManager.shared.clearHistory()
                onClose()
            }) {
                Text("Xoá hết")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(t.dangerText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .surface(t.inset, radius: Pixel.smallRadius)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
    }

    // MARK: Search

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(t.textMuted)

            TextField("", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundColor(t.textPrimary)
                .overlay(
                    Group {
                        if searchText.isEmpty {
                            Text("Tìm kiếm")
                                .font(.system(size: 13))
                                .foregroundColor(t.textMuted)
                                .allowsHitTesting(false)
                        }
                    },
                    alignment: .leading
                )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .surface(t.inset, border: t.outline)
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    // MARK: List

    @ViewBuilder
    private var listOrEmpty: some View {
        if filteredEntries.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "tray")
                    .font(.system(size: 26))
                    .foregroundColor(t.textMuted)
                Text(entries.isEmpty ? "Lịch sử trống" : "Không tìm thấy")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(t.textMuted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(0..<filteredEntries.count, id: \.self) { index in
                            let entry = filteredEntries[index]
                            ClipboardItemRow(
                                index: index,
                                entry: entry,
                                isSelected: index == selectedIndex,
                                isHovered: isHoveringIndex == index,
                                tokens: t,
                                onHover: { hovering in
                                    if hovering { isHoveringIndex = index }
                                    else if isHoveringIndex == index { isHoveringIndex = nil }
                                },
                                onTap: { onSelect(entry) },
                                onDelete: { deleteEntry(entry) },
                                onExtractText: entry.isImage ? { onOCR(entry) } : nil
                            )
                            .id(index)

                        }
                    }
                }
                .onChange(of: selectedIndex) { _, newValue in
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 6) {
            Text("\(entries.count) mục")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(t.textMuted)
            Spacer()
            Text("↑↓/Tab chọn · Enter dán · Del xoá · Esc đóng")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(t.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

// MARK: - Row

struct ClipboardItemRow: View {
    let index: Int
    let entry: ClipboardEntry
    let isSelected: Bool
    let isHovered: Bool
    let tokens: Pixel.Tokens
    let onHover: (Bool) -> Void
    let onTap: () -> Void
    let onDelete: () -> Void
    /// Có giá trị với mục ẢNH: nhận dạng chữ trong ảnh (OCR) rồi copy text.
    let onExtractText: (() -> Void)?

    private var previewText: String {
        let singleLine = entry.text.replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if singleLine.count > 50 { return String(singleLine.prefix(47)) + "..." }
        return singleLine
    }

    private func timeAgo(from date: Date) -> String {
        let seconds = Int(Date().timeIntervalSince(date))
        if seconds < 10 { return "Vừa xong" }
        if seconds < 60 { return "\(seconds) giây trước" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) phút trước" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) giờ trước" }
        let days = hours / 24
        if days == 1 { return "Hôm qua" }
        return "\(days) ngày trước"
    }

    var body: some View {
        HStack(spacing: 11) {
            // Thumbnail ảnh hoặc icon chữ.
            ZStack {
                if let path = entry.imagePath {
                    ClipboardThumbnail(path: path, placeholder: tokens.inset)
                        .id(path)   // hàng dùng lại theo vị trí -> đổi mục thì bỏ ảnh cũ
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: Pixel.smallRadius))
                        .overlay(RoundedRectangle(cornerRadius: Pixel.smallRadius).strokeBorder(tokens.outline, lineWidth: Pixel.line))
                } else {
                    Image(systemName: "doc.text")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(tokens.textSecondary)
                        .frame(width: 28, height: 28)
                        .surface(tokens.inset, radius: Pixel.smallRadius)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(previewText)
                    .font(.system(size: 13))
                    .foregroundColor(tokens.textPrimary)
                    .lineLimit(1)

                Text("\(entry.appName) • \(timeAgo(from: entry.timestamp))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(isSelected ? tokens.textSecondary : tokens.textMuted)
                    .lineLimit(1)
            }

            Spacer()

            if isHovered {
                // Nút OCR (chỉ mục ảnh): copy CHỮ trong ảnh thay vì ảnh.
                if let onExtractText {
                    Button(action: onExtractText) {
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(Pixel.onAccent)
                            .frame(width: 20, height: 20)
                            .surface(Pixel.accent, radius: 5)
                    }
                    .buttonStyle(.plain)
                    .help("Copy chữ trong ảnh (OCR)")
                }

                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 20, height: 20)
                        .surface(Pixel.red, radius: 5)
                }
                .buttonStyle(.plain)
            }

            // Số phím dán nhanh.
            if index < 9 {
                Text("\(index + 1)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isSelected ? Pixel.onAccent : tokens.textSecondary)
                    .frame(width: 20, height: 20)
                    .surface(isSelected ? Pixel.accent : tokens.inset, radius: 5)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .surface(isSelected ? tokens.selected : (isHovered ? tokens.inset : .clear))
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onHover { onHover($0) }
        .onTapGesture { onTap() }
    }
}
