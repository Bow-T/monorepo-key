// blinking_square_test.dart
// -------------------------
// Đèn nháy trên header từng dùng ticker chạy liên tục: cả cửa sổ Cài đặt vẽ lại
// 60–120 lần/giây chỉ để đổi 2 trạng thái -> CPU/GPU chạy suốt, cuộn giật.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bow_settings/src/widgets/pixel.dart';

Color? _color(WidgetTester tester) => tester
    .widget<Container>(
      find.descendant(
        of: find.byType(BlinkingSquare),
        matching: find.byType(Container),
      ),
    )
    .color;

void main() {
  const color = Color(0xFF6FB83C);

  testWidgets('giữa hai lần nháy không đòi vẽ khung hình nào', (tester) async {
    await tester.pumpWidget(const Center(child: BlinkingSquare(color: color)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('vẫn nháy: sáng rồi mờ rồi sáng', (tester) async {
    await tester.pumpWidget(const Center(child: BlinkingSquare(color: color)));
    final seen = <Color?>{_color(tester)};
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      seen.add(_color(tester));
    }
    expect(seen, {color, color.withValues(alpha: 0.25)});
  });

  testWidgets('gỡ khỏi màn hình thì dừng hẳn', (tester) async {
    await tester.pumpWidget(const Center(child: BlinkingSquare(color: color)));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
