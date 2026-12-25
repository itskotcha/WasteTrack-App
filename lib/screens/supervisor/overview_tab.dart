import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../data/supervisor_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';
import '../citizen/citizen_sheets.dart' show showSyncSheet;

/// S2 · ภาพรวมวันนี้
class OverviewTab extends StatefulWidget {
  const OverviewTab({super.key, this.onLoaded, this.onStateChanged});

  final ValueChanged<SupervisorOverview>? onLoaded;
  final VoidCallback? onStateChanged;

  @override
  State<OverviewTab> createState() => OverviewTabState();
}

class OverviewTabState extends State<OverviewTab> with WidgetsBindingObserver {
  static const refreshEvery = Duration(seconds: 30);

  SupervisorOverview? _data;
  String? _error;
  DateTime? _lastOk;
  Timer? _timer;

  bool get hasError => _error != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    _timer = Timer.periodic(refreshEvery, (_) => refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    try {
      final d = await AppServices.instance.supervisor.overview();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _lastOk = DateTime.now();
      });
      widget.onLoaded?.call(d);
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      setState(() => _error = s.contains('SocketException') || s.contains('host lookup')
          ? 'ไม่มีสัญญาณอินเทอร์เน็ต'
          : s.contains('42501')
              ? 'บัญชีนี้ไม่มีสิทธิ์หัวหน้าฝ่าย'
              : 'โหลดข้อมูลไม่ได้');
    }
    widget.onStateChanged?.call();
  }

  void showSync() => showSyncSheet(context, lastOk: _lastOk, error: _error, onRefresh: refresh);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = _data;
    if (d == null) {
      return Center(
        child: _error == null
            ? CircularProgressIndicator(color: c.accentPrimary)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon('cloud_off', size: 40, color: c.statusFailed),
                  const SizedBox(height: 8),
                  Text(_error!, style: AppText.body.copyWith(color: c.textPrimary)),
                  TextButton(onPressed: refresh, child: const Text('ลองใหม่')),
                ],
              ),
      );
    }
    final now = DateTime.now();
    final updated = d.updatedAt ?? _lastOk;
    return RefreshIndicator(
      color: c.accentPrimary,
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
        children: [
          Text(
            [
              ThaiFormat.weekdayDate(d.date),
              if (updated != null) 'อัปเดต ${ThaiFormat.time(updated)}',
              if (_error != null) 'ออฟไลน์',
            ].join(' · '),
            style: AppText.label.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 10),
          _KpiGrid(data: d, now: now),
          if (d.incidents.isNotEmpty) ...[
            const SizedBox(height: 10),
            _IncidentsCard(incidents: d.incidents, onChanged: refresh),
          ],
          const SizedBox(height: 10),
          _MapCard(
            data: d,
            now: now,
            onExpand: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => _FullMapScreen(data: d),
            )),
          ),
          const SizedBox(height: 10),
          _RoundsCard(rounds: d.rounds, now: now),
        ],
      ),
    );
  }
}

/// เหตุขัดข้องจากรถวันนี้ (M9) ยังไม่ได้รับทราบขึ้นก่อน
class _IncidentsCard extends StatelessWidget {
  const _IncidentsCard({required this.incidents, required this.onChanged});

  final List<TruckIncident> incidents;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final open = incidents.where((i) => i.acknowledgedAt == null).length;
    return Container(
      key: const Key('incidents-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: open > 0 ? c.tintFailed : c.bgSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon('alert', size: 20, color: open > 0 ? c.statusFailed : c.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  open > 0 ? 'เหตุขัดข้องจากรถ $open เรื่องรอรับทราบ' : 'เหตุขัดข้องจากรถวันนี้',
                  style: AppText.bodyStrong.copyWith(color: c.textPrimary),
                ),
              ),
            ],
          ),
          for (final i in incidents) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i.plate ?? 'รถ'} · ${i.kind}${i.pausedNow ? ' · พักรอบอยู่' : ''}',
                        style: AppText.body.copyWith(color: c.textPrimary),
                      ),
                      Text(
                        [
                          ThaiFormat.time(i.createdAt),
                          if (i.nearBin != null) 'ใกล้จุด ${i.nearBin}',
                          if (i.note != null) i.note!,
                          if (i.pause && i.resumedAt != null) 'กลับมาเก็บต่อ ${ThaiFormat.time(i.resumedAt!)}',
                        ].join(' · '),
                        style: AppText.caption.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
                if (i.acknowledgedAt == null)
                  TextButton(
                    key: ValueKey('ack-${i.id}'),
                    onPressed: () async {
                      try {
                        await AppServices.instance.supervisor.acknowledgeIncident(i.id);
                        await onChanged();
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(const SnackBar(content: Text('บันทึกไม่สำเร็จ ลองใหม่')));
                        }
                      }
                    },
                    child: const Text('รับทราบ'),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('รับทราบแล้ว', style: AppText.caption.copyWith(color: c.textSecondary)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.data, required this.now});

  final SupervisorOverview data;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = data;
    final rounds = d.rounds;
    final active = rounds.where((r) => r.isCollecting(now)).length;
    final lost = rounds.where((r) => r.isLost(now)).length;
    final ended = rounds.where((r) => r.isEnded).length;

    final pct = d.total == 0 ? null : (d.collected * 100 / d.total).round();
    final tiles = [
      _Kpi(
        key: const Key('kpi-collected'),
        label: 'จุดเก็บแล้ว',
        value: pct == null ? '—' : '$pct%',
        color: c.statusCollected,
        caption: rounds.isEmpty ? 'ยังไม่มีรอบวันนี้' : '${d.collected} / ${d.total}',
      ),
      _Kpi(
        key: const Key('kpi-trucks'),
        label: 'รถกำลังเก็บ',
        value: '$active / ${rounds.length}',
        color: c.textPrimary,
        caption: rounds.isEmpty
            ? 'ยังไม่มีรถออกเก็บ'
            : lost > 0
                ? '$lost คันขาดสัญญาณ'
                : ended > 0
                    ? '$ended รอบเก็บเสร็จแล้ว'
                    : 'ทุกคันกำลังเก็บ',
      ),
      _Kpi(
        key: const Key('kpi-failed'),
        label: 'เก็บไม่ได้',
        value: '${d.failedTotal}',
        color: c.statusFailed,
        caption: d.failedTotal == 0
            ? 'ไม่มี'
            : d.topFailedReason == null
                ? 'ไม่ได้ระบุเหตุผล'
                : 'ส่วนใหญ่: ${d.topFailedReason}',
      ),
      _Kpi(
        key: const Key('kpi-requests'),
        label: 'คำขอรออนุมัติ',
        value: '${d.pendingRequests}',
        color: c.statusRequest,
        caption: d.oldestRequestAt == null
            ? 'ไม่มีคำขอค้าง'
            : 'เก่าสุด ${ThaiFormat.duration(now.difference(d.oldestRequestAt!))}',
      ),
    ];
    return Column(
      children: [
        Row(children: [Expanded(child: tiles[0]), const SizedBox(width: 10), Expanded(child: tiles[1])]),
        const SizedBox(height: 10),
        Row(children: [Expanded(child: tiles[2]), const SizedBox(width: 10), Expanded(child: tiles[3])]),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required this.caption,
  });

  final String label;
  final String value;
  final Color color;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.caption.copyWith(color: c.textSecondary)),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppText.title.copyWith(color: color, fontSize: 26, height: 1.35),
          ),
          const SizedBox(height: 2),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// หมุดจุดเก็บ + ป้ายรถของทุกรอบวันนี้
List<Marker> _markers(BuildContext context, SupervisorOverview d, DateTime now, {double pin = 20}) {
  final c = context.colors;
  return [
    for (final b in d.bins)
      Marker(
        point: b.position,
        width: pin + 4,
        height: pin + 4,
        child: MapPinMarker(label: '${b.seq}', color: binStatusColor(c, b.status), size: pin),
      ),
    for (final r in d.rounds)
      if (r.truck != null)
        Marker(
          point: r.truck!.position,
          width: 96,
          height: 30,
          child: TruckMarker(label: r.routeCode, live: r.isCollecting(now)),
        ),
  ];
}

List<LatLng> _points(SupervisorOverview d) => [
      for (final b in d.bins) b.position,
      for (final r in d.rounds)
        if (r.truck != null) r.truck!.position,
    ];

class _MapCard extends StatelessWidget {
  const _MapCard({required this.data, required this.now, required this.onExpand});

  final SupervisorOverview data;
  final DateTime now;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final points = _points(data);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 150,
        child: Stack(
          children: [
            Positioned.fill(
              child: !AppServices.instance.showMap || points.isEmpty
                  ? Container(
                      color: c.bgSubtle,
                      alignment: Alignment.center,
                      child: points.isEmpty
                          ? Text('ยังไม่มีรถออกเก็บวันนี้',
                              style: AppText.caption.copyWith(color: c.textSecondary))
                          : null,
                    )
                  : IgnorePointer(
                      child: FlutterMap(
                        key: ValueKey('overview-map-${points.length}'),
                        options: MapOptions(
                          initialCenter: points.first,
                          initialZoom: 13,
                          initialCameraFit: points.length >= 2
                              ? CameraFit.coordinates(
                                  coordinates: points,
                                  padding: const EdgeInsets.all(20),
                                )
                              : null,
                        ),
                        children: [
                          const AppMapTiles(),
                          MarkerLayer(markers: _markers(context, data, now, pin: 16)),
                        ],
                      ),
                    ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(key: const Key('overview-map'), onTap: points.isEmpty ? null : onExpand),
              ),
            ),
            if (points.isNotEmpty)
              Positioned(
                right: 10,
                bottom: 10,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.overlaySurface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon('layers', size: 16, color: c.textPrimary),
                        const SizedBox(width: 4),
                        Text('เต็มจอ', style: AppText.caption.copyWith(color: c.textPrimary)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FullMapScreen extends StatelessWidget {
  const _FullMapScreen({required this.data});

  final SupervisorOverview data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final points = _points(data);
    return Scaffold(
      appBar: const AppTopBar(title: 'แผนที่สดวันนี้', showBack: true),
      body: Stack(
        children: [
          Positioned.fill(
            child: AppServices.instance.showMap
                ? FlutterMap(
                    options: MapOptions(
                      initialCenter: points.isEmpty ? const LatLng(19.8466, 99.2117) : points.first,
                      initialZoom: 14,
                      initialCameraFit: points.length >= 2
                          ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(40))
                          : null,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                    ),
                    children: [
                      const AppMapTiles(),
                      MarkerLayer(markers: _markers(context, data, now, pin: 24)),
                      const AppMapAttribution(),
                    ],
                  )
                : Container(color: c.bgSubtle),
          ),
          Positioned(
            left: 10,
            bottom: 10,
            child: MapLegend(items: [
              ('เก็บแล้ว', c.statusCollected),
              ('ยังไม่ถึง', c.statusPending),
              ('ข้าม', c.statusSkipped),
              ('เก็บไม่ได้', c.statusFailed),
              ('รถ', c.statusTruck),
            ]),
          ),
        ],
      ),
    );
  }
}

class _RoundsCard extends StatelessWidget {
  const _RoundsCard({required this.rounds, required this.now});

  final List<RoundSummary> rounds;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('รถวันนี้', style: AppText.headline.copyWith(color: c.textPrimary)),
          if (rounds.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'ยังไม่มีรถเริ่มรอบเก็บวันนี้ รถจะขึ้นที่นี่เมื่อมือถือประจำรถกดเริ่มรอบ',
                style: AppText.body.copyWith(color: c.textSecondary),
              ),
            ),
          for (var i = 0; i < rounds.length; i++) _RoundRow(round: rounds[i], now: now, divider: i > 0),
        ],
      ),
    );
  }
}

class _RoundRow extends StatelessWidget {
  const _RoundRow({required this.round, required this.now, required this.divider});

  final RoundSummary round;
  final DateTime now;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = round;
    final (pillText, pillColor, pillBg) = r.isEnded
        ? ('เก็บเสร็จแล้ว', c.statusCollected, c.tintCollected)
        : r.isLost(now)
            ? (
                r.lastSeen == null
                    ? 'ยังไม่มีสัญญาณ'
                    : 'ขาดสัญญาณ ${ThaiFormat.duration(now.difference(r.lastSeen!))}',
                c.statusSkipped,
                c.tintSkipped,
              )
            : ('กำลังเก็บ', c.statusTruck, c.tintTruck);
    final frac = r.total == 0 ? 0.0 : (r.collected / r.total).clamp(0.0, 1.0);
    final seen = r.lastSeen;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: divider ? Border(top: BorderSide(color: c.borderDefault)) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: r.routeName,
                      style: AppText.bodyStrong.copyWith(color: c.textPrimary),
                    ),
                    TextSpan(
                      text: '  ${r.routeCode} · ${r.deviceLabel}',
                      style: AppText.caption.copyWith(color: c.textSecondary),
                    ),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                constraints: const BoxConstraints(maxWidth: 170),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: pillBg, borderRadius: BorderRadius.circular(999)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: pillColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        pillText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption.copyWith(color: pillColor),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: frac,
                    minHeight: 6,
                    color: c.statusCollected,
                    backgroundColor: c.bgSubtle,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${r.collected}/${r.total} · ${seen == null ? '—' : ThaiFormat.isToday(seen) ? ThaiFormat.time(seen) : ThaiFormat.dateTime(seen)}',
                style: AppText.caption.copyWith(color: c.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
