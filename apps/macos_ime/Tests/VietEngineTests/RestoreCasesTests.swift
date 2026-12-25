// RestoreCasesTests.swift
// -----------------------
// Chạy bộ ca dùng chung "Tự khôi phục tiếng Anh" (packages/viet_engine/spec/
// restore_cases.tsv) qua bản Swift. Bản Dart và C++ nạp đúng file này.

import Foundation
import Testing
@testable import VietEngine

@Suite("Bộ ca khôi phục tiếng Anh dùng chung (restore_cases.tsv)")
struct RestoreCases {

    /// Từ còn lại trên màn hình sau khi gõ `keys` rồi nhấn Space.
    private func afterSpace(_ keys: String) -> String {
        let engine = VietEngine()
        var display = ""
        for ch in keys { display = engine.process(ch) ?? "" }
        return VietEngine.englishRestoreKeys(rawKeys: keys, display: display) ?? display
    }

    @Test("Bản Swift khớp mọi ca trong spec chung")
    func sharedSpec() throws {
        // Tests/VietEngineTests/<file> -> lên 5 cấp là gốc repo.
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        url.appendPathComponent("packages/viet_engine/spec/restore_cases.tsv")
        let text = try String(contentsOf: url, encoding: .utf8)

        var count = 0
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard cols.count == 2, !cols.contains("") else {
                Issue.record("restore_cases.tsv sai định dạng: \(line)")
                continue
            }
            let got = afterSpace(cols[0])
            #expect(Array(got.unicodeScalars) == Array(cols[1].unicodeScalars),
                    "\(cols[0]) + Space -> \(got) (mong \(cols[1]))")
            count += 1
        }
        #expect(count > 0, "không nạp được ca nào từ \(url.path)")
    }
}
