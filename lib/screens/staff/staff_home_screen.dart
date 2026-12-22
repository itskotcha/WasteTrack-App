import 'package:flutter/material.dart';

import '../../data/auth_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu_sheet.dart';
import '../../widgets/app_top_bar.dart';

/// หน้าหลักเจ้าหน้าที่ (ชั่วคราว) — S2 ภาพรวมวันนี้ / C1 เคาน์เตอร์ จะทำในขั้นถัดไป
class StaffHomeScreen extends StatelessWidget {
  const StaffHomeScreen({super.key, required this.account});

  final StaffAccount account;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final next = account.role == StaffRole.counter
        ? 'หน้าบันทึกเรื่องแทนประชาชน (C1)'
        : 'หน้าภาพรวมวันนี้ (S2)';
    return Scaffold(
      appBar: AppTopBar(
        title: account.role == StaffRole.counter ? 'เคาน์เตอร์' : 'ภาพรวมวันนี้',
        actions: [
          TopBarButton(
            icon: 'more',
            tooltip: 'เมนู',
            onPressed: () => showAppMenuSheet(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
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
                  decoration: BoxDecoration(color: c.tintAccent, borderRadius: BorderRadius.circular(12)),
                  child: AppIcon('users', size: 22, color: c.accentPrimary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account.displayName, style: AppText.headline.copyWith(color: c.textPrimary)),
                      Text(
                        '${account.roleLabel} · ${account.email}',
                        style: AppText.caption.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
                if (account.isAdmin)
                  Container(
                    key: const Key('admin-badge'),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.tintTruck,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('ผู้ดูแลระบบ', style: AppText.caption.copyWith(color: c.statusTruck)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'เข้าสู่ระบบแล้ว $next จะเพิ่มในขั้นถัดไป',
            style: AppText.body.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}
