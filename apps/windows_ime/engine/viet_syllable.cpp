// viet_syllable.cpp
// -----------------
// Cài đặt kiểm tra âm tiết tiếng Việt + tự khôi phục tiếng Anh (bản C++).
// Port 1:1 từ VietSyllable.swift; phải cho kết quả giống hệt bản Swift/Dart.

#include "viet_syllable.h"

#include "text_converter.h"

#include <algorithm>
#include <unordered_map>
#include <unordered_set>

namespace bowgo {

namespace {

char32_t ToLower(char32_t c) {
    return (c >= U'A' && c <= U'Z') ? (c + 32) : c;
}

bool IsAsciiLetter(char32_t c) {
    char32_t l = ToLower(c);
    return l >= U'a' && l <= U'z';
}

// Chữ cái tiếng Việt cơ bản (a-z + nguyên âm mũ/móc/trăng + đ).
bool IsVietLetter(char32_t c) {
    if (c >= U'a' && c <= U'z') return true;
    static const std::u32string extra = U"ăâđêôơư";
    return extra.find(ToLower(c)) != std::u32string::npos;
}

// Bỏ dấu thanh, giữ mũ/móc/trăng.
const std::unordered_map<char32_t, char32_t>& ToneStripMap() {
    static const std::unordered_map<char32_t, char32_t> m = [] {
        std::unordered_map<char32_t, char32_t> map;
        auto add = [&](char32_t keep, const std::u32string& toned) {
            for (char32_t ch : toned) map[ch] = keep;
        };
        add(U'a', U"áàảãạ");  add(U'ă', U"ắằẳẵặ");  add(U'â', U"ấầẩẫậ");
        add(U'e', U"éèẻẽẹ");  add(U'ê', U"ếềểễệ");
        add(U'i', U"íìỉĩị");
        add(U'o', U"óòỏõọ");  add(U'ô', U"ốồổỗộ");  add(U'ơ', U"ớờởỡợ");
        add(U'u', U"úùủũụ");  add(U'ư', U"ứừửữự");
        add(U'y', U"ýỳỷỹỵ");
        return map;
    }();
    return m;
}

const std::vector<std::u32string>& Initials() {
    static const std::vector<std::u32string> v = {
        U"ngh", U"ng", U"nh", U"ch", U"gh", U"gi", U"kh", U"ph", U"th", U"tr", U"qu",
        U"b", U"c", U"d", U"đ", U"g", U"h", U"k", U"l", U"m", U"n", U"p", U"q", U"r",
        U"s", U"t", U"v", U"x",
    };
    return v;
}

const std::vector<std::u32string>& Finals() {
    static const std::vector<std::u32string> v = {
        U"ch", U"nh", U"ng", U"c", U"m", U"n", U"p", U"t",
    };
    return v;
}

const std::unordered_set<std::u32string>& Nuclei() {
    static const std::unordered_set<std::u32string> s = {
        U"a", U"ă", U"â", U"e", U"ê", U"i", U"o", U"ô", U"ơ", U"u", U"ư", U"y",
        U"ai", U"ao", U"au", U"ay", U"âu", U"ây",
        U"eo", U"êu",
        U"ia", U"iê", U"iu", U"yê", U"yêu", U"iêu",
        U"oa", U"oă", U"oe", U"oo", U"oi", U"ôi", U"ơi",
        U"ua", U"uâ", U"uê", U"uô", U"uơ", U"ui", U"ưi", U"uy", U"ưa", U"ươ", U"ưu", U"ôô",
        U"oai", U"oay", U"oao", U"oeo", U"uây", U"uêu", U"uôi", U"ươi", U"ươu",
        U"uya", U"uyê", U"uyu",
    };
    return s;
}

std::u32string Lowercase(const std::u32string& s) {
    std::u32string out;
    out.reserve(s.size());
    for (char32_t c : s) out.push_back(ToLower(c));
    return out;
}

// Khớp tiền tố dài nhất trong danh sách (đã sắp dài trước).
const std::u32string* MatchPrefix(const std::u32string& s,
                                  const std::vector<std::u32string>& list) {
    for (const auto& cand : list) {
        if (s.size() >= cand.size() && s.compare(0, cand.size(), cand) == 0) return &cand;
    }
    return nullptr;
}

const std::u32string* MatchSuffix(const std::u32string& s,
                                  const std::vector<std::u32string>& list) {
    for (const auto& cand : list) {
        if (s.size() >= cand.size() &&
            s.compare(s.size() - cand.size(), cand.size(), cand) == 0) {
            return &cand;
        }
    }
    return nullptr;
}

const std::u32string& MarkedVowels() {
    static const std::u32string marked =
        U"ăâđêôơưĂÂĐÊÔƠƯ"
        U"ÁÀẢÃẠẮẰẲẴẶẤẦẨẪẬÉÈẺẼẸẾỀỂỄỆÍÌỈĨỊÓÒỎÕỌỐỒỔỖỘỚỜỞỠỢÚÙỦŨỤỨỪỬỮỰÝỲỶỸỴ";
    return marked;
}

bool HasVietnameseDiacritic(const std::u32string& word) {
    const auto& strip = ToneStripMap();
    const auto& marked = MarkedVowels();
    for (char32_t ch : word) {
        if (strip.count(ch)) return true;
        if (marked.find(ch) != std::u32string::npos) return true;
    }
    return false;
}

// Một ký tự có phải "chữ" (cho việc tách từ): ASCII a-z, nguyên âm có dấu thanh,
// hoặc nguyên âm mũ/móc/trăng/đ (cả hoa lẫn thường).
bool IsWordChar(char32_t c) {
    if (IsAsciiLetter(c)) return true;
    if (ToneStripMap().count(c)) return true;
    return MarkedVowels().find(c) != std::u32string::npos;
}

// Phần sau phụ âm đầu có phải vần hợp lệ (nguyên âm + phụ âm cuối nếu có) không?
bool IsRime(const std::u32string& rest) {
    const auto* fin = MatchSuffix(rest, Finals());
    return Nuclei().count(rest.substr(0, rest.size() - (fin ? fin->size() : 0))) > 0;
}

// Hạ chữ hoa kể cả chữ có dấu ("Ở" -> "ở"); `Lowercase` ở trên chỉ hạ ASCII.
std::u32string LowercaseViet(const std::u32string& s) {
    return TextConverter::ChangeCase(s, LetterCase::AllLower);
}

// Âm tiết kết bằng c/ch/p/t chỉ nhận dấu sắc hoặc nặng: "nẽt", "lèt" là "next", "left".
bool HasWrongStopTone(const std::u32string& lower) {
    static const std::vector<std::u32string> stops = {U"ch", U"c", U"p", U"t"};
    static const std::u32string wrong = U"àằầèềìòồờùừỳảẳẩẻểỉỏổởủửỷãẵẫẽễĩõỗỡũữỹ";
    const auto* fin = MatchSuffix(lower, stops);
    return fin && lower.size() > fin->size() &&
           wrong.find(lower[lower.size() - fin->size() - 1]) != std::u32string::npos;
}

bool IsAsciiVowel(char32_t c) {
    return c == U'a' || c == U'e' || c == U'i' || c == U'o' || c == U'u' || c == U'y';
}

// Âm tiết Việt CÓ DẤU bị kéo dài nguyên âm cuối ("rồiiii", "ơiii") không?
// Phím thô (bỏ phím-thanh ở cuối) phải kết thúc bằng nguyên âm lặp: "guru" cũng hiện
// "gủu" nhưng không phải kéo dài. a/e/o lặp 2 là gõ mũ ("referee") nên phải từ 3.
// Chỉ gồm 'w' và một nguyên âm lặp là tiếng Anh ("Wii", "wooo").
bool IsElongated(const std::u32string& rawKeys, const std::u32string& display) {
    const std::u32string keys = Lowercase(rawKeys);
    const size_t last = keys.find_last_not_of(U"sfrxj12345");
    if (last == std::u32string::npos || !IsAsciiVowel(keys[last])) return false;
    const char32_t vowel = keys[last];
    const size_t before = keys.find_last_not_of(vowel, last);
    if (before == 0 && keys[0] == U'w') return false;
    const size_t run = before == std::u32string::npos ? last + 1 : last - before;
    if (run < (vowel == U'a' || vowel == U'e' || vowel == U'o' ? 3u : 2u)) return false;

    const std::u32string lower = LowercaseViet(display);
    if (!HasVietnameseDiacritic(lower)) return false;
    std::u32string s = VietSyllable::StripTone(lower);
    while (s.size() > 1 && s[s.size() - 2] == s.back()) s.pop_back();
    return VietSyllable::IsValidToneless(s);
}

// ── Khôi phục tiếng Anh: tách phím gõ đúp để bỏ dấu ("wworrk") khỏi chữ đôi có thật
//    ("sorry"). Port 1:1 từ EnglishRestore.swift; ca chung: spec/restore_cases.tsv.

// Từ tiếng Anh gõ thẳng thì ra âm tiết Việt hợp lệ ("if" -> "ì", "these" -> "thế"), nên
// muốn có chúng BẮT BUỘC phải gõ đúp: đang hiện từ này là người dùng muốn nó.
bool MustEscape(const std::u32string& word) {
    static const std::unordered_set<std::u32string> words = {
        U"if", U"ref", U"def", U"gif", U"chef", U"sofa",
        U"is", U"as", U"us", U"his", U"has", U"this", U"thus", U"bus", U"gas", U"does", U"goes",
        U"nas", U"pos", U"cos", U"sos", U"res", U"bias", U"chaos", U"toes", U"laos",
        U"these", U"those", U"nose", U"rose", U"visa", U"lose", U"losing", U"chose", U"chosen",
        U"dose", U"hose", U"pose", U"posing", U"music", U"basic", U"basin", U"mosaic", U"reset", U"busy",
        U"here", U"there", U"more", U"core", U"hero", U"bore", U"boring", U"sore", U"lore", U"chore",
        U"during", U"para", U"baron", U"tarot", U"iran",
        U"see", U"bee", U"tree", U"lee", U"tee",
    };
    return words.count(word) > 0;
}

// Gõ thẳng ra âm tiết đúng luật ("Ì", "ÚA", "gí") nhưng viết như thế này thì hầu như luôn là
// tiếng Anh. Phân biệt HOA/thường: "usa" vẫn có thể là "úa".
bool IsEnglishAsTyped(const std::u32string& raw) {
    static const std::unordered_set<std::u32string> words = {
        U"If", U"IF", U"Is", U"IS", U"Of", U"OF", U"Or", U"OR", U"Us", U"US", U"OS", U"Ex", U"EX",
        U"Air", U"AIR", U"ARM", U"USA", U"AWS", U"gifs", U"Gifs", U"GIFS",
    };
    return words.count(raw) > 0;
}

// Chuỗi `count` phím `key` liền nhau có thừa một phím dùng để bỏ dấu không?
// `previous` / `next` = 0 nghĩa là đầu / cuối từ.
bool IsEscape(char32_t key, size_t count, char32_t previous, char32_t next, bool vowel_seen) {
    switch (key) {
        case U'w': return count >= 2;
        case U'x': case U'j': return count >= 2 && vowel_seen;
        case U'd': return count == 3;
        // Ba nguyên âm ở CUỐI từ là kéo dài ("hellooo"), không phải bỏ mũ.
        case U'a': case U'e': case U'o': return count == 3 && next != 0;
        case U's': case U'f': case U'r':
            if (!vowel_seen || count < 2) return false;  // chưa có nguyên âm: phụ âm thường
            if (count > 2) return count == 3;
            // ss/ff/rr có thật trong tiếng Anh luôn đứng sau nguyên âm, và chỉ đứng trước
            // một số phụ âm: "message", "offline" — khác với "tesst", "lefft", "worrk".
            if (!IsAsciiVowel(previous)) return true;
            if (next == 0) return key == U'r' || previous == U'y';  // "carr", "dayss"
            if (IsAsciiVowel(next)) return false;
            if (key == U's') return next == U't' || next == U'c' || next == U'k' || next == U'p';
            return key == U'f' ? next == U't' : next != U'h';
        default: return false;
    }
}

// Phím thô đã bỏ những phím gõ đúp để bỏ dấu.
std::u32string IntendedKeys(const std::u32string& raw, const std::u32string& display) {
    // Có chữ số = đang gõ VNI: số lặp là số thật ("ios11"), không đoán.
    for (char32_t c : raw) {
        if (!IsAsciiLetter(c)) return raw;
    }
    const std::u32string low = Lowercase(raw);
    // Không có phím đúp thì chữ đang hiện chỉ tình cờ trùng: "doses" hiện "does".
    if (MustEscape(Lowercase(display)) &&
        std::adjacent_find(low.begin(), low.end()) != low.end()) {
        return display;
    }
    // Từ có chữ đôi thật mà IsEscape tưởng là gõ đúp.
    static const std::vector<std::u32string> natural_doubles = {
        U"passport", U"passphrase", U"passkey", U"passcode", U"passthrough",
        U"access", U"class", U"cross", U"guesstim", U"offtop", U"offtr", U"exxon",
        U"misspe", U"misstep", U"misstate", U"newsst", U"neww", U"vieww",
        U"powwow", U"abyss", U"err",
    };
    if (MatchPrefix(low, natural_doubles)) return raw;
    // Viết tắt không nguyên âm ("www", "wwf") giữ nguyên; riêng "ww" là cách gõ chữ "w".
    if (low != U"ww" && low.find_first_of(U"aeiouy") == std::u32string::npos) return raw;

    std::u32string out;
    bool vowel_seen = false;
    for (size_t i = 0; i < low.size();) {
        size_t end = i + 1;
        while (end < low.size() && low[end] == low[i]) ++end;
        const bool escaped = IsEscape(low[i], end - i, i > 0 ? low[i - 1] : 0,
                                      end < low.size() ? low[end] : 0, vowel_seen);
        out += raw.substr(i, end - i - (escaped ? 1 : 0));
        vowel_seen = vowel_seen || IsAsciiVowel(low[i]);
        i = end;
    }
    return out;
}

}  // namespace

bool VietSyllable::IsValidToneless(const std::u32string& rawSyllable) {
    std::u32string s = Lowercase(rawSyllable);
    if (s.empty()) return false;
    for (char32_t ch : s) {
        if (!IsVietLetter(ch)) return false;
    }

    const auto* initial = MatchPrefix(s, Initials());
    if (IsRime(initial ? s.substr(initial->size()) : s)) return true;
    // 'i' vừa thuộc phụ âm đầu "gi" vừa là nguyên âm chính: chỉ có "gì", "gìn", "gìm",
    // "gích" ("gift", "gist" là tiếng Anh). Tương tự 'u' của "qu" trong "quýu".
    return s == U"gi" || s == U"gin" || s == U"gim" || s == U"gich" || s == U"quyu";
}

std::u32string VietSyllable::StripTone(const std::u32string& display) {
    const auto& strip = ToneStripMap();
    std::u32string out;
    out.reserve(display.size());
    for (char32_t ch : display) {
        auto it = strip.find(ch);
        out.push_back(it != strip.end() ? it->second : ch);
    }
    return out;
}

bool VietSyllable::IsValidDisplay(const std::u32string& display) {
    // Bảng bỏ dấu thanh chỉ có chữ thường: hạ chữ trước, không thì "Ở", "TIẾNG" bị coi là sai.
    const std::u32string lower = LowercaseViet(display);
    return !HasWrongStopTone(lower) && IsValidToneless(StripTone(lower));
}

bool VietSyllable::IsMisspelled(const std::u32string& word) {
    if (!HasVietnameseDiacritic(word)) return false;
    return !IsValidDisplay(word);
}

std::vector<VietSyllable::MisspelledWord> VietSyllable::MisspelledWords(
    const std::u32string& text) {
    std::vector<MisspelledWord> result;
    size_t i = 0;
    while (i < text.size()) {
        if (!IsWordChar(text[i])) {
            ++i;
            continue;
        }
        size_t j = i;
        while (j < text.size() && IsWordChar(text[j])) {
            ++j;
        }
        std::u32string word = text.substr(i, j - i);
        if (IsMisspelled(word)) result.push_back({word, i, j});
        i = j;
    }
    return result;
}

std::optional<std::u32string> EnglishRestoreKeys(const std::u32string& rawKeys,
                                                 const std::u32string& display) {
    if (rawKeys.empty()) return std::nullopt;
    if (Lowercase(display) == Lowercase(rawKeys)) return std::nullopt;  // không biến dạng
    if (IsEnglishAsTyped(rawKeys)) return rawKeys;
    // Vẫn hợp lệ VN (kể cả kéo dài "rồiiii") -> giữ.
    if (VietSyllable::IsValidDisplay(display) || IsElongated(rawKeys, display)) {
        return std::nullopt;
    }
    // Khôi phục phím thô, trừ phím gõ đúp để bỏ dấu ("wworrk"). Ra đúng chữ đang hiện thì
    // không có gì để gõ lại.
    std::u32string keys = IntendedKeys(rawKeys, display);
    if (Lowercase(keys) == Lowercase(display)) return std::nullopt;
    return keys;
}

}  // namespace bowgo
