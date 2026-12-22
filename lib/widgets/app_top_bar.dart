import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import 'app_icon.dart';

/// แถบบนของแอป (คอมโพเนนต์ App/TopBar ใน Figma)
/// ปุ่มกลับ · ชื่อหน้า · ปุ่มสลับโหมดสว่าง/มืด · ปุ่มอื่น ๆ ทางขวา
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({
    super.key,
    required this.title,
    this.showBack = false,
    this.showThemeToggle = true,
    this.actions = const [],
    this.onBack,
  });

  final String title;
  final bool showBack;
  final bool showThemeToggle;
  final List<Widget> actions;

  /// กดกลับ (ไม่ใส่ = ปิดหน้านี้)
  final VoidCallback? onBack;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.bgSurface,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: EdgeInsets.only(left: showBack ? 0 : 8, right: 8),
            child: Row(
              children: [
                if (showBack)
                  TopBarButton(
                    icon: 'arrow_left',
                    tooltip: 'กลับ',
                    onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                  ),
                if (showBack) const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.headline.copyWith(color: c.textPrimary),
                  ),
                ),
                if (showThemeToggle)
                  TopBarButton(
                    icon: 'theme',
                    tooltip: 'สลับโหมดสว่าง/มืด',
                    onPressed: ThemeScope.of(context).toggle,
                  ),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ปุ่มไอคอนขนาด 48x48 บนแถบบน
class TopBarButton extends StatelessWidget {
  const TopBarButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  final String icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: AppIcon(icon, size: 24, color: color ?? context.colors.textPrimary),
      ),
    );
  }
}
