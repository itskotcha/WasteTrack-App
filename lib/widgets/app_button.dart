import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

enum ButtonStyleKind { primary, secondary, outline, danger }

enum ButtonSize { large, medium }

/// ปุ่มตามคอมโพเนนต์ Button ใน Figma
/// Large = สูง 64 มุม 16 ตัวอักษร 22 หนา · Medium = สูง 48 มุม 12 ตัวอักษร 16
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = ButtonStyleKind.primary,
    this.size = ButtonSize.large,
    this.icon,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final ButtonStyleKind kind;
  final ButtonSize size;
  final Widget? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final large = size == ButtonSize.large;
    final (bg, fg, border) = switch (kind) {
      ButtonStyleKind.primary => (c.accentPrimary, c.textOnAccent, null),
      ButtonStyleKind.secondary => (c.bgSubtle, c.textPrimary, null),
      ButtonStyleKind.outline => (Colors.transparent, c.textPrimary, c.borderDefault),
      ButtonStyleKind.danger => (c.statusFailed, c.textOnAccent, null),
    };
    final radius = BorderRadius.circular(large ? 16 : 12);
    final text = large ? AppText.buttonLarge : AppText.bodyStrong;
    final disabled = onPressed == null || loading;

    return Opacity(
      opacity: disabled && !loading ? 0.45 : 1,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: border == null ? BorderSide.none : BorderSide(color: border, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          child: SizedBox(
            height: large ? 64 : 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading)
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
                    )
                  else if (icon != null)
                    IconTheme(data: IconThemeData(color: fg), child: icon!),
                  if (loading || icon != null) const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.copyWith(color: fg),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// แถบปุ่มล่างของหน้า (พื้น surface เส้นขอบบน)
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.bgSurface,
        border: Border(top: BorderSide(color: c.borderDefault)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Row(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: children[i]),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
