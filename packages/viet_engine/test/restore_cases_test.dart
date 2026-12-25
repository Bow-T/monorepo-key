// restore_cases_test.dart
// -----------------------
// Chạy bộ ca dùng chung "Tự khôi phục tiếng Anh" (spec/restore_cases.tsv) qua bản Dart.
// Bản Swift và C++ nạp đúng file này — bản nào lệch là đỏ.

import 'dart:io';
import 'dart:isolate';

import 'package:test/test.dart';
import 'package:viet_engine/viet_engine.dart';

/// Từ còn lại trên màn hình sau khi gõ [keys] rồi nhấn Space.
String _afterSpace(String keys) {
  final engine = VietEngine();
  var display = '';
  for (final ch in keys.split('')) {
    display = engine.process(ch) ?? '';
  }
  return VietEngine.englishRestoreKeys(rawKeys: keys, display: display) ?? display;
}

/// Mọi vần tiếng Việt (chưa có dấu thanh).
const _rimes = 'a ac ach ai am an ang anh ao ap at au ay ăc ăm ăn ăng ăp ăt '
    'âc âm ân âng âp ât âu ây e ec em en eng eo ep et ê êch êm ên ênh êp êt êu '
    'i ia ich iêc iêm iên iêng iêp iêt iêu im in inh ip it iu '
    'o oa oac oach oai oam oan oang oanh oao oap oat oay oăc oăm oăn oăng oăt '
    'oc oe oen oeo oet oi om on ong oong ooc op ot ô ôc ôi ôm ôn ông ôp ôt '
    'ơ ơi ơm ơn ơp ơt u ua uân uâng uât uây uc uê uêch uênh uêu ui um un ung uơ '
    'up ut uy uya uych uyên uyêt uynh uyt uyu uôc uôi uôm uôn uông uôt '
    'ư ưa ưc ưi ưng ưt ưu ươc ươi ươm ươn ương ươp ươt ươu y yêm yên yêng yêt yêu';

void main() {
  final lib = Isolate.resolvePackageUriSync(Uri.parse('package:viet_engine/'))!;
  final lines =
      File.fromUri(lib.resolve('../spec/restore_cases.tsv')).readAsLinesSync();

  var count = 0;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.isEmpty || line.startsWith('#')) continue;
    final cols = line.split('\t');
    if (cols.length != 2 || cols.contains('')) {
      throw FormatException('restore_cases.tsv dòng ${i + 1}: sai định dạng', line);
    }
    count++;
    test('${cols[0]} + Space -> ${cols[1]}',
        () => expect(_afterSpace(cols[0]), cols[1]));
  }

  test('nạp được bộ ca', () => expect(count, greaterThan(0)));

  test('mọi vần tiếng Việt đều được coi là hợp lệ', () {
    final rejected = [
      for (final r in _rimes.split(' '))
        if (!VietSyllable.isValidToneless(r)) r,
    ];
    expect(rejected, isEmpty);
  });
}
