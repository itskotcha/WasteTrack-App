import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/round_engine.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';

/// M10 · สรุปจบรอบ
/// pop คืนค่า [ended] เมื่อยืนยันจบรอบ, TruckBin เมื่อแตะจุดที่ค้างเพื่อกลับไปเก็บ, null = กลับไปเก็บต่อ
class TruckSummaryScreen extends StatefulWidget {
  const TruckSummaryScreen({super.key, required this.bundle, required this.session, this.title, this.now});

  static const ended = 'ended';

  final TruckBundle bundle;
  final RoundSession session;
  final String? title;
  final DateTime? now;

  @override
  State<TruckSummaryScreen> createState() => _TruckSummaryScreenState();
}

class _TruckSummaryScreenState extends State<TruckSummaryScreen> {
  int _pending = SyncQueue.count;
  bool _busy = false;

  RoundSession get _s => widget.session;
  late final List<TruckBin> _bins = [...(widget.bundle.route(_s.route)?.bins ?? const <TruckBin>[])]
    ..sort((a, b) => a.seq.compareTo(b.seq));

  @override
  void initState() {
    super.initState();
    _flush();
  }

  Future<void> _flush() async {
    try {
      final left = await SyncQueue.flush(AppServices.instance.truck);
      if (mounted) setState(() => _pending = left);
    } catch (_) {
      if (mounted) setState(() => _pending = SyncQueue.count);
    }
  }

  Future<void> _end() async {
    setState(() => _busy = true);
    final now = widget.now ?? DateTime.now();
    _s.endedAt = now;
    await RoundStore.save(_s);
    await SyncQueue.add({'op': 'end', 'round_id': _s.id, 'at': now.toUtc().toIso8601String()});
    await _flush();
    if (mounted) Navigator.of(context).pop(TruckSummaryScreen.ended);
  }

  String _duration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    return h == 0 ? '$m นาที' : '$h ชม. $m นาที';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final end = _s.endedAt ?? widget.now ?? DateTime.now();
    final (col, skip, fail, rest) = _s.counts(_bins);
    final left = [for (final b in _bins) if (_s.statusOf(b.id) == MarkStatus.pending) b];
    final lat = _s.lastLat;
    final lng = _s.lastLng;
    return Scaffold(
      appBar: AppTopBar(title: 'สรุปรอบ · ${widget.title ?? _s.route}', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${ThaiFormat.time(_s.startedAt)} – ${ThaiFormat.time(end)} · '
              '${_duration(end.difference(_s.startedAt))} · ${(_s.travelledM / 1000).toStringAsFixed(1)} กม.',
              key: const Key('summary-time'),
              style: AppText.body.copyWith(color: c.textSecondary),
            ),
            if (_s.makeupFor != null) ...[
              const SizedBox(height: 4),
              Text('ทำแทน ${ThaiFormat.shortDay(_s.makeupFor!)}${_s.reason == null ? '' : ' · ${_s.reason}'}',
                  style: AppText.label.copyWith(color: c.statusSkipped)),
            ],
            if (_s.trial) ...[
              const SizedBox(height: 4),
              Text('เส้นทางทดลอง ไม่นับในรายงาน', style: AppText.label.copyWith(color: c.statusSkipped)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _Kpi(key: const Key('kpi-collected'), value: col, label: 'เก็บแล้ว', bg: c.tintCollected, fg: c.statusCollected)),
                const SizedBox(width: 12),
                Expanded(child: _Kpi(key: const Key('kpi-skipped'), value: skip, label: 'ข้าม', bg: c.tintSkipped, fg: c.statusSkipped)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _Kpi(key: const Key('kpi-failed'), value: fail, label: 'เก็บไม่ได้', bg: c.tintFailed, fg: c.statusFailed)),
                const SizedBox(width: 12),
                Expanded(child: _Kpi(key: const Key('kpi-pending'), value: rest, label: 'ค้าง', bg: c.bgSubtle, fg: c.textPrimary)),
              ],
            ),
            if (left.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('จุดที่ยังค้าง', style: AppText.headline.copyWith(color: c.textPrimary)),
              const SizedBox(height: 8),
              for (final b in left.take(20)) ...[
                Material(
                  color: c.bgSurface,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('left-${b.code}'),
                    onTap: _s.ended ? null : () => Navigator.of(context).pop(b),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          MapPinMarker(label: '${b.seq}', color: c.statusPending, size: 36),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(b.code, style: AppText.body.copyWith(color: c.textPrimary)),
                                Text(
                                  [
                                    if (lat != null) 'ห่าง ${formatDistance(distanceM(lat, lng!, b.lat, b.lng))}',
                                    if (!_s.ended) 'แตะเพื่อกลับไปเก็บ',
                                  ].join(' · '),
                                  style: AppText.caption.copyWith(color: c.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (left.length > 20)
                Text('และอีก ${left.length - 20} จุด', style: AppText.caption.copyWith(color: c.textSecondary)),
            ],
            const SizedBox(height: 16),
            Container(
              key: const Key('summary-sync'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _pending == 0 ? c.tintCollected : c.tintSkipped,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  AppIcon(_pending == 0 ? 'cloud_check' : 'cloud_off',
                      size: 20, color: _pending == 0 ? c.statusCollected : c.statusSkipped),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _pending == 0
                          ? 'ส่งข้อมูลครบแล้ว'
                          : 'ค้างส่ง $_pending รายการ · จะส่งเองเมื่อมีสัญญาณ ${_s.ended ? '' : 'จบรอบได้เลย'}',
                      style: AppText.label.copyWith(color: _pending == 0 ? c.statusCollected : c.statusSkipped),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (_s.ended)
              Text('จบรอบแล้วเมื่อ ${ThaiFormat.time(_s.endedAt!)}',
                  key: const Key('summary-ended'), style: AppText.bodyStrong.copyWith(color: c.textPrimary))
            else ...[
              AppButton(
                key: const Key('confirm-end'),
                label: 'ยืนยันจบรอบ',
                loading: _busy,
                onPressed: _end,
              ),
              if (rest > 0) ...[
                const SizedBox(height: 6),
                Text('ยังค้าง $rest จุด จบรอบได้ หัวหน้างานจะเห็นว่าจุดไหนค้าง',
                    style: AppText.caption.copyWith(color: c.textSecondary)),
              ],
              const SizedBox(height: 10),
              AppButton(
                key: const Key('continue-round'),
                label: 'กลับไปเก็บต่อ',
                kind: ButtonStyleKind.outline,
                size: ButtonSize.medium,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({super.key, required this.value, required this.label, required this.bg, required this.fg});
  final int value;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 100,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('$value', style: AppText.title.copyWith(fontSize: 36, height: 1.2, color: fg)),
          Text(label, style: AppText.label.copyWith(color: c.textSecondary)),
        ],
      ),
    );
  }
}
