import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';
import 'app_icon.dart';

/// แผ่นเลื่อนขึ้นจากด้านล่าง (OV4–OV15 ใน Figma)
/// grabber · หัวข้อ · รายการ · ปุ่มล่าง
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext sheetContext) children,
  String? buttonLabel = 'ปิด',
  VoidCallback? onButton,
  ButtonStyleKind buttonKind = ButtonStyleKind.secondary,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colors.bgSurface,
    barrierColor: const Color(0x80000000),
    builder: (sheetContext) {
      final c = sheetContext.colors;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.borderDefault,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(title, style: AppText.headline.copyWith(color: c.textPrimary)),
                ...children(sheetContext),
                if (buttonLabel != null) ...[
                  const SizedBox(height: 12),
                  AppButton(
                    label: buttonLabel,
                    kind: buttonKind,
                    onPressed: onButton ?? () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// แถวในแผ่น: ไอคอน · ข้อความหลัก · คำอธิบาย (มีเส้นคั่นด้านบนเมื่อไม่ใช่แถวแรก)
class SheetRow extends StatelessWidget {
  const SheetRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.titleColor,
    this.divider = true,
    this.onTap,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final String? icon;
  final Color? iconColor;
  final Color? titleColor;
  final bool divider;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: divider ? Border(top: BorderSide(color: c.borderDefault)) : null,
        ),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            if (icon != null) ...[
              AppIcon(icon!, size: 22, color: iconColor ?? c.textSecondary),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.body.copyWith(color: titleColor ?? c.textPrimary)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: AppText.caption.copyWith(color: c.textSecondary)),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}
