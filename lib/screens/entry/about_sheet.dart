import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icon.dart';

/// OV15 · เกี่ยวกับแอป (แตะโลโก้ที่หน้าแรก)
Future<void> showAboutAppSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final c = context.colors;
      Widget row(String icon, String title, String detail) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                AppIcon(icon, size: 22, color: c.accentPrimary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                      Text(detail, style: AppText.caption.copyWith(color: c.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('WasteTrack', style: AppText.headline.copyWith(color: c.textPrimary)),
              const SizedBox(height: 8),
              row('truck', 'ระบบติดตามรถเก็บขยะ', 'องค์การบริหารส่วนตำบลแม่คะ อำเภอฝาง จังหวัดเชียงใหม่'),
              row('users', 'เวอร์ชันต้นแบบ 0.2.0', 'โครงงานวิศวกรรมซอฟต์แวร์ มทร.ล้านนา'),
              const SizedBox(height: 12),
              SizedBox(
                height: 64,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.bgSubtle,
                    foregroundColor: c.textPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    textStyle: AppText.headline,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('ปิด'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
