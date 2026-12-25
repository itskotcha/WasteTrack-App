import 'dart:math';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'backend.dart';

/// ประเภทปัญหา (ตรงกับค่าในตาราง complaints.type)
enum ComplaintType {
  litter('litter', 'ขยะตกค้าง'),
  brokenBin('broken_bin', 'ถังเสียหาย'),
  roadside('roadside', 'ทิ้งขยะริมทาง'),
  other('other', 'อื่น ๆ');

  const ComplaintType(this.value, this.label);
  final String value;
  final String label;
}

/// รูปที่แนบ (เก็บเป็นไบต์ เพื่อแสดงตัวอย่างและอัปโหลดได้ทันที)
class ComplaintPhoto {
  const ComplaintPhoto(this.bytes, {this.extension = 'jpg'});
  final Uint8List bytes;
  final String extension;
}

/// ข้อมูลผู้แจ้ง (ตามแบบฟอร์มแจ้งจัดเก็บขยะมูลฝอยของ อบต.)
class Reporter {
  const Reporter({
    required this.name,
    required this.citizenId,
    required this.phone,
    this.lineId,
    this.email,
    this.address,
  });

  final String name;

  /// เลขบัตรประจำตัวประชาชน 13 หลัก (ตัวเลขล้วน)
  final String citizenId;
  final String phone;
  final String? lineId;
  final String? email;
  final String? address;

  /// แสดงบนใบรับเรื่องแบบปิดบางส่วน เช่น "x-xxxx-xxxxx-12-3"
  String get maskedCitizenId => citizenId.length == 13
      ? 'x-xxxx-xxxxx-${citizenId.substring(10, 12)}-${citizenId[12]}'
      : '-';
}

/// รายละเอียดสถานที่จัดเก็บขยะ
class CollectionSite {
  const CollectionSite({this.wantsService = false, this.villageName, this.villageNo, this.address});

  /// ขอใช้บริการจัดเก็บขยะมูลฝอย โดยชำระค่าธรรมเนียม
  final bool wantsService;
  final String? villageName;
  final String? villageNo;

  /// ที่อยู่ของสถานที่ใช้บริการจัดเก็บขยะ หรือจุดสังเกต
  final String? address;
}

/// ตรวจเลขบัตรประชาชนไทย (13 หลัก + หลักตรวจสอบ)
bool isValidThaiCitizenId(String digits) {
  if (!RegExp(r'^\d{13}$').hasMatch(digits)) return false;
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    sum += int.parse(digits[i]) * (13 - i);
  }
  return (11 - sum % 11) % 10 == int.parse(digits[12]);
}

/// ข้อมูลที่ประชาชนกรอกในหน้าแจ้งปัญหา (P2)
class ComplaintDraft {
  const ComplaintDraft({
    required this.reporter,
    required this.type,
    required this.detail,
    required this.position,
    required this.place,
    this.site = const CollectionSite(),
    this.routeCode,
    this.photos = const [],
    this.atCounter = false,
  });

  /// บันทึกโดยเจ้าหน้าที่ที่เคาน์เตอร์ อบต. (C1)
  final bool atCounter;

  final Reporter reporter;
  final CollectionSite site;

  final ComplaintType type;
  final String detail;
  final LatLng position;
  final String place;
  final String? routeCode;
  final List<ComplaintPhoto> photos;
}

/// ผลการส่งเรื่อง (P3/P4)
class ComplaintReceipt {
  const ComplaintReceipt({required this.caseNo, required this.createdAt, required this.draft});

  final int caseNo;
  final DateTime createdAt;
  final ComplaintDraft draft;

  /// "#0128"
  String get caseLabel => '#${caseNo.toString().padLeft(4, '0')}';
  String get fileName => 'ใบรับเรื่อง-${caseNo.toString().padLeft(4, '0')}.pdf';
}

/// เรื่องที่บันทึกที่เคาน์เตอร์วันนี้ (C1)
class CounterRecord {
  const CounterRecord({required this.receipt, required this.status});

  final ComplaintReceipt receipt;

  /// new / assigned / resolved
  final String status;

  String get statusLabel => switch (status) {
        'assigned' => 'มอบหมายแล้ว',
        'resolved' => 'แก้ไขแล้ว',
        _ => 'รอดำเนินการ',
      };

  factory CounterRecord.fromJson(Map<String, dynamic> j) {
    final type = ComplaintType.values.firstWhere((t) => t.value == j['type'], orElse: () => ComplaintType.other);
    final village = j['village_no'] as String?;
    return CounterRecord(
      status: j['status'] as String? ?? 'new',
      receipt: ComplaintReceipt(
        caseNo: (j['case_no'] as num).toInt(),
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        draft: ComplaintDraft(
          atCounter: true,
          reporter: Reporter(name: j['reporter'] as String? ?? '-', citizenId: '', phone: j['phone'] as String? ?? '-'),
          site: CollectionSite(villageNo: village),
          type: type,
          detail: j['detail'] as String? ?? '',
          position: LatLng((j['lat'] as num?)?.toDouble() ?? 0, (j['lng'] as num?)?.toDouble() ?? 0),
          place: j['place'] as String? ?? '-',
        ),
      ),
    );
  }
}

abstract class ComplaintRepository {
  Future<ComplaintReceipt> submit(ComplaintDraft draft);

  /// C1: เจ้าหน้าที่บันทึกแทนประชาชน (ต้องล็อกอินเป็นเจ้าหน้าที่)
  Future<ComplaintReceipt> submitAtCounter(ComplaintDraft draft);

  /// C1: เรื่องที่บันทึกที่เคาน์เตอร์วันนี้ (ใหม่สุดก่อน)
  Future<List<CounterRecord>> counterToday();
}

class SupabaseComplaintRepository implements ComplaintRepository {
  static const bucket = 'complaint-photos';

  @override
  Future<ComplaintReceipt> submit(ComplaintDraft d) async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final client = Backend.client;

    // อัปโหลดรูปก่อน แล้วส่ง path ไปพร้อมเรื่อง
    final folder = '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(1 << 32).toRadixString(16)}';
    final paths = <String>[];
    for (var i = 0; i < d.photos.length; i++) {
      final p = d.photos[i];
      final path = '$folder/${i + 1}.${p.extension}';
      await client.storage.from(bucket).uploadBinary(path, p.bytes);
      paths.add(path);
    }

    final res = await client.rpc('submit_report', params: {
      'p': {
        'type': d.type.value,
        'detail': d.detail,
        'route': d.routeCode,
        'place': d.place,
        'lat': d.position.latitude,
        'lng': d.position.longitude,
        'photos': paths,
        'channel': 'citizen_app',
        'reporter': d.reporter.name,
        'citizen_id': d.reporter.citizenId,
        'phone': d.reporter.phone,
        'line_id': d.reporter.lineId,
        'email': d.reporter.email,
        'address': d.reporter.address,
        'wants_service': d.site.wantsService,
        'village_name': d.site.villageName,
        'village_no': d.site.villageNo,
        'site_address': d.site.address,
      },
    });
    final j = Map<String, dynamic>.from(res as Map);
    return ComplaintReceipt(
      caseNo: (j['case_no'] as num).toInt(),
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      draft: d,
    );
  }

  @override
  Future<ComplaintReceipt> submitAtCounter(ComplaintDraft d) async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final res = await Backend.client.rpc('counter_submit_report', params: {
      'p': {
        'type': d.type.value,
        'detail': d.detail,
        'route': d.routeCode,
        'place': d.place,
        'lat': d.position.latitude,
        'lng': d.position.longitude,
        'reporter': d.reporter.name,
        'phone': d.reporter.phone,
        'village_no': d.site.villageNo,
      },
    });
    final j = Map<String, dynamic>.from(res as Map);
    return ComplaintReceipt(
      caseNo: (j['case_no'] as num).toInt(),
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      draft: d,
    );
  }

  @override
  Future<List<CounterRecord>> counterToday() async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final res = await Backend.client.rpc('counter_today');
    return [for (final r in (res as List? ?? const [])) CounterRecord.fromJson(Map<String, dynamic>.from(r as Map))];
  }
}
