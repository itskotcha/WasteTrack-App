import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/map_parts.dart';

/// OV7 · เลือกวันเก็บขยะ — คืนค่าวันที่เลือก (หรือ null ถ้าปิด)
Future<CollectionDay?> showDayPicker(
  BuildContext context, {
  required List<CollectionDay> days,
  String? selected,
  bool dismissible = true,
}) {
  return showAppSheet<CollectionDay>(
    context,
    title: 'เลือกวันเก็บขยะ',
    buttonLabel: dismissible ? 'ปิด' : null,
    children: (ctx) {
      final c = ctx.colors;
      return [
        for (var i = 0; i < days.length; i++)
          SheetRow(
            key: ValueKey('day-${days[i].code}'),
            divider: i > 0,
            icon: 'calendar',
            iconColor: days[i].code == selected ? c.accentPrimary : c.textSecondary,
            title: days[i].name,
            titleColor: days[i].code == selected ? c.accentPrimary : null,
            subtitle: [
              if (days[i].villagesLabel.isNotEmpty) days[i].villagesLabel,
              '${days[i].total} จุด',
              if (days[i].code == selected) 'เลือกอยู่',
            ].join(' · '),
            onTap: () => Navigator.of(ctx).pop(days[i]),
          ),
      ];
    },
  );
}

/// OV14 · ข้อมูลจุดถังขยะ (แตะหมุดบนแผนที่)
Future<void> showBinInfoSheet(BuildContext context, BinPoint bin, CollectionDay day) {
  return showAppSheet<void>(
    context,
    title: 'ข้อมูลจุดถังขยะ',
    children: (ctx) {
      final c = ctx.colors;
      final color = binStatusColor(c, bin.status);
      final at = bin.statusAt;
      final when = at == null
          ? null
          : ThaiFormat.isToday(at)
              ? 'วันนี้ ${ThaiFormat.time(at)}'
              : ThaiFormat.dateTime(at);
      final detail = switch (bin.status) {
        BinStatus.pending => 'อยู่ในเส้นทางเก็บ${day.name} · รถยังไม่ถึงจุดนี้',
        BinStatus.collected => 'รถเก็บเรียบร้อยแล้ว${when == null ? '' : ' · $when'}',
        BinStatus.skipped => 'พนักงานกดข้ามจุดนี้${when == null ? '' : ' · $when'}',
        BinStatus.failed => 'เก็บไม่ได้${when == null ? '' : ' · $when'} · แจ้งหัวหน้าฝ่ายแล้ว',
      };
      return [
        SheetRow(
          icon: 'pin',
          iconColor: color,
          divider: false,
          title: 'สถานะ: ${bin.status.label}',
          titleColor: color,
          subtitle: detail,
        ),
        SheetRow(
          icon: 'calendar',
          iconColor: c.accentPrimary,
          title: '${day.name} · จุดที่ ${bin.seq}',
          subtitle: [
            'รหัสจุด ${bin.code}',
            if (bin.note != null && bin.note!.trim().isNotEmpty) bin.note!.trim(),
          ].join(' · '),
        ),
      ];
    },
  );
}

/// สถานะการดึงข้อมูล (ปุ่มเมฆบนแถบบน)
Future<void> showSyncSheet(
  BuildContext context, {
  required DateTime? lastOk,
  required String? error,
  required VoidCallback onRefresh,
}) {
  return showAppSheet<void>(
    context,
    title: 'สถานะการเชื่อมต่อ',
    buttonLabel: 'ดึงข้อมูลตอนนี้',
    onButton: () {
      Navigator.of(context).pop();
      onRefresh();
    },
    children: (ctx) {
      final c = ctx.colors;
      return [
        if (error == null)
          SheetRow(
            icon: 'cloud_check',
            iconColor: c.statusCollected,
            divider: false,
            title: lastOk == null ? 'กำลังเชื่อมต่อ…' : 'อัปเดตล่าสุด ${ThaiFormat.time(lastOk)}',
            titleColor: c.statusCollected,
            subtitle: 'ตำแหน่งรถและสถานะจุดเก็บดึงจากระบบทุก 30 วินาที',
          )
        else
          SheetRow(
            icon: 'cloud_off',
            iconColor: c.statusFailed,
            divider: false,
            title: 'เชื่อมต่อระบบไม่ได้',
            titleColor: c.statusFailed,
            subtitle: error,
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'ถ้าไม่มีสัญญาณ แอปจะลองใหม่ให้เองเมื่อกลับมาออนไลน์',
            style: AppText.caption.copyWith(color: c.textSecondary),
          ),
        ),
      ];
    },
  );
}
