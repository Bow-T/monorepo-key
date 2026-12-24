import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import '../theme/app_theme.dart';

/// Khối giao diện dùng chung (Guildhall): nền phẳng, bo góc, viền mảnh. Giữ tiền tố
/// `Pixel` cho đỡ xáo trộn mọi nơi gọi.

/// Thẻ: nền + viền mảnh + bo góc.
class PixelPanel extends StatelessWidget {
  const PixelPanel({
    super.key,
    required this.child,
    this.padding,
    this.fill,
    this.borderColor,
    this.radius = AppRadii.control,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? fill;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: padding,
      decoration: surface(fill ?? t.panel,
          border: borderColor ?? t.outline, radius: radius),
      child: child,
    );
  }
}

/// Nút chữ. Không truyền [color] = nút thường (nền trầm); [AppColors.accent] cho
/// hành động chính, [AppColors.red] cho hành động phá huỷ.
class PixelButton extends StatefulWidget {
  const PixelButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.expand = true,
    this.height = 40,
    this.small = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final bool expand;
  final double height;
  final bool small;

  @override
  State<PixelButton> createState() => _PixelButtonState();
}

class _PixelButtonState extends State<PixelButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final enabled = widget.onPressed != null;
    final color = enabled ? widget.color : null;
    final text = !enabled
        ? t.textMuted
        : color == null
            ? t.textPrimary
            : ThemeData.estimateBrightnessForColor(color) == Brightness.light
                ? AppColors.onAccent
                : Colors.white;
    final fill = color == null
        ? (_hover && enabled ? t.selected : t.inset)
        : (_hover ? Color.alphaBlend(Colors.black12, color) : color);

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          width: widget.expand ? double.infinity : null,
          height: widget.height,
          padding: EdgeInsets.symmetric(horizontal: widget.small ? 12 : 16),
          decoration: surface(fill, border: color == null ? t.outline : fill),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: widget.small ? 14 : 16, color: text),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: text,
                    fontSize: widget.small ? 12 : 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nút chỉ có icon.
class PixelIconButton extends StatefulWidget {
  const PixelIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = 32,
    this.iconSize = 16,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final double size;
  final double iconSize;
  final String? tooltip;
  final Color? color;

  @override
  State<PixelIconButton> createState() => _PixelIconButtonState();
}

class _PixelIconButtonState extends State<PixelIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final btn = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: surface(_hover ? t.selected : t.inset, border: t.outline),
          child: Icon(
            widget.icon,
            size: widget.iconSize,
            color: widget.color ?? (_hover ? t.textPrimary : t.textSecondary),
          ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: btn);
    }
    return btn;
  }
}

/// Nhãn nhỏ có chấm màu.
class PixelBadge extends StatelessWidget {
  const PixelBadge({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: surface(t.inset, radius: AppRadii.small),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: t.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

/// Trạng thái bộ gõ + nút đổi sáng / tối ở header.
class PixelStatusToggle extends StatelessWidget {
  const PixelStatusToggle({
    super.key,
    required this.ready,
    required this.onToggleTheme,
  });

  /// Đang gõ tiếng Việt (true) hay cho phím đi thẳng (false).
  final bool ready;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: surface(t.inset, border: t.outline),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Dot(color: ready ? t.accentText : t.textMuted),
              const SizedBox(width: 8),
              Text(
                ready ? 'Tiếng Việt' : 'Tiếng Anh',
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        PixelIconButton(
          icon: t.isDark ? Iconsax.sun_1 : Iconsax.moon,
          tooltip: 'Đổi sáng/tối',
          onPressed: onToggleTheme,
        ),
      ],
    );
  }
}

/// Hiện dần một lần khi xuất hiện.
class PixelFadeIn extends StatefulWidget {
  const PixelFadeIn({super.key, required this.child});
  final Widget child;

  @override
  State<PixelFadeIn> createState() => _PixelFadeInState();
}

class _PixelFadeInState extends State<PixelFadeIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: AppMotion.medium)..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: _c, child: widget.child);
  }
}

/// Dựng lại [builder] khi chuột vào / ra.
class PixelHover extends StatefulWidget {
  const PixelHover({super.key, required this.builder, this.onTap});
  final VoidCallback? onTap;
  final Widget Function(bool hovering) builder;

  @override
  State<PixelHover> createState() => _PixelHoverState();
}

class _PixelHoverState extends State<PixelHover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: widget.builder(_hover),
      ),
    );
  }
}
