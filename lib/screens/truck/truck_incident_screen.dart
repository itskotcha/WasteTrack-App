import 'package:flutter/material.dart';

import '../../data/round_engine.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';

const incidentKinds = ['รถเสีย', 'ถนนปิด / น้ำท่วม', 'รถเต็ม ต้องไปทิ้ง', 'อื่น ๆ'];

/// ผลจากหน้าแจ้งเหตุ
class IncidentReport {
  const IncidentReport({required this.id, required this.kind, this.note, required this.pause, this.nearBin});
  final String id;
  final String kind;
  final String? note;
  final bool pause;
  final TruckBin? nearBin;
}

/// M9 · แจ้งเหตุขัดข้อง — ส่งถึงหัวหน้างานพร้อมเวลาและตำแหน่งรถ (pop คืน IncidentReport)
class TruckIncidentScreen extends StatefulWidget {
  const TruckIncidentScreen({super.key, required this.bins, this.fix, this.now});

  final List<TruckBin> bins;
  final GpsFix? fix;
  final DateTime? now;

  @override
  State<TruckIncidentScreen> createState() => _TruckIncidentScreenState();
}

class _TruckIncidentScreenState extends State<TruckIncidentScreen> {
  String _kind = incidentKinds.first;
  bool _pause = true;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  TruckBin? get _nearest {
    final f = widget.fix;
    if (f == null || widget.bins.isEmpty) return null;
    TruckBin? best;
    var bestD = double.infinity;
    for (final b in widget.bins) {
      final d = distanceM(f.lat, f.lng, b.lat, b.lng);
      if (d < bestD) {
        best = b;
        bestD = d;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final near = _nearest;
    final now = widget.now ?? DateTime.now();
    return Scaffold(
      appBar: const AppTopBar(title: 'แจ้งเหตุขัดข้อง', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('ส่งถึงหัวหน้างานทันที พร้อมเวลาและตำแหน่งรถ',
                style: AppText.body.copyWith(color: c.textSecondary)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  for (var i = 0; i < incidentKinds.length; i++)
                    InkWell(
                      key: ValueKey('kind-${incidentKinds[i]}'),
                      onTap: () => setState(() => _kind = incidentKinds[i]),
                      child: Container(
                        decoration: BoxDecoration(
                          border: i == 0 ? null : Border(top: BorderSide(color: c.borderDefault)),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _kind == incidentKinds[i] ? c.statusFailed : null,
                                border: Border.all(
                                    color: _kind == incidentKinds[i] ? c.statusFailed : c.borderDefault, width: 2),
                              ),
                              child: _kind == incidentKinds[i]
                                  ? Center(
                                      child: Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(color: c.textOnAccent, shape: BoxShape.circle),
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Text(incidentKinds[i], style: AppText.headline.copyWith(color: c.textPrimary)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_kind == 'อื่น ๆ') ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('incident-note'),
                controller: _note,
                maxLines: 2,
                style: AppText.body.copyWith(color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'เกิดอะไรขึ้น (ไม่บังคับ)',
                  hintStyle: AppText.body.copyWith(color: c.textSecondary),
                  filled: true,
                  fillColor: c.bgSurface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: c.bgSubtle, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  AppIcon('pin', size: 18, color: c.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [
                        if (near != null) 'ใกล้จุด ${near.code}',
                        if (near?.villageMoo != null) 'หมู่ ${near!.villageMoo}',
                        if (widget.fix == null) 'ยังไม่มีตำแหน่ง GPS',
                        ThaiFormat.time(now),
                      ].join(' · '),
                      key: const Key('incident-where'),
                      style: AppText.label.copyWith(color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Material(
              color: c.bgSurface,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                key: const Key('incident-pause'),
                value: _pause,
                onChanged: (v) => setState(() => _pause = v),
                activeThumbColor: c.accentPrimary,
                title: Text('พักรอบชั่วคราว', style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                subtitle: Text('ช่วงพักไม่นับเป็นเวลาเก็บในรายงาน และไม่แจ้งเตือนจุด',
                    style: AppText.caption.copyWith(color: c.textSecondary)),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          AppButton(
            key: const Key('incident-send'),
            label: 'ส่งแจ้งเหตุ',
            kind: ButtonStyleKind.danger,
            onPressed: () => Navigator.of(context).pop(IncidentReport(
              id: newUuid(),
              kind: _kind,
              note: _kind == 'อื่น ๆ' && _note.text.trim().isNotEmpty ? _note.text.trim() : null,
              pause: _pause,
              nearBin: near,
            )),
          ),
        ],
      ),
    );
  }
}
