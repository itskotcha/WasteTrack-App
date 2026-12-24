import 'package:latlong2/latlong.dart';

import 'backend.dart';

/// เส้นทางหนึ่งเส้น (มุมมองหัวหน้าฝ่าย)
class RouteInfo {
  const RouteInfo({
    required this.code,
    required this.name,
    this.villages,
    this.active = 0,
    this.inactive = 0,
    this.mooConfirmed = 0,
  });

  final String code;
  final String name;
  final String? villages;
  final int active;
  final int inactive;
  final int mooConfirmed;

  int get total => active + inactive;
  bool get isTest => code == 'TEST';
  String get title => isTest ? name : '$name · $code';

  factory RouteInfo.fromJson(Map<String, dynamic> j) => RouteInfo(
        code: j['code'] as String,
        name: (j['name'] as String?) ?? j['code'] as String,
        villages: j['villages'] as String?,
        active: (j['active'] as num?)?.toInt() ?? 0,
        inactive: (j['inactive'] as num?)?.toInt() ?? 0,
        mooConfirmed: (j['moo_confirmed'] as num?)?.toInt() ?? 0,
      );
}

/// จุดถังขยะหนึ่งจุด
class BinRecord {
  const BinRecord({
    required this.id,
    required this.code,
    required this.seq,
    required this.position,
    this.active = true,
    this.hasBin = true,
    this.note,
    this.villageMoo,
    this.villageMooGuess,
    this.lastMoveM,
  });

  final String id;
  final String code;
  final int seq;
  final LatLng position;
  final bool active;
  final bool hasBin;
  final String? note;

  /// หมู่ที่ยืนยันแล้ว
  final String? villageMoo;

  /// หมู่ที่คาดจากลำดับจุด (ยังไม่ยืนยัน)
  final String? villageMooGuess;

  /// ย้ายหมุดภายใน 7 วันที่ผ่านมา (เมตร)
  final int? lastMoveM;

  bool get mooConfirmed => villageMoo != null;

  BinRecord copyWith({int? seq}) => BinRecord(
        id: id,
        code: code,
        seq: seq ?? this.seq,
        position: position,
        active: active,
        hasBin: hasBin,
        note: note,
        villageMoo: villageMoo,
        villageMooGuess: villageMooGuess,
        lastMoveM: lastMoveM,
      );

  factory BinRecord.fromJson(Map<String, dynamic> j) => BinRecord(
        id: j['id'] as String,
        code: j['code'] as String,
        seq: (j['seq'] as num).toInt(),
        position: LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble()),
        active: j['active'] != false,
        hasBin: j['has_bin'] != false,
        note: j['note'] as String?,
        villageMoo: j['village_moo'] as String?,
        villageMooGuess: j['village_moo_guess'] as String?,
        lastMoveM: (j['last_move_m'] as num?)?.toInt(),
      );
}

/// ข้อมูลที่ส่งไปบันทึก (id = null คือเพิ่มจุดใหม่)
class BinDraft {
  const BinDraft({
    this.id,
    required this.routeCode,
    required this.code,
    required this.position,
    this.note,
    this.villageMoo,
    this.active = true,
    this.afterSeq,
    this.reason,
  });

  final String? id;
  final String routeCode;
  final String code;
  final LatLng position;
  final String? note;
  final String? villageMoo;
  final bool active;

  /// เพิ่มจุดใหม่ต่อจากลำดับนี้ (null = ท้ายเส้นทาง)
  final int? afterSeq;
  final String? reason;

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'route': routeCode,
        'code': code,
        'lat': position.latitude,
        'lng': position.longitude,
        'note': note,
        'village_moo': villageMoo,
        'active': active,
        if (afterSeq != null) 'after_seq': afterSeq,
        'reason': reason,
      };
}

/// ประวัติการแก้จุดหนึ่งรายการ (S15)
class BinEdit {
  const BinEdit({
    required this.action,
    required this.createdAt,
    this.by,
    this.reason,
    this.moveM,
    this.oldData = const {},
    this.newData = const {},
  });

  final String action; // add | edit | move | reorder | delete
  final DateTime createdAt;
  final String? by;
  final String? reason;
  final int? moveM;
  final Map<String, dynamic> oldData;
  final Map<String, dynamic> newData;

  String get actionLabel => switch (action) {
        'add' => 'เพิ่มจุด',
        'move' => moveM == null ? 'ย้ายหมุด' : 'ย้ายหมุด $moveM ม.',
        'reorder' => 'เปลี่ยนลำดับ ${oldData['seq']} → ${newData['seq']}',
        'delete' => 'ลบจุด',
        _ => 'แก้ไขข้อมูล',
      };

  factory BinEdit.fromJson(Map<String, dynamic> j) {
    int? move;
    if (j['old_lat'] != null && j['new_lat'] != null) {
      final m = const Distance().as(
        LengthUnit.Meter,
        LatLng((j['old_lat'] as num).toDouble(), (j['old_lng'] as num).toDouble()),
        LatLng((j['new_lat'] as num).toDouble(), (j['new_lng'] as num).toDouble()),
      );
      move = m.round();
    }
    return BinEdit(
      action: j['action'] as String,
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      by: j['by'] as String?,
      reason: j['reason'] as String?,
      moveM: move,
      oldData: Map<String, dynamic>.from((j['old_data'] as Map?) ?? const {}),
      newData: Map<String, dynamic>.from((j['new_data'] as Map?) ?? const {}),
    );
  }
}

abstract class RouteAdminRepository {
  Future<List<RouteInfo>> routes();
  Future<List<BinRecord>> bins(String routeCode);

  /// เลขหมู่ทั้งหมดของตำบล ('1'..'15')
  Future<List<String>> villages();
  Future<String> save(BinDraft draft);
  Future<void> delete(String binId, String reason);
  Future<int> reorder(String routeCode, List<String> binIds);
  Future<List<BinEdit>> history(String binId);
}

class SupabaseRouteAdminRepository implements RouteAdminRepository {
  @override
  Future<List<RouteInfo>> routes() async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final res = await Backend.client.rpc('supervisor_routes');
    return [for (final r in (res as List? ?? const [])) RouteInfo.fromJson(Map<String, dynamic>.from(r as Map))];
  }

  @override
  Future<List<BinRecord>> bins(String routeCode) async {
    final res = await Backend.client.rpc('supervisor_route_bins', params: {'p_route': routeCode});
    return [for (final b in (res as List? ?? const [])) BinRecord.fromJson(Map<String, dynamic>.from(b as Map))];
  }

  @override
  Future<List<String>> villages() async {
    final rows = await Backend.client.from('villages').select('moo').order('sort');
    return [for (final r in rows) r['moo'] as String];
  }

  @override
  Future<String> save(BinDraft draft) async {
    final res = await Backend.client.rpc('save_bin', params: {'p': draft.toJson()});
    return res as String;
  }

  @override
  Future<void> delete(String binId, String reason) async {
    await Backend.client.rpc('delete_bin', params: {'p_id': binId, 'p_reason': reason});
  }

  @override
  Future<int> reorder(String routeCode, List<String> binIds) async {
    final res = await Backend.client.rpc('reorder_bins', params: {'p_route': routeCode, 'p_ids': binIds});
    return (res as num).toInt();
  }

  @override
  Future<List<BinEdit>> history(String binId) async {
    final res = await Backend.client.rpc('bin_history', params: {'p_bin': binId});
    return [for (final e in (res as List? ?? const [])) BinEdit.fromJson(Map<String, dynamic>.from(e as Map))];
  }
}

/// รหัสจุดถัดไปตามรูปแบบเดิมของเส้นทาง เช่น MK-02-135 → MK-02-136, T24 → T25
String suggestNextCode(List<BinRecord> bins) {
  final re = RegExp(r'^(.*?)(\d+)$');
  final byPrefix = <String, (int, int)>{}; // prefix -> (max, width)
  for (final b in bins) {
    final m = re.firstMatch(b.code);
    if (m == null) continue;
    final n = int.parse(m.group(2)!);
    final cur = byPrefix[m.group(1)!];
    if (cur == null || n > cur.$1) byPrefix[m.group(1)!] = (n, m.group(2)!.length);
  }
  if (byPrefix.isEmpty) return 'P${bins.length + 1}';
  // ใช้ prefix ที่พบบ่อยที่สุด
  final counts = <String, int>{};
  for (final b in bins) {
    final m = re.firstMatch(b.code);
    if (m != null) counts[m.group(1)!] = (counts[m.group(1)!] ?? 0) + 1;
  }
  final prefix = counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  final (max, width) = byPrefix[prefix]!;
  final taken = {for (final b in bins) b.code};
  var n = max + 1;
  while (taken.contains('$prefix${n.toString().padLeft(width, '0')}')) {
    n++;
  }
  return '$prefix${n.toString().padLeft(width, '0')}';
}

/// เสนอลำดับใหม่แบบ "ไปจุดที่ใกล้ที่สุดถัดไป" เริ่มจากจุดแรกเดิม
List<BinRecord> suggestNearestOrder(List<BinRecord> bins) {
  if (bins.length < 3) return List.of(bins);
  const d = Distance();
  final left = List.of(bins.skip(1));
  final out = [bins.first];
  while (left.isNotEmpty) {
    final last = out.last.position;
    var best = 0;
    var bestM = double.infinity;
    for (var i = 0; i < left.length; i++) {
      final m = d.as(LengthUnit.Meter, last, left[i].position);
      if (m < bestM) {
        bestM = m;
        best = i;
      }
    }
    out.add(left.removeAt(best));
  }
  return out;
}
