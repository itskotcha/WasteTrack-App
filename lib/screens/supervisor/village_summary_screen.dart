import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../app.dart';
import '../../data/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';

/// S18 · สรุปรายหมู่บ้าน (เก็บสำเร็จ · เรื่องแจ้งปัญหา) เรียงจากหมู่ที่เก็บได้น้อยสุด
class VillageSummaryScreen extends StatelessWidget {
  const VillageSummaryScreen({super.key, required this.report, required this.rangeLabel});

  final SupervisorReport report;
  final String rangeLabel;

  static const goodRate = 0.95;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final villages = report.villages;
    final located = [for (final v in villages) if (v.center != null) v];
    Color rateColor(double? r) => r == null ? c.textSecondary : r >= goodRate ? c.statusCollected : c.statusSkipped;
    String pct(double? r) => r == null ? '—' : '${(r * 100).round()}%';

    return Scaffold(
      appBar: const AppTopBar(title: 'สรุปรายหมู่บ้าน', showBack: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          Text('$rangeLabel · ${villages.length} หมู่บ้าน', style: AppText.label.copyWith(color: c.textSecondary)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 230,
              child: !AppServices.instance.showMap || located.isEmpty
                  ? Container(
                      color: c.bgSubtle,
                      alignment: Alignment.center,
                      child: Text(
                        located.isEmpty ? 'ยังไม่มีข้อมูลรอบเก็บในช่วงนี้' : '',
                        style: AppText.caption.copyWith(color: c.textSecondary),
                      ),
                    )
                  : FlutterMap(
                      options: MapOptions(
                        initialCenter: located.first.center!,
                        initialZoom: 13,
                        initialCameraFit: located.length >= 2
                            ? CameraFit.coordinates(
                                coordinates: [for (final v in located) v.center!],
                                padding: const EdgeInsets.all(48),
                              )
                            : null,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                        ),
                      ),
                      children: [
                        const AppMapTiles(),
                        MarkerLayer(markers: [
                          for (final v in located)
                            Marker(
                              point: v.center!,
                              width: 150,
                              height: 30,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: c.overlaySurface,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: rateColor(v.rate), width: 1.5),
                                  ),
                                  child: Text(
                                    [
                                      int.tryParse(v.moo) == null ? v.moo : 'หมู่ ${v.moo}',
                                      pct(v.rate),
                                      if (v.complaints > 0) 'แจ้ง ${v.complaints}',
                                    ].join(' · '),
                                    style: AppText.caption.copyWith(color: c.textPrimary),
                                  ),
                                ),
                              ),
                            ),
                        ]),
                        const AppMapAttribution(),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(child: Text('หมู่บ้าน', style: AppText.caption.copyWith(color: c.textSecondary))),
                  Text('เก็บสำเร็จ · แจ้งปัญหา', style: AppText.caption.copyWith(color: c.textSecondary)),
                ]),
                if (villages.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text('ยังไม่มีข้อมูล', style: AppText.body.copyWith(color: c.textSecondary)),
                  ),
                for (final v in villages)
                  Container(
                    key: ValueKey('village-row-${v.moo}'),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: c.borderDefault))),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(v.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                        ),
                        SizedBox(
                          width: 70,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: (v.rate ?? 0).clamp(0.0, 1.0),
                              minHeight: 6,
                              color: rateColor(v.rate),
                              backgroundColor: c.bgSubtle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 40,
                          child: Text(pct(v.rate), style: AppText.caption.copyWith(color: c.textPrimary)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: v.complaints > 0 ? c.tintAccent : c.bgSubtle,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: v.complaints > 0 ? c.statusRequest : c.textSecondary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text('${v.complaints}',
                                  style: AppText.caption.copyWith(
                                    color: v.complaints > 0 ? c.statusRequest : c.textSecondary,
                                  )),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'หมู่ของแต่ละจุดใช้หมู่ที่ยืนยันแล้ว ถ้ายังไม่ยืนยันใช้หมู่ที่คาดไว้ · เรียงจากหมู่ที่เก็บได้น้อยสุด',
            style: AppText.caption.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}
