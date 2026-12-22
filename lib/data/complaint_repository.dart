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

/// ข้อมูลที่ประชาชนกรอกในหน้าแจ้งปัญหา (P2)
class ComplaintDraft {
  const ComplaintDraft({
    required this.type,
    required this.detail,
    required this.position,
    required this.place,
    this.routeCode,
    this.phone,
    this.photos = const [],
  });

  final ComplaintType type;
  final String detail;
  final LatLng position;
  final String place;
  final String? routeCode;
  final String? phone;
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

abstract class ComplaintRepository {
  Future<ComplaintReceipt> submit(ComplaintDraft draft);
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

    final res = await client.rpc('submit_complaint', params: {
      'p_type': d.type.value,
      'p_detail': d.detail,
      'p_route': d.routeCode,
      'p_place': d.place,
      'p_lat': d.position.latitude,
      'p_lng': d.position.longitude,
      'p_phone': d.phone,
      'p_photos': paths,
      'p_channel': 'citizen_app',
      'p_reporter': null,
    });
    final j = Map<String, dynamic>.from(res as Map);
    return ComplaintReceipt(
      caseNo: (j['case_no'] as num).toInt(),
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      draft: d,
    );
  }
}
