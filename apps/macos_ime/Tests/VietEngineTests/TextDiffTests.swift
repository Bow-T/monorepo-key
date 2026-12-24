// TextDiffTests.swift
// -------------------
// Phần phải gõ lại khi chữ trên màn hình đổi: chỉ đoạn đuôi khác nhau.

import Testing
@testable import VietEngine

@Suite("TextDiff: chỉ thay phần đuôi khác nhau")
struct TextDiffTests {

    @Test("xoá + gõ đúng phần khác", arguments: [
        ("", "a", 0, "a"),
        ("ngh", "nghi", 0, "i"),
        ("tiêng", "tiếng", 3, "ếng"),
        ("nghiêng", "nghiêng", 0, ""),       // không đổi -> không gõ gì
        ("tiêng", "tiên", 1, ""),            // chỉ xoá
        ("vn", "Việt Nam ", 2, "Việt Nam "), // khác từ đầu
        ("abc", "", 3, ""),
        ("a👨‍👩‍👧b", "a👨‍👩‍👧c", 1, "c"),            // emoji ghép là MỘT ký tự
    ])
    func tail(old: String, new: String, deletes: Int, insert: String) {
        let r = TextDiff.tailReplacement(from: old, to: new)
        #expect(r.deleteCount == deletes)
        #expect(r.insert == insert)
        #expect(String(old.dropLast(r.deleteCount)) + r.insert == new)
    }
}
