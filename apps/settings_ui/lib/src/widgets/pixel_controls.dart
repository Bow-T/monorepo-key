// pixel_controls.dart
// -------------------
// Các control riêng cho màn hình cài đặt: công tắc bật/tắt, nhóm chọn phân đoạn,
// hàng cài đặt có nhãn + mô tả.

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Công tắc bật/tắt: viên thuốc, bật thì nền màu nhấn.
class PixelSwitch extends StatelessWidget {
  const PixelSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AnimatedContainer(
            duration: AppMotion.fast,
            width: 42,
            height: 24,
            padding: const EdgeInsets.all(3),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            decoration: surface(value ? AppColors.accent : t.selected,
                border: value ? AppColors.accent : t.outline, radius: 12),
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: value ? AppColors.onAccent : t.textMuted,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nhóm chọn phân đoạn (vd Telex | VNI): ô đang chọn nổi lên trên nền trầm.
class PixelSegmented<T> extends StatelessWidget {
  const PixelSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  /// Danh sách (giá trị, nhãn) theo thứ tự hiển thị.
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: surface(t.inset, border: t.outline),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (final (v, label) in options) _seg(t, v, label)],
      ),
    );
  }

  Widget _seg(AppTokens t, T v, String label) {
    final selected = v == value;
    return Semantics(
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(v),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AnimatedContainer(
            duration: AppMotion.fast,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            decoration: surface(selected ? t.segment : t.segment.withAlpha(0),
                radius: AppRadii.small),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? t.textPrimary : t.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Một hàng cài đặt: tiêu đề + mô tả phụ bên trái, control bên phải.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.control,
  });

  final String title;
  final String? subtitle;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: Theme.of(context).textTheme.titleMedium),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        control,
      ],
    );
  }
}
