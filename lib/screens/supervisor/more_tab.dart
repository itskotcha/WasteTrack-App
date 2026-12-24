import 'package:flutter/material.dart';

import '../../app.dart';
import '../../app_version.dart';
import '../../data/app_prefs.dart';
import '../../data/auth_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/placeholder_screen.dart';
import '../entry/role_select_screen.dart';
import 'admin_screens.dart';

/// S9 · เพิ่มเติม
class MoreTab extends StatelessWidget {
  const MoreTab({super.key, required this.account});

  final StaffAccount account;

  Future<void> _logout(BuildContext context) async {
    final nav = Navigator.of(context);
    await AppServices.instance.auth.signOut();
    await AppPrefs.instance.setRole(null);
    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const RoleSelectScreen()), (_) => false);
  }

  void _push(BuildContext context, Widget w) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = [
      ('calendar', 'ตารางงาน', 'รถคันไหนเก็บเส้นทางไหน วันไหน',
          () => _push(context, const PlaceholderScreen(title: 'ตารางงาน', description: 'ตารางงานรายสัปดาห์และงดเก็บวันหยุด (S10) จะเพิ่มในขั้นถัดไป'))),
      ('truck', 'รถและอุปกรณ์', 'ผูกมือถือกับรถด้วย QR', () => _push(context, const VehiclesScreen())),
      ('settings', 'ตั้งค่าการแจ้งเตือน', 'รัศมี จุดล่วงหน้า เกณฑ์ GPS', () => _push(context, const SettingsScreen())),
      ('list', 'ประวัติการแก้ไข', 'ใครแก้อะไร เมื่อไร', () => _push(context, const EditLogScreen())),
      ('map', 'เปิดโหมดรถ (ทดลอง)', 'ดูหน้าจอแบบคนเก็บ',
          () => _push(context, const PlaceholderScreen(title: 'โหมดรถ', description: 'หน้าจอมือถือประจำรถ (M1–M13) จะเพิ่มในขั้นถัดไป'))),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.tintAccent, shape: BoxShape.circle),
                child: Text(
                  account.displayName.characters.first,
                  style: AppText.headline.copyWith(color: c.accentPrimary),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(account.displayName, style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                    Text('${account.roleLabel} · ${account.email}',
                        style: AppText.caption.copyWith(color: c.textSecondary)),
                  ],
                ),
              ),
              if (account.isAdmin)
                Container(
                  key: const Key('admin-badge'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: c.tintTruck, borderRadius: BorderRadius.circular(999)),
                  child: Text('ผู้ดูแลระบบ', style: AppText.caption.copyWith(color: c.statusTruck)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: ValueKey('more-${items[i].$2}'),
                    onTap: items[i].$4,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: BoxDecoration(
                        border: i > 0 ? Border(top: BorderSide(color: c.borderDefault)) : null,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: c.tintAccent, borderRadius: BorderRadius.circular(12)),
                            child: AppIcon(items[i].$1, size: 22, color: c.accentPrimary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(items[i].$2, style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                                Text(items[i].$3, style: AppText.caption.copyWith(color: c.textSecondary)),
                              ],
                            ),
                          ),
                          Transform.rotate(
                            angle: 3.14159265,
                            child: AppIcon('arrow_left', size: 18, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppButton(
          key: const Key('logout'),
          label: 'ออกจากระบบ',
          kind: ButtonStyleKind.outline,
          onPressed: () => _logout(context),
        ),
        const SizedBox(height: 10),
        Text('WasteTrack $appVersion',
            textAlign: TextAlign.center, style: AppText.caption.copyWith(color: c.textSecondary)),
      ],
    );
  }
}
