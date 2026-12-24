import 'package:flutter/material.dart';

import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu_sheet.dart';
import '../../widgets/app_top_bar.dart';

/// งานของรถคันนี้ในวันที่กำหนด จากตารางงาน (S10) ที่โหลดเก็บไว้
({String? route, bool holiday, String? holidayName})? jobFor(TruckBundle b, DateTime day) {
  final s = b.schedule;
  if (s == null) return null;
  for (final d in s.days) {
    if (d.day.year == day.year && d.day.month == day.month && d.day.day == day.day) {
      if (d.holiday) return (route: null, holiday: true, holidayName: d.holidayName);
      final mine = d.jobs.where((j) => j.vehicleKey == b.vehicleId || j.vehicleKey == '*');
      return (route: mine.isEmpty ? null : mine.first.route, holiday: false, holidayName: null);
    }
  }
  return null;
}

/// หน้าหลักมือถือประจำรถ (ชั่วคราว) — M13 เลือกวันปฏิบัติงาน / M3 งานวันนี้ จะต่อในขั้นถัดไป
class TruckHomeScreen extends StatelessWidget {
  const TruckHomeScreen({super.key, required this.plate, required this.bundle});

  final String plate;
  final TruckBundle bundle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final today = DateTime.now();
    final job = jobFor(bundle, today);
    final text = job == null
        ? 'ไม่มีตารางงานของวันนี้ในเครื่อง'
        : job.holiday
            ? 'วันนี้งดเก็บ${job.holidayName == null ? '' : ' · ${job.holidayName}'}'
            : job.route == null
                ? 'วันนี้ไม่มีงานของรถคันนี้'
                : 'งานวันนี้ ${job.route} · เริ่ม ${bundle.schedule!.startTime}';
    return Scaffold(
      appBar: AppTopBar(
        title: 'รถ $plate',
        actions: [TopBarButton(icon: 'more', tooltip: 'เมนู', onPressed: () => showAppMenuSheet(context))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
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
                  child: AppIcon('calendar', size: 22, color: c.accentPrimary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(text, key: const Key('today-job'), style: AppText.headline.copyWith(color: c.textPrimary)),
                      Text(ThaiFormat.weekdayDate(today), style: AppText.caption.copyWith(color: c.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'เลือกวันปฏิบัติงานและหน้างานวันนี้ จะเพิ่มในขั้นถัดไป',
            style: AppText.body.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}
