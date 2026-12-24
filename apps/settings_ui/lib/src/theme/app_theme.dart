import 'package:flutter/material.dart';

/// Guildhall — hệ thiết kế của app cài đặt, cùng bảng màu với các cửa sổ native
/// (`enum Pixel` trong apps/macos_ime/App/ClipboardHistoryWindow.swift). Đổi màu ở
/// một bên thì đổi cả bên kia.
///
/// Nền giấy ấm / than ấm, bo góc, viền mảnh 1px, một màu nhấn xanh chanh, chữ hệ
/// thống (không khai fontFamily: SF trên macOS, Segoe UI trên Windows).
class AppColors {
  AppColors._();

  /// Xanh chanh rất sáng: chữ trên nó luôn là [onAccent]; chữ / icon xanh trên nền
  /// thường thì dùng [AppTokens.accentText].
  static const Color accent = Color(0xFFB8F03C);
  static const Color onAccent = Color(0xFF1B1B18);
  static const Color red = Color(0xFFC63D2A); // nền nút phá huỷ, chữ trắng
}

/// Màu đổi theo sáng / tối.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.brightness,
    required this.background,
    required this.panel,
    required this.inset,
    required this.selected,
    required this.segment,
    required this.outline,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentText,
    required this.danger,
    required this.warning,
  });

  final Brightness brightness;

  final Color background; // nền cửa sổ
  final Color panel; // thẻ, hộp thoại
  final Color inset; // ô nhập, nút thường, thẻ con
  final Color selected; // mục đang chọn / đang rê chuột
  final Color segment; // ô đang chọn trong nhóm phân đoạn, nổi trên inset
  final Color outline;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accentText;
  final Color danger;
  final Color warning;

  bool get isDark => brightness == Brightness.dark;

  static const AppTokens light = AppTokens(
    brightness: Brightness.light,
    background: Color(0xFFF0EEE6),
    panel: Color(0xFFFAF9F5),
    inset: Color(0xFFECEAE3),
    selected: Color(0xFFDFDDD3),
    segment: Color(0xFFFFFFFF),
    outline: Color(0xFFD9D6CA),
    textPrimary: Color(0xFF1B1B18),
    textSecondary: Color(0xFF4A483F),
    textMuted: Color(0xFF66645A),
    accentText: Color(0xFF3F6B0B),
    danger: Color(0xFFB83222),
    warning: Color(0xFF7D5200),
  );

  static const AppTokens dark = AppTokens(
    brightness: Brightness.dark,
    background: Color(0xFF141412),
    panel: Color(0xFF1E1E1B),
    inset: Color(0xFF2A2A26),
    selected: Color(0xFF3A3933),
    segment: Color(0xFF4A4942),
    outline: Color(0xFF3D3C36),
    textPrimary: Color(0xFFF3F1E9),
    textSecondary: Color(0xFFCBC8BC),
    textMuted: Color(0xFFA19E91),
    accentText: AppColors.accent,
    danger: Color(0xFFF0806E),
    warning: Color(0xFFF2C94C),
  );

  // Chỉ có hai bộ cố định, không nơi nào chỉnh lẻ từng màu.
  @override
  AppTokens copyWith() => this;

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    return t < 0.5 ? this : other;
  }
}

class AppRadii {
  AppRadii._();
  static const double panel = 14;
  static const double control = 8;
  static const double small = 6;
}

class AppSpacing {
  AppSpacing._();
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 20;
  static const double lg = 28;
}

class AppMotion {
  AppMotion._();
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration medium = Duration(milliseconds: 160);
}

/// Nền bo góc + viền mảnh dùng cho ô nhập, hàng, thẻ.
BoxDecoration surface(Color fill,
        {Color? border, double radius = AppRadii.control}) =>
    BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(radius),
      border: border == null ? null : Border.all(color: border),
    );

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(AppTokens.light);
  static ThemeData dark() => _build(AppTokens.dark);

  static ThemeData _build(AppTokens t) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: t.brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        brightness: t.brightness,
      ).copyWith(
        primary: t.accentText,
        surface: t.panel,
        onSurface: t.textPrimary,
      ),
      scaffoldBackgroundColor: t.background,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      extensions: <ThemeExtension<dynamic>>[t],
      textTheme: _textTheme(t),
    );
    // Style của hộp thoại / thông báo THAY hẳn style kế thừa, nên phải dựng từ
    // textTheme đã gắn font của nền tảng, không tự tạo TextStyle trần.
    final text = base.textTheme;
    return base.copyWith(
      dialogTheme: DialogThemeData(
        backgroundColor: t.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.panel),
          side: BorderSide(color: t.outline),
        ),
        titleTextStyle: text.titleMedium?.copyWith(fontSize: 15),
        contentTextStyle: text.bodyMedium,
      ),
      // Luôn nền tối ở cả hai chế độ, như thông báo nổi của phần native.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTokens.dark.panel,
        contentTextStyle:
            text.bodyMedium?.copyWith(color: AppTokens.dark.textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AppTokens.dark.outline),
        ),
        insetPadding: const EdgeInsets.all(AppSpacing.md),
      ),
    );
  }

  static TextTheme _textTheme(AppTokens t) {
    return TextTheme(
      titleLarge: TextStyle(
        color: t.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: TextStyle(
        color: t.textPrimary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      bodyMedium: TextStyle(color: t.textSecondary, fontSize: 13, height: 1.35),
      bodySmall: TextStyle(color: t.textMuted, fontSize: 12, height: 1.35),
    );
  }
}

extension AppTokensX on BuildContext {
  AppTokens get tokens =>
      Theme.of(this).extension<AppTokens>() ?? AppTokens.light;
}
