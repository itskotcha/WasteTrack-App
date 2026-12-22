import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/app_prefs.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/placeholder_screen.dart';
import '../staff/staff_gate.dart';
import 'about_sheet.dart';

/// E1 · เลือกการใช้งาน — หน้าแรกของแอป
class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key});

  void _open(BuildContext context, String title, String description) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlaceholderScreen(title: title, description: description),
      ),
    );
  }

  /// จำบทบาทที่เลือก แล้วเปิดหน้าหลักของบทบาทนั้นแทนหน้าแรก
  Future<void> _choose(BuildContext context, AppRole role) async {
    await AppPrefs.instance.setRole(role);
    if (!context.mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => homeForRole(role)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: const AppTopBar(title: 'WasteTrack'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Logo(key: const Key('app-logo'), onTap: () => showAboutAppSheet(context)),
              const SizedBox(height: 14),
              Text(
                'ระบบติดตามรถขยะ อบต.แม่คะ',
                style: AppText.title.copyWith(color: c.textPrimary),
              ),
              const SizedBox(height: 14),
              Text(
                'เลือกครั้งแรกครั้งเดียว แอปจะจำไว้ เปลี่ยนได้ในเมนู',
                style: AppText.body.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: 14),
              RoleCard(
                icon: 'home',
                iconColor: c.accentPrimary,
                iconBackground: c.tintAccent,
                title: 'ประชาชน',
                subtitle: 'ดูรถขยะ ดูจุดเก็บ และแจ้งปัญหาขยะ · ไม่ต้องล็อกอิน',
                onTap: () => _choose(context, AppRole.citizen),
              ),
              const SizedBox(height: 14),
              RoleCard(
                icon: 'users',
                iconColor: c.statusTruck,
                iconBackground: c.tintTruck,
                title: 'เจ้าหน้าที่',
                subtitle: 'หัวหน้าฝ่าย และเจ้าหน้าที่หน้าเคาน์เตอร์ · เข้าสู่ระบบ',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const StaffGate()),
                ),
              ),
              const SizedBox(height: 14),
              RoleCard(
                icon: 'qr',
                iconColor: c.statusSkipped,
                iconBackground: c.tintSkipped,
                title: 'มือถือประจำรถ',
                subtitle: 'สแกน QR จากหัวหน้าฝ่ายเพื่อผูกเครื่องกับรถ',
                onTap: () => _open(context, 'มือถือประจำรถ',
                    'หน้าผูกเครื่องกับรถด้วย QR จากหัวหน้าฝ่าย'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'เกี่ยวกับแอป',
      child: Material(
        color: c.accentPrimary,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 64,
            height: 64,
            child: Center(child: AppIcon('truck', size: 32, color: c.textOnAccent)),
          ),
        ),
      ),
    );
  }
}

/// การ์ดเลือกบทบาท (ประชาชน / เจ้าหน้าที่ / มือถือประจำรถ)
class RoleCard extends StatelessWidget {
  const RoleCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.bgSurface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 100),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: AppIcon(icon, size: 22, color: iconColor),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.title.copyWith(color: c.textPrimary)),
                      const SizedBox(height: 4),
                      Text(subtitle, style: AppText.caption.copyWith(color: c.textSecondary)),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Transform.rotate(
                  angle: 3.14159265,
                  child: AppIcon('arrow_left', size: 18, color: c.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
