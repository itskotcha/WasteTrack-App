import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu_sheet.dart';
import '../../widgets/app_top_bar.dart';

/// หน้าหลักมือถือประจำรถ (ชั่วคราว) — M2 ตรวจความพร้อม / M13 เลือกวัน / M3 งานวันนี้ จะต่อในขั้นถัดไป
class TruckHomeScreen extends StatefulWidget {
  const TruckHomeScreen({super.key, required this.plate, this.justPaired = false});

  final String plate;
  final bool justPaired;

  @override
  State<TruckHomeScreen> createState() => _TruckHomeScreenState();
}

class _TruckHomeScreenState extends State<TruckHomeScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.justPaired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ผูกเครื่องกับรถ ${widget.plate} แล้ว')),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppTopBar(
        title: 'รถ ${widget.plate}',
        actions: [
          TopBarButton(icon: 'more', tooltip: 'เมนู', onPressed: () => showAppMenuSheet(context)),
        ],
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
                  decoration: BoxDecoration(color: c.tintCollected, borderRadius: BorderRadius.circular(12)),
                  child: AppIcon('check', size: 22, color: c.statusCollected),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('เครื่องนี้ผูกกับรถแล้ว', style: AppText.headline.copyWith(color: c.textPrimary)),
                      Text(
                        'รถ ${widget.plate}',
                        key: const Key('truck-plate'),
                        style: AppText.caption.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'ตรวจความพร้อม เลือกวันปฏิบัติงาน และงานวันนี้ จะเพิ่มในขั้นถัดไป',
            style: AppText.body.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}
