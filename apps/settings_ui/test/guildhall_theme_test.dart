// guildhall_theme_test.dart
// -------------------------
// Chữ phải đọc được trên mọi nền của theme (WCAG AA 4.5:1), và không trang nào tràn
// chữ ở cỡ cửa sổ mặc định, cả sáng lẫn tối.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bow_settings/src/pages/clipboard_history_overlay.dart';
import 'package:bow_settings/src/pages/onboarding_screen.dart';
import 'package:bow_settings/src/pages/settings_page.dart';
import 'package:bow_settings/src/theme/app_theme.dart';
import 'package:bow_settings/src/widgets/pixel.dart';
import 'package:bow_settings/src/widgets/pixel_controls.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

/// Font test mặc định vẽ mỗi chữ thành một ô vuông rộng, tràn giả khắp nơi. Nạp
/// Roboto đi kèm Flutter SDK để đo bề rộng chữ gần thật.
Future<void> _loadRoboto() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold']) {
    loader.addFont(File('$dir/Roboto-$w.ttf')
        .readAsBytes()
        .then((b) => ByteData.sublistView(b)));
  }
  await loader.load();
}

const _tabs = [
  'Bộ gõ', 'Phím tắt', 'Clipboard', 'Chụp hình', 'Gõ tắt', 'Tự sửa lỗi',
  'Chuyển mã', 'Thống kê', 'Sửa lỗi', 'Cập nhật', 'Thông tin', //
];

void main() {
  setUpAll(_loadRoboto);

  for (final t in [AppTokens.light, AppTokens.dark]) {
    final mode = t.isDark ? 'tối' : 'sáng';

    test('Chữ đọc được trên mọi nền — $mode', () {
      final texts = {
        'textPrimary': t.textPrimary,
        'textSecondary': t.textSecondary,
        'textMuted': t.textMuted,
        'accentText': t.accentText,
        'danger': t.danger,
        'warning': t.warning,
      };
      final fills = {
        'background': t.background,
        'panel': t.panel,
        'inset': t.inset,
      };
      for (final MapEntry(key: name, value: fg) in texts.entries) {
        for (final MapEntry(key: bg, value: fill) in fills.entries) {
          expect(_contrast(fg, fill), greaterThanOrEqualTo(4.5),
              reason: '$name trên $bg');
        }
      }
      // Mục đang chọn / rê chuột và ô phân đoạn chỉ dùng chữ chính, phụ, nhấn.
      for (final fill in [t.selected, t.segment]) {
        expect(_contrast(t.textPrimary, fill), greaterThanOrEqualTo(4.5));
      }
      expect(_contrast(t.textSecondary, t.selected), greaterThanOrEqualTo(4.5));
      expect(_contrast(t.accentText, t.selected), greaterThanOrEqualTo(4.5));
    });

    testWidgets('Không trang nào tràn chữ — $mode', (tester) async {
      tester.view
        ..physicalSize = const Size(920, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final theme = t.isDark ? AppTheme.dark() : AppTheme.light();

      await tester.pumpWidget(MaterialApp(
          theme: theme, home: SettingsPage(onToggleTheme: () {})));
      for (final tab in _tabs) {
        await tester.tap(find.text(tab).first);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'trang $tab');
      }

      await tester.pumpWidget(
          MaterialApp(theme: theme, home: OnboardingScreen(onContinue: () {})));
      expect(tester.takeException(), isNull, reason: 'màn cấp quyền');

      await tester.pumpWidget(
          MaterialApp(theme: theme, home: const ClipboardHistoryOverlay()));
      expect(tester.takeException(), isNull, reason: 'lịch sử clipboard');
    });
  }

  test('Chữ trên nút màu nhấn và nút đỏ đọc được', () {
    expect(_contrast(AppColors.onAccent, AppColors.accent),
        greaterThanOrEqualTo(4.5));
    expect(_contrast(Colors.white, AppColors.red), greaterThanOrEqualTo(4.5));
  });

  test('Hộp thoại, thông báo giữ font của nền tảng', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final family = theme.textTheme.bodyMedium!.fontFamily;
      expect(family, isNotNull);
      expect(theme.dialogTheme.titleTextStyle!.fontFamily, family);
      expect(theme.dialogTheme.contentTextStyle!.fontFamily, family);
      expect(theme.snackBarTheme.contentTextStyle!.fontFamily, family);
    }
  });

  testWidgets('Nút chọn màu chữ theo nền; nút tắt không ăn bấm', (tester) async {
    Color labelColor(String s) =>
        tester.widget<Text>(find.text(s)).style!.color!;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Column(children: [
        PixelButton(label: 'Lưu', color: AppColors.accent, onPressed: () {}),
        PixelButton(label: 'Xoá', color: AppColors.red, onPressed: () {}),
        PixelButton(label: 'Huỷ', onPressed: () {}),
        const PixelButton(label: 'Tắt', color: AppColors.accent, onPressed: null),
      ]),
    ));
    expect(labelColor('Lưu'), AppColors.onAccent);
    expect(labelColor('Xoá'), Colors.white);
    expect(labelColor('Huỷ'), AppTokens.light.textPrimary);
    expect(labelColor('Tắt'), AppTokens.light.textMuted);
  });

  testWidgets('Công tắc và nhóm phân đoạn báo đúng giá trị khi bấm',
      (tester) async {
    bool? toggled;
    String? picked;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Column(children: [
        PixelSwitch(value: false, onChanged: (v) => toggled = v),
        PixelSegmented<String>(
          options: const [('a', 'Sáng'), ('b', 'Tối')],
          value: 'a',
          onChanged: (v) => picked = v,
        ),
      ]),
    ));
    await tester.tap(find.byType(PixelSwitch));
    await tester.tap(find.text('Tối'));
    expect(toggled, isTrue);
    expect(picked, 'b');
  });
}
