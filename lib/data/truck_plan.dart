import 'dart:convert';

import 'app_prefs.dart';
import 'round_engine.dart';
import 'truck_repository.dart';

DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);
bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// งานของรถคันนี้ในวันหนึ่งตามตารางงาน (S10)
class ScheduledDay {
  const ScheduledDay({
    required this.day,
    this.route,
    this.off = false,
    this.holiday = false,
    this.holidayName,
    this.makeupRoute,
    this.makeupFor,
    this.deferredRoute,
    this.deferredTo,
  });
  final DateTime day;

  /// เส้นทางของวันนี้ (null = ไม่ออกงาน / วันหยุด)
  final String? route;

  /// ไม่ใช่วันทำงาน (เสาร์ อาทิตย์)
  final bool off;
  final bool holiday;
  final String? holidayName;

  /// รอบค้างจากวันหยุดราชการ ที่ต้องเก็บต่อหลังเก็บของวันนี้เสร็จ
  final String? makeupRoute;
  final DateTime? makeupFor;

  /// ถ้าวันนี้เป็นวันหยุดราชการ: เส้นทางที่ค้าง และวันที่จะไปเก็บ
  final String? deferredRoute;
  final DateTime? deferredTo;
}

/// เหตุผลอัตโนมัติของรอบที่ค้างจากวันหยุด
const holidayReason = 'ชดเชยวันหยุดราชการ';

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
  bool mine(String key) => key == b.vehicleId || key == '*';
  return [
    for (final d in s.days)
      () {
        final job = d.jobs.where((j) => mine(j.vehicleKey)).firstOrNull;
        final def = d.deferred.where((j) => mine(j.vehicleKey)).firstOrNull;
        return ScheduledDay(
          day: dateOnly(d.day),
          route: d.holiday ? null : job?.route,
          off: d.off,
          holiday: d.holiday,
          holidayName: d.holidayName,
          makeupRoute: job?.makeupRoute,
          makeupFor: job?.makeupFor == null ? null : dateOnly(job!.makeupFor!),
          deferredRoute: def?.route,
          deferredTo: def?.toDay == null ? null : dateOnly(def!.toDay!),
        );
      }(),
  ];
}

ScheduledDay? scheduledOn(TruckBundle b, DateTime day) =>
    scheduleFor(b).where((d) => sameDay(d.day, day)).firstOrNull;

/// ความคืบหน้าของรอบ: ใช้ข้อมูลในเครื่องก่อน (อาจยังไม่ได้ส่ง) ไม่มีก็ใช้จากเซิร์ฟเวอร์
DayProgress? progressFor(TruckBundle b, DateTime day, String route) =>
    RoundStore.progress(b, day, route) ??
    b.progress.where((p) => sameDay(p.day, day) && p.route == route).firstOrNull;

/// ตัวเลือกใน M13
enum DayOptionKind { past, ahead, today, trial }

class DayOption {
  const DayOption({
    required this.kind,
    required this.day,
    this.route,
    this.progress,
    this.holiday = false,
    this.deferredTo,
  });
  final DayOptionKind kind;
  final DateTime day;
  final bool holiday;

  /// วันหยุดราชการ: ตามตารางจะไปเก็บวันไหน
  final DateTime? deferredTo;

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
      if (d.day.isBefore(today) && (d.route ?? d.deferredRoute) != null)
        DayOption(
          kind: DayOptionKind.past,
          day: d.day,
          route: d.route ?? d.deferredRoute,
          holiday: d.holiday,
          deferredTo: d.deferredTo,
          progress: progressFor(b, d.day, (d.route ?? d.deferredRoute)!),
        ),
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

/// งานวันนี้ตามลำดับที่ต้องเก็บ:
/// 1) ของวันนี้ (หรือที่เลือกไว้ใน M13) 2) รอบที่ค้างจากวันหยุดราชการ (ถ้ามี และยังไม่ได้เลือกรอบนั้นไปแล้ว)
List<TruckJob> jobsToday(TruckBundle b, DateTime now) {
  final sched = scheduledOn(b, now);
  final chosen = ChosenJob.load(now);
  final first = chosen ?? (sched?.route == null ? null : TruckJob(route: sched!.route!));
  final makeup = sched?.makeupRoute == null
      ? null
      : TruckJob(route: sched!.makeupRoute!, makeupFor: sched.makeupFor, reason: holidayReason);
  return [
    if (first != null) first,
    if (makeup != null &&
        !(first?.makeupFor != null && makeup.makeupFor != null && sameDay(first!.makeupFor!, makeup.makeupFor!)))
      makeup,
  ];
}

/// งานแรกของวันนี้ (null = วันนี้ไม่ออกงาน)
TruckJob? jobToday(TruckBundle b, DateTime now) => jobsToday(b, now).firstOrNull;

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
