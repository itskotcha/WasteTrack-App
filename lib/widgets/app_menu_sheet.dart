
import 'package:flutter/material.dart';

import '../app.dart';
import '../app_version.dart';
import '../data/app_prefs.dart';
import '../screens/entry/about_sheet.dart';
import '../screens/entry/role_select_screen.dart';
import '../theme/app_colors.dart';
import '../theme/theme_controller.dart';
import 'app_sheet.dart';

/// OV4 · เมนู (ปุ่มจุดสามจุดบนแถบบน)
Future<void> showAppMenuSheet(BuildContext context) {
  final theme = ThemeScope.of(context);
  return showAppSheet<void>(
    context,
    title: 'เมนู',
    children: (ctx) => [
      SheetRow(
        icon: 'theme',
        title: 'สลับโหมดสว่าง / มืด',
        subtitle: 'หรือกดไอคอนวงกลมครึ่งดวงบนแถบบน',
        divider: false,
        onTap: () {
          theme.toggle();
          Navigator.of(ctx).pop();
        },
      ),
      SheetRow(
        icon: 'alert',
        title: 'ช่วยเหลือ',
        subtitle: 'วิธีใช้และเบอร์ติดต่อ อบต.',
        onTap: () {
          Navigator.of(ctx).pop();
          _showHelp(context);
        },
      ),
      SheetRow(
        icon: 'settings',
        title: 'เกี่ยวกับแอป',
        subtitle: 'WasteTrack $appVersion',
        onTap: () {
          Navigator.of(ctx).pop();
          showAboutAppSheet(context);
        },
      ),
      SheetRow(
        icon: 'arrow_left',
        iconColor: ctx.colors.statusFailed,
        title: 'ออกจากระบบ / เปลี่ยนการใช้งาน',
        titleColor: ctx.colors.statusFailed,
        onTap: () async {
          await AppServices.instance.auth.signOut();
          await AppPrefs.instance.setRole(null);
          if (!ctx.mounted) return;
          Navigator.of(ctx).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const RoleSelectScreen()),
            (_) => false,
          );
        },
      ),
    ],
  );
}

Future<void> _showHelp(BuildContext context) {
  return showAppSheet<void>(
    context,
    title: 'ช่วยเหลือ',
    children: (ctx) => const [
      SheetRow(
        icon: 'map',
        title: 'ดูรถและจุดเก็บ',
        subtitle: 'หมุดสีเขียวคือจุดที่เก็บแล้ววันนี้ สีเทาคือยังไม่ถึง จุดสีฟ้าคือรถขยะ',
        divider: false,
      ),
      SheetRow(
        icon: 'alert',
        title: 'แจ้งปัญหาขยะ',
        subtitle: 'กดปุ่มด้านล่างของหน้าแรก เลือกประเภท ใส่รายละเอียด แล้วกดส่งเรื่อง',
      ),
      SheetRow(
        icon: 'home',
        title: 'ติดต่อ อบต.แม่คะ',
        subtitle: 'ในวันและเวลาราชการ หรือแจ้งที่เคาน์เตอร์ อบต.',
      ),
    ],
  );
}
