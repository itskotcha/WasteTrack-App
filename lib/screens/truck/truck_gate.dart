import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/app_prefs.dart';
import 'truck_ready_screen.dart';
import 'truck_pair_screen.dart';

/// เปิดแอปในบทบาทมือถือประจำรถ: ยังไม่ผูก → M1, ผูกแล้ว → M2 ตรวจความพร้อม
/// ตรวจกับเซิร์ฟเวอร์เบื้องหลัง ถ้าหัวหน้างานยกเลิกเครื่องนี้แล้วกลับไป M1
class TruckGate extends StatefulWidget {
  const TruckGate({super.key});

  @override
  State<TruckGate> createState() => _TruckGateState();
}

class _TruckGateState extends State<TruckGate> {
  String? _plate = AppPrefs.instance.truckVehicleId == null ? null : AppPrefs.instance.truckPlate;
  String? _notice;

  @override
  void initState() {
    super.initState();
    if (_plate != null) _verify();
  }

  Future<void> _verify() async {
    try {
      final v = await AppServices.instance.truck.session();
      if (!mounted) return;
      if (v == null) {
        await AppPrefs.instance.setTruckVehicle(null, null);
        if (!mounted) return;
        setState(() {
          _plate = null;
          _notice = 'หัวหน้างานยกเลิกการผูกเครื่องนี้แล้ว ผูกใหม่ด้วย QR หรือรหัส';
        });
      } else if (v.plate != _plate) {
        await AppPrefs.instance.setTruckVehicle(v.id, v.plate);
        if (mounted) setState(() => _plate = v.plate);
      }
    } catch (_) {
      // ออฟไลน์: ใช้รถที่จำไว้ไปก่อน
    }
  }

  @override
  Widget build(BuildContext context) =>
      _plate == null ? TruckPairScreen(notice: _notice) : TruckReadyScreen(plate: _plate!);
}
