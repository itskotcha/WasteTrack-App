
import 'package:flutter/material.dart';

import '../../app_version.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_sheet.dart';

/// OV15 · เกี่ยวกับแอป (แตะโลโก้ที่หน้าแรก หรือเลือกจากเมนู)
Future<void> showAboutAppSheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    title: 'WasteTrack',
    children: (ctx) => [
      SheetRow(
        icon: 'truck',
        iconColor: ctx.colors.accentPrimary,
        title: 'ระบบติดตามรถเก็บขยะ',
        subtitle: 'องค์การบริหารส่วนตำบลแม่คะ อำเภอฝาง จังหวัดเชียงใหม่',
        divider: false,
      ),
      SheetRow(
        icon: 'settings',
        iconColor: ctx.colors.accentPrimary,
        title: 'เวอร์ชันต้นแบบ $appVersion',
        subtitle: 'โครงงานวิศวกรรมซอฟต์แวร์ มทร.ล้านนา',
      ),
    ],
  );
}
