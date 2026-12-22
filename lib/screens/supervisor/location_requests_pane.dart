import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/location_request_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_icon.dart';
import 'location_review_screen.dart';

/// S4 · คำขอแก้ตำแหน่งหมุด (รออนุมัติ / ประวัติ)
class LocationRequestsPane extends StatefulWidget {
  const LocationRequestsPane({super.key, this.onChanged, this.onCount});

  /// อนุมัติ / ปฏิเสธแล้ว (ให้หน้าหลักอัปเดตตัวเลข)
  final VoidCallback? onChanged;

  /// จำนวนคำขอรออนุมัติล่าสุด
  final ValueChanged<int>? onCount;

  @override
  State<LocationRequestsPane> createState() => _LocationRequestsPaneState();
}

class _LocationRequestsPaneState extends State<LocationRequestsPane> {
  bool _history = false;
  List<LocationRequest>? _pending;
  List<LocationRequest>? _decided;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = AppServices.instance.locationRequests;
    try {
      final p = await repo.list(pending: true);
      if (!mounted) return;
      setState(() {
        _pending = p;
        _error = null;
      });
      widget.onCount?.call(p.length);
      final d = await repo.list(pending: false);
      if (mounted) setState(() => _decided = d);
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      setState(() => _error = s.contains('SocketException') || s.contains('host lookup')
          ? 'ไม่มีสัญญาณอินเทอร์เน็ต'
          : 'โหลดคำขอไม่ได้');
    }
  }

  Future<void> _open(LocationRequest r) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LocationReviewScreen(request: r)),
    );
    if (changed == true) {
      await _load();
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _history ? _decided : _pending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                for (final (i, label) in [(0, 'รออนุมัติ ${_pending?.length ?? 0}'), (1, 'ประวัติ')])
                  Expanded(
                    child: Material(
                      color: (i == 1) == _history ? c.bgSurfaceRaised : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      child: InkWell(
                        key: ValueKey('req-tab-$i'),
                        borderRadius: BorderRadius.circular(9),
                        onTap: () => setState(() => _history = i == 1),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: AppText.label.copyWith(
                              color: (i == 1) == _history ? c.textPrimary : c.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
          child: Text(
            'คนเก็บแจ้งจากหน้างาน หมุดจะย้ายเมื่อหัวหน้างานอนุมัติเท่านั้น',
            style: AppText.caption.copyWith(color: c.textSecondary),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: c.accentPrimary,
            onRefresh: _load,
            child: items == null
                ? ListView(children: [
                    const SizedBox(height: 80),
                    Center(
                      child: _error == null
                          ? CircularProgressIndicator(color: c.accentPrimary)
                          : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
                    ),
                  ])
                : items.isEmpty
                    ? ListView(children: [
                        const SizedBox(height: 80),
                        Center(
                          child: Text(
                            _history ? 'ยังไม่มีประวัติคำขอ' : 'ไม่มีคำขอรออนุมัติ',
                            style: AppText.body.copyWith(color: c.textSecondary),
                          ),
                        ),
                      ])
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _RequestCard(request: items[i], onTap: () => _open(items[i])),
                      ),
          ),
        ),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.onTap});

  final LocationRequest request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = request;
    final when = ThaiFormat.isToday(r.createdAt)
        ? '${ThaiFormat.time(r.createdAt)} วันนี้'
        : ThaiFormat.date(r.createdAt);
    final statusColor = switch (r.status) {
      'approved' => c.statusCollected,
      'rejected' => c.statusFailed,
      'reverted' => c.statusSkipped,
      _ => c.accentPrimary,
    };
    return Material(
      color: c.bgSurface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('request-${r.binCode}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.tintAccent, borderRadius: BorderRadius.circular(12)),
                    child: AppIcon('pin', size: 22, color: statusColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.title, style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                        Text(
                          [
                            'ย้าย ${r.distance.round()} ม.',
                            if (r.accuracy != null) 'GPS ±${r.accuracy!.round()} ม.',
                            when,
                            if (!r.isPending) r.statusLabel,
                          ].join(' · '),
                          style: AppText.caption.copyWith(color: r.isPending ? c.textSecondary : statusColor),
                        ),
                      ],
                    ),
                  ),
                  Transform.rotate(
                    angle: 3.14159265,
                    child: AppIcon('arrow_left', size: 18, color: c.textSecondary),
                  ),
                ],
              ),
              if (r.isPending && r.withinGpsError) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: c.tintSkipped, borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    children: [
                      AppIcon('alert', size: 16, color: c.statusSkipped),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'ย้ายน้อยกว่าความคลาดเคลื่อน GPS',
                          style: AppText.caption.copyWith(color: c.statusSkipped),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
