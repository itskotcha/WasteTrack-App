import 'package:latlong2/latlong.dart';

import 'backend.dart';

class ReasonCount {
  const ReasonCount(this.reason, this.n);
  final String reason;
  final int n;
}

class RouteReport {
  const RouteReport({
    required this.code,
    required this.name,
    required this.rounds,
    required this.expected,
    required this.collected,
    this.avgMinutes,
  });

  final String code;
  final String name;
  final int rounds;
  final int expected;
  final int collected;
  final double? avgMinutes;

  double? get rate => expected == 0 ? null : collected / expected;
}

class VillageReport {
  const VillageReport({
    required this.moo,
    required this.expected,
    required this.collected,
    required this.complaints,
    this.name,
    this.center,
  });

  final String moo;
  final String? name;
  final int expected;
  final int collected;
  final int complaints;
  final LatLng? center;

  double? get rate => expected == 0 ? null : collected / expected;

  /// "หมู่ 6 บ้านแม่คะ" (จุดทดลองที่ไม่ใช่เลขหมู่แสดงตามที่บันทึกไว้)
  String get label {
    final base = int.tryParse(moo) == null ? moo : 'หมู่ $moo';
    return name == null || name!.isEmpty ? base : '$base $name';
  }
}

class RoundRow {
  const RoundRow({
    required this.route,
    required this.startedAt,
    required this.expected,
    required this.collected,
    required this.skipped,
    required this.failed,
    this.endedAt,
  });

  final String route;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int expected;
  final int collected;
  final int skipped;
  final int failed;
}

/// S8 · รายงานช่วงวันที่ (และข้อมูล S18 รายหมู่บ้าน)
class SupervisorReport {
  const SupervisorReport({
    required this.from,
    required this.to,
    this.route,
    this.rounds = 0,
    this.roundsEnded = 0,
    this.avgMinutes,
    this.expected = 0,
    this.collected = 0,
    this.skipped = 0,
    this.failed = 0,
    this.requestsApproved = 0,
    this.avgPinErrorM,
    this.reasons = const [],
    this.perRoute = const [],
    this.villages = const [],
    this.roundRows = const [],
  });

  final DateTime from;
  final DateTime to;
  final String? route;
  final int rounds;
  final int roundsEnded;
  final double? avgMinutes;
  final int expected;
  final int collected;
  final int skipped;
  final int failed;
  final int requestsApproved;
  final double? avgPinErrorM;
  final List<ReasonCount> reasons;
  final List<RouteReport> perRoute;
  final List<VillageReport> villages;
  final List<RoundRow> roundRows;

  double? get rate => expected == 0 ? null : collected / expected;

  factory SupervisorReport.fromJson(Map<String, dynamic> j) {
    int i(Object? v) => (v as num?)?.toInt() ?? 0;
    double? d(Object? v) => (v as num?)?.toDouble();
    DateTime? t(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();
    return SupervisorReport(
      from: DateTime.parse(j['from'] as String),
      to: DateTime.parse(j['to'] as String),
      route: j['route'] as String?,
      rounds: i(j['rounds']),
      roundsEnded: i(j['rounds_ended']),
      avgMinutes: d(j['avg_minutes']),
      expected: i(j['expected']),
      collected: i(j['collected']),
      skipped: i(j['skipped']),
      failed: i(j['failed']),
      requestsApproved: i(j['requests_approved']),
      avgPinErrorM: d(j['avg_pin_error_m']),
      reasons: [for (final r in (j['reasons'] as List? ?? const [])) ReasonCount(r['reason'] as String, i(r['n']))],
      perRoute: [
        for (final r in (j['per_route'] as List? ?? const []))
          RouteReport(
            code: r['code'] as String,
            name: (r['name'] as String?) ?? r['code'] as String,
            rounds: i(r['rounds']),
            expected: i(r['expected']),
            collected: i(r['collected']),
            avgMinutes: d(r['avg_minutes']),
          ),
      ],
      villages: [
        for (final v in (j['villages'] as List? ?? const []))
          VillageReport(
            moo: '${v['moo']}',
            name: v['name'] as String?,
            expected: i(v['expected']),
            collected: i(v['collected']),
            complaints: i(v['complaints']),
            center: v['lat'] == null ? null : LatLng(d(v['lat'])!, d(v['lng'])!),
          ),
      ],
      roundRows: [
        for (final r in (j['round_rows'] as List? ?? const []))
          RoundRow(
            route: r['route'] as String,
            startedAt: t(r['started_at'])!,
            endedAt: t(r['ended_at']),
            expected: i(r['expected']),
            collected: i(r['collected']),
            skipped: i(r['skipped']),
            failed: i(r['failed']),
          ),
      ],
    );
  }

  /// ไฟล์ CSV รายรอบ (เปิดใน Excel ได้ มี BOM สำหรับภาษาไทย)
  String toCsv() {
    String two(int v) => v.toString().padLeft(2, '0');
    String dt(DateTime? x) => x == null ? '' : '${x.year}-${two(x.month)}-${two(x.day)} ${two(x.hour)}:${two(x.minute)}';
    final b = StringBuffer('\uFEFFเส้นทาง,เริ่ม,จบ,จุดทั้งหมด,เก็บแล้ว,ข้าม,เก็บไม่ได้,ร้อยละเก็บสำเร็จ\n');
    for (final r in roundRows) {
      final pct = r.expected == 0 ? '' : (r.collected * 100 / r.expected).toStringAsFixed(1);
      b.writeln('${r.route},${dt(r.startedAt)},${dt(r.endedAt)},${r.expected},${r.collected},${r.skipped},${r.failed},$pct');
    }
    return b.toString();
  }
}

abstract class ReportRepository {
  Future<SupervisorReport> report(DateTime from, DateTime to, {String? route});
}

class SupabaseReportRepository implements ReportRepository {
  @override
  Future<SupervisorReport> report(DateTime from, DateTime to, {String? route}) async {
    if (!Backend.isReady) throw BackendNotConfigured();
    String day(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final res = await Backend.client.rpc('supervisor_report', params: {
      'p_from': day(from),
      'p_to': day(to),
      'p_route': route,
    });
    return SupervisorReport.fromJson(Map<String, dynamic>.from(res as Map));
  }
}
