import 'dart:convert';

import 'app_prefs.dart';
import 'truck_repository.dart';

DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);
bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// งานของรถคันนี้ในวันหนึ่งตามตารางงาน (S10)
class ScheduledDay {
  const ScheduledDay({required this.day, this.route, this.holiday = false, this.holidayName});
  final DateTime day;
  final String? route;
  final bool holiday;
  final String? holidayName;
}

/// เหตุผลที่ทำแทนวันอื่น (M13)
const makeupReasons = ['ชดเชยวันหยุดราชการ', 'รถเสีย', 'อื่น ๆ'];

/// งานที่จะทำวันนี้: ตามตาราง หรือเลือกทำแทนวันอื่น (makeupFor)
class TruckJob {
  const TruckJob({required this.route, this.makeupFor, this.reason});
  final String route;
  final DateTime? makeupFor;
  final String? reason;

  bool get isMakeup => makeupFor != null;
}

/// ตารางงานของรถคันนี้ในช่วงที่มีในเครื่อง
List<ScheduledDay> scheduleFor(TruckBundle b) {
  final s = b.schedule;
  if (s == null) return const [];
  return [
    for (final d in s.days)
      if (d.holiday)
        ScheduledDay(day: dateOnly(d.day), holiday: true, holidayName: d.holidayName)
      else
        ScheduledDay(
          day: dateOnly(d.day),
          route: d.jobs
              .where((j) => j.vehicleKey == b.vehicleId || j.vehicleKey == '*')
              .map((j) => j.route)
              .firstOrNull,
        ),
  ];
}

ScheduledDay? scheduledOn(TruckBundle b, DateTime day) =>
    scheduleFor(b).where((d) => sameDay(d.day, day)).firstOrNull;

DayProgress? progressFor(TruckBundle b, DateTime day, String route) =>
    b.progress.where((p) => sameDay(p.day, day) && p.route == route).firstOrNull;

/// ตัวเลือกใน M13
enum DayOptionKind { past, ahead, today }

class DayOption {
  const DayOption({required this.kind, required this.day, this.route, this.progress});
  final DayOptionKind kind;
  final DateTime day;

  /// null = วันนี้ไม่มีรอบ (ไม่ออกงาน)
  final String? route;
  final DayProgress? progress;
}

/// ตัวเลือกวันที่จะเก็บแทน: 3 วันทำงานล่าสุดที่ผ่านมา (ที่ยังเก็บไม่ครบขึ้นก่อน), 2 วันทำงานถัดไป, และตามตารางวันนี้
List<DayOption> dayOptions(TruckBundle b, DateTime now) {
  final today = dateOnly(now);
  final days = scheduleFor(b);
  final past = [
    for (final d in days.reversed)
      if (d.day.isBefore(today) && d.route != null)
        DayOption(kind: DayOptionKind.past, day: d.day, route: d.route, progress: progressFor(b, d.day, d.route!)),
  ].take(3).toList()
    ..sort((a, b) {
      final ca = a.progress?.complete ?? false ? 1 : 0;
      final cb = b.progress?.complete ?? false ? 1 : 0;
      return ca != cb ? ca - cb : b.day.compareTo(a.day);
    });
  final ahead = [
    for (final d in days)
      if (d.day.isAfter(today) && d.route != null) DayOption(kind: DayOptionKind.ahead, day: d.day, route: d.route),
  ].take(2);
  final mine = scheduledOn(b, today);
  return [
    ...past,
    ...ahead,
    DayOption(
      kind: DayOptionKind.today,
      day: today,
      route: mine?.route,
      progress: mine?.route == null ? null : progressFor(b, today, mine!.route!),
    ),
  ];
}

/// งานวันนี้: ที่เลือกไว้ใน M13 (ถ้าเลือกวันนี้) ไม่อย่างนั้นตามตาราง
TruckJob? jobToday(TruckBundle b, DateTime now) {
  final chosen = ChosenJob.load(now);
  if (chosen != null) return chosen;
  final r = scheduledOn(b, now)?.route;
  return r == null ? null : TruckJob(route: r);
}

/// ที่เลือกไว้ใน M13 จำไว้เฉพาะวันนั้น
class ChosenJob {
  static TruckJob? load(DateTime now) {
    final raw = AppPrefs.instance.truckChoice;
    if (raw == null) return null;
    try {
      final j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (!sameDay(DateTime.parse(j['date'] as String), now)) return null;
      final route = j['route'] as String?;
      if (route == null) return null;
      return TruckJob(
        route: route,
        makeupFor: j['makeup_for'] == null ? null : DateTime.parse(j['makeup_for'] as String),
        reason: j['reason'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  /// job = null คือกลับไปใช้ตามตาราง
  static Future<void> save(DateTime now, TruckJob? job) => AppPrefs.instance.setTruckChoice(
        job == null
            ? null
            : jsonEncode({
                'date': dateOnly(now).toIso8601String(),
                'route': job.route,
                'makeup_for': job.makeupFor?.toIso8601String(),
                'reason': job.reason,
              }),
      );
}
