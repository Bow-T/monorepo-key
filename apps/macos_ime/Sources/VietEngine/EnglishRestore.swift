// EnglishRestore.swift
// --------------------
// Khi khôi phục tiếng Anh, phím thô KHÔNG luôn là chữ người dùng muốn: gõ đúp để bỏ dấu
// ("wworrk" đang hiện "work") mà trả lại nguyên phím thô là ra chữ đôi. Ở đây tách phím
// gõ đúp để bỏ dấu khỏi chữ đôi có thật trong tiếng Anh ("sorry", "message").
//
// Port sang Dart (english_restore.dart) và C++ (viet_syllable.cpp); ca chung:
// packages/viet_engine/spec/restore_cases.tsv.

import Foundation

enum EnglishRestore {

    /// Từ tiếng Anh gõ thẳng thì ra âm tiết Việt hợp lệ ("if" -> "ì", "these" -> "thế"),
    /// nên muốn có chúng BẮT BUỘC phải gõ đúp: đang hiện từ này là người dùng muốn nó.
    private static let mustEscape: Set<String> = [
        "if", "ref", "def", "gif", "chef", "sofa",
        "is", "as", "us", "his", "has", "this", "thus", "bus", "gas", "does", "goes",
        "nas", "pos", "cos", "sos", "res", "bias", "chaos", "toes", "laos",
        "these", "those", "nose", "rose", "visa", "lose", "losing", "chose", "chosen",
        "dose", "hose", "pose", "posing", "music", "basic", "basin", "mosaic", "reset", "busy",
        "here", "there", "more", "core", "hero", "bore", "boring", "sore", "lore", "chore",
        "during", "para", "baron", "tarot", "iran",
        "see", "bee", "tree", "lee", "tee",
    ]

    /// Gõ thẳng ra âm tiết đúng luật ("Ì", "ÚA", "gí") nhưng viết như thế này thì hầu như
    /// luôn là tiếng Anh. Phân biệt HOA/thường: "usa" vẫn có thể là "úa".
    static let englishAsTyped: Set<String> = [
        "If", "IF", "Is", "IS", "Of", "OF", "Or", "OR", "Us", "US", "OS", "Ex", "EX",
        "Air", "AIR", "ARM", "USA", "AWS", "gifs", "Gifs", "GIFS",
    ]

    /// Từ có chữ đôi thật mà `isEscape` tưởng là gõ đúp.
    private static let naturalDoublePrefixes = [
        "passport", "passphrase", "passkey", "passcode", "passthrough",
        "access", "class", "cross", "guesstim", "offtop", "offtr", "exxon",
        "misspe", "misstep", "misstate", "newsst", "neww", "vieww", "powwow", "abyss", "err",
    ]

    /// Phím thô đã bỏ những phím gõ đúp để bỏ dấu.
    static func intendedKeys(rawKeys: String, display: String) -> String {
        // Có chữ số = đang gõ VNI: số lặp là số thật ("ios11"), không đoán.
        guard rawKeys.allSatisfy({ $0.isASCII && $0.isLetter }) else { return rawKeys }
        let lower = rawKeys.lowercased()
        // Không có phím đúp thì chữ đang hiện chỉ tình cờ trùng: "doses" hiện "does".
        if mustEscape.contains(display.lowercased()),
           zip(lower, lower.dropFirst()).contains(where: { $0 == $1 }) { return display }
        if naturalDoublePrefixes.contains(where: lower.hasPrefix) { return rawKeys }
        // Viết tắt không nguyên âm ("www", "wwf") giữ nguyên; riêng "ww" là cách gõ chữ "w".
        guard lower == "ww" || lower.contains(where: isVowel) else { return rawKeys }

        let keys = Array(rawKeys)
        let low = Array(lower)
        var out = ""
        var vowelSeen = false
        var i = 0
        while i < low.count {
            var end = i + 1
            while end < low.count, low[end] == low[i] { end += 1 }
            let escaped = isEscape(low[i], count: end - i,
                                   previous: i > 0 ? low[i - 1] : nil,
                                   next: end < low.count ? low[end] : nil,
                                   vowelSeen: vowelSeen)
            out += String(keys[i..<(escaped ? end - 1 : end)])
            if isVowel(low[i]) { vowelSeen = true }
            i = end
        }
        return out
    }

    /// Chuỗi `count` phím `key` liền nhau có thừa một phím dùng để bỏ dấu không?
    private static func isEscape(_ key: Character, count: Int, previous: Character?,
                                 next: Character?, vowelSeen: Bool) -> Bool {
        switch key {
        case "w": return count >= 2
        case "x", "j": return count >= 2 && vowelSeen
        case "d": return count == 3
        // Ba nguyên âm ở CUỐI từ là kéo dài ("hellooo"), không phải bỏ mũ.
        case "a", "e", "o": return count == 3 && next != nil
        case "s", "f", "r":
            guard vowelSeen, count >= 2 else { return false }   // chưa có nguyên âm: phụ âm thường
            if count > 2 { return count == 3 }
            // ss/ff/rr có thật trong tiếng Anh luôn đứng sau nguyên âm, và chỉ đứng trước
            // một số phụ âm: "message", "offline" — khác với "tesst", "lefft", "worrk".
            guard let previous, isVowel(previous) else { return true }
            guard let next else { return key == "r" || previous == "y" }   // "carr", "dayss"
            if isVowel(next) { return false }
            switch key {
            case "s": return "tckp".contains(next)
            case "f": return next == "t"
            default:  return next != "h"
            }
        default: return false
        }
    }

    private static func isVowel(_ ch: Character) -> Bool { "aeiouy".contains(ch) }
}
