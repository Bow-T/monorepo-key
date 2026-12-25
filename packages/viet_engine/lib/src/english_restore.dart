// english_restore.dart
// --------------------
// Khi khôi phục tiếng Anh, phím thô KHÔNG luôn là chữ người dùng muốn: gõ đúp để bỏ dấu
// ("wworrk" đang hiện "work") mà trả lại nguyên phím thô là ra chữ đôi. Ở đây tách phím
// gõ đúp để bỏ dấu khỏi chữ đôi có thật trong tiếng Anh ("sorry", "message").
//
// Port 1:1 từ EnglishRestore.swift; ca chung: spec/restore_cases.tsv.

class EnglishRestore {
  EnglishRestore._();

  /// Từ tiếng Anh gõ thẳng thì ra âm tiết Việt hợp lệ ("if" -> "ì", "these" -> "thế"),
  /// nên muốn có chúng BẮT BUỘC phải gõ đúp: đang hiện từ này là người dùng muốn nó.
  static const Set<String> _mustEscape = {
    'if', 'ref', 'def', 'gif', 'chef', 'sofa',
    'is', 'as', 'us', 'his', 'has', 'this', 'thus', 'bus', 'gas', 'does', 'goes',
    'nas', 'pos', 'cos', 'sos', 'res', 'bias', 'chaos', 'toes', 'laos',
    'these', 'those', 'nose', 'rose', 'visa', 'lose', 'losing', 'chose', 'chosen',
    'dose', 'hose', 'pose', 'posing', 'music', 'basic', 'basin', 'mosaic', 'reset', 'busy',
    'here', 'there', 'more', 'core', 'hero', 'bore', 'boring', 'sore', 'lore', 'chore',
    'during', 'para', 'baron', 'tarot', 'iran',
    'see', 'bee', 'tree', 'lee', 'tee',
  };

  /// Gõ thẳng ra âm tiết đúng luật ("Ì", "ÚA", "gí") nhưng viết như thế này thì hầu như
  /// luôn là tiếng Anh. Phân biệt HOA/thường: "usa" vẫn có thể là "úa".
  static const Set<String> englishAsTyped = {
    'If', 'IF', 'Is', 'IS', 'Of', 'OF', 'Or', 'OR', 'Us', 'US', 'OS', 'Ex', 'EX',
    'Air', 'AIR', 'ARM', 'USA', 'AWS', 'gifs', 'Gifs', 'GIFS',
  };

  /// Từ có chữ đôi thật mà [_isEscape] tưởng là gõ đúp.
  static const List<String> _naturalDoublePrefixes = [
    'passport', 'passphrase', 'passkey', 'passcode', 'passthrough',
    'access', 'class', 'cross', 'guesstim', 'offtop', 'offtr', 'exxon',
    'misspe', 'misstep', 'misstate', 'newsst', 'neww', 'vieww', 'powwow', 'abyss', 'err',
  ];

  static final RegExp _asciiLetters = RegExp(r'^[A-Za-z]+$');
  static final RegExp _doubledKey = RegExp(r'(.)\1');

  /// Phím thô đã bỏ những phím gõ đúp để bỏ dấu.
  static String intendedKeys({required String rawKeys, required String display}) {
    // Có chữ số = đang gõ VNI: số lặp là số thật ("ios11"), không đoán.
    if (!_asciiLetters.hasMatch(rawKeys)) return rawKeys;
    final low = rawKeys.toLowerCase();
    // Không có phím đúp thì chữ đang hiện chỉ tình cờ trùng: "doses" hiện "does".
    if (_mustEscape.contains(display.toLowerCase()) && _doubledKey.hasMatch(low)) {
      return display;
    }
    if (_naturalDoublePrefixes.any(low.startsWith)) return rawKeys;
    // Viết tắt không nguyên âm ("www", "wwf") giữ nguyên; riêng "ww" là cách gõ chữ "w".
    if (low != 'ww' && !low.split('').any(_isVowel)) return rawKeys;

    final out = StringBuffer();
    var vowelSeen = false;
    var i = 0;
    while (i < low.length) {
      var end = i + 1;
      while (end < low.length && low[end] == low[i]) {
        end++;
      }
      final escaped = _isEscape(low[i],
          count: end - i,
          previous: i > 0 ? low[i - 1] : null,
          next: end < low.length ? low[end] : null,
          vowelSeen: vowelSeen);
      out.write(rawKeys.substring(i, escaped ? end - 1 : end));
      if (_isVowel(low[i])) vowelSeen = true;
      i = end;
    }
    return out.toString();
  }

  /// Chuỗi [count] phím [key] liền nhau có thừa một phím dùng để bỏ dấu không?
  static bool _isEscape(String key,
      {required int count,
      required String? previous,
      required String? next,
      required bool vowelSeen}) {
    switch (key) {
      case 'w':
        return count >= 2;
      case 'x':
      case 'j':
        return count >= 2 && vowelSeen;
      case 'd':
        return count == 3;
      // Ba nguyên âm ở CUỐI từ là kéo dài ("hellooo"), không phải bỏ mũ.
      case 'a':
      case 'e':
      case 'o':
        return count == 3 && next != null;
      case 's':
      case 'f':
      case 'r':
        if (!vowelSeen || count < 2) return false; // chưa có nguyên âm: phụ âm thường
        if (count > 2) return count == 3;
        // ss/ff/rr có thật trong tiếng Anh luôn đứng sau nguyên âm, và chỉ đứng trước
        // một số phụ âm: "message", "offline" — khác với "tesst", "lefft", "worrk".
        if (previous == null || !_isVowel(previous)) return true;
        if (next == null) return key == 'r' || previous == 'y'; // "carr", "dayss"
        if (_isVowel(next)) return false;
        if (key == 's') return 'tckp'.contains(next);
        return key == 'f' ? next == 't' : next != 'h';
      default:
        return false;
    }
  }

  static bool _isVowel(String ch) => 'aeiouy'.contains(ch);
}
