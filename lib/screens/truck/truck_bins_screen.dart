import 'package:flutter/material.dart';

import '../../data/round_engine.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';

/// M8 · รายการจุด — ค้นหา กรองตามสถานะ แตะเพื่อไปที่จุดบนแผนที่ (pop คืน TruckBin)
class TruckBinsScreen extends StatefulWidget {
  const TruckBinsScreen({super.key, required this.bins, required this.session, this.fix, this.title});

  final List<TruckBin> bins;
  final RoundSession session;
  final GpsFix? fix;
  final String? title;

  @override
  State<TruckBinsScreen> createState() => _TruckBinsScreenState();
}

class _TruckBinsScreenState extends State<TruckBinsScreen> {
  final _q = TextEditingController();

  /// null = ทั้งหมด
  MarkStatus? _filter = MarkStatus.pending;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  static String label(MarkStatus s) => switch (s) {
        MarkStatus.pending => 'รอเก็บ',
        MarkStatus.collected => 'เก็บแล้ว',
        MarkStatus.skipped => 'ข้าม',
        MarkStatus.failed => 'เก็บไม่ได้',
      };

  Color _color(AppColors c, MarkStatus s) => switch (s) {
        MarkStatus.pending => c.statusPending,
        MarkStatus.collected => c.statusCollected,
        MarkStatus.skipped => c.statusSkipped,
        MarkStatus.failed => c.statusFailed,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = widget.session;
    final fix = widget.fix;
    int count(MarkStatus? f) => f == null ? widget.bins.length : widget.bins.where((b) => s.statusOf(b.id) == f).length;
    final q = _q.text.trim().toLowerCase();
    final list = [
      for (final b in widget.bins)
        if ((_filter == null || s.statusOf(b.id) == _filter) &&
            (q.isEmpty ||
                b.code.toLowerCase().contains(q) ||
                '${b.seq}' == q ||
                (b.note ?? '').toLowerCase().contains(q)))
          b,
    ]..sort((a, b) {
        // รอเก็บขึ้นก่อนตามลำดับ ที่เหลือตามลำดับ
        final pa = s.statusOf(a.id) == MarkStatus.pending ? 0 : 1;
        final pb = s.statusOf(b.id) == MarkStatus.pending ? 0 : 1;
        return pa != pb ? pa - pb : a.seq.compareTo(b.seq);
      });
    final filters = <MarkStatus?>[null, MarkStatus.pending, MarkStatus.collected, MarkStatus.skipped, MarkStatus.failed];
    return Scaffold(
      appBar: AppTopBar(title: 'รายการจุด · ${widget.title ?? s.route}', showBack: true),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              key: const Key('bins-search'),
              controller: _q,
              onChanged: (_) => setState(() {}),
              style: AppText.body.copyWith(color: c.textPrimary),
              decoration: InputDecoration(
                hintText: 'ค้นหารหัส / ลำดับ / หมายเหตุ',
                hintStyle: AppText.body.copyWith(color: c.textSecondary),
                filled: true,
                fillColor: c.bgSurface,
                prefixIcon: Icon(Icons.search, color: c.textSecondary),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final f in filters) ...[
                  ChoiceChip(
                    key: ValueKey('filter-${f?.name ?? 'all'}'),
                    label: Text('${f == null ? 'ทั้งหมด' : label(f)} ${count(f)}'),
                    selected: _filter == f,
                    showCheckmark: false,
                    labelStyle: AppText.label.copyWith(color: _filter == f ? c.accentPrimary : c.textPrimary),
                    selectedColor: c.tintAccent,
                    backgroundColor: c.bgSurface,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text('ไม่มีจุด', style: AppText.body.copyWith(color: c.textSecondary)))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final b = list[i];
                      final st = s.statusOf(b.id);
                      final mark = s.marks[b.id];
                      return Material(
                        color: c.bgSurface,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: ValueKey('bin-row-${b.code}'),
                          onTap: () => Navigator.of(context).pop(b),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                MapPinMarker(label: '${b.seq}', color: _color(c, st), size: 36),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(b.code, style: AppText.body.copyWith(color: c.textPrimary)),
                                      Text(
                                        [
                                          'ลำดับ ${b.seq}',
                                          if (st == MarkStatus.pending && fix != null)
                                            'ห่าง ${formatDistance(distanceM(fix.lat, fix.lng, b.lat, b.lng))}',
                                          if (st == MarkStatus.failed && mark?.reason != null) mark!.reason!,
                                          if (b.note != null && b.note!.isNotEmpty) b.note!,
                                        ].join(' · '),
                                        style: AppText.caption.copyWith(color: c.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(color: c.bgSubtle, borderRadius: BorderRadius.circular(999)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(color: _color(c, st), shape: BoxShape.circle),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(label(st), style: AppText.label.copyWith(color: c.textPrimary)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
