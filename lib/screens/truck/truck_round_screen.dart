import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../data/round_engine.dart';
import '../../data/truck_plan.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';
import '../../widgets/app_sheet.dart';
import 'truck_bins_screen.dart';
import 'truck_incident_screen.dart';
import 'truck_repairs_screen.dart';
import 'truck_summary_screen.dart';

/// เปิดรอบของงานนี้: ใช้รอบที่ค้างในเครื่อง → รอบบนเซิร์ฟเวอร์ (ติดตั้งแอปใหม่) → เริ่มรอบใหม่
Future<RoundSession> openRound(TruckBundle b, TruckJob job, DateTime now, {bool trial = false}) async {
  final today = dateOnly(now);
  final local = RoundStore.find(job, today);
  if (local != null) return local;
  if (!trial) {
    try {
      final st = await AppServices.instance.truck
          .roundState(job.route, today, job.makeupFor)
          .timeout(const Duration(seconds: 5));
      if (st != null) {
        final s = RoundSession(
          id: st['id'] as String,
          route: job.route,
          workDate: today,
          startedAt: DateTime.parse(st['started_at'] as String).toLocal(),
          makeupFor: job.makeupFor,
          reason: job.reason,
          endedAt: st['ended_at'] == null ? null : DateTime.parse(st['ended_at'] as String).toLocal(),
          marks: {
            for (final m in (st['statuses'] as List? ?? const []))
              '${m['bin_id']}': BinMark(
                status: markStatusFrom(m['status'] as String?),
                reason: m['reason'] as String?,
                at: DateTime.tryParse('${m['at']}')?.toLocal() ?? now,
              ),
          },
        );
        await RoundStore.save(s);
        return s;
      }
    } catch (_) {
      // ออฟไลน์: เริ่มรอบใหม่ในเครื่อง
    }
  }
  final s = RoundSession(
    id: newUuid(),
    route: job.route,
    workDate: today,
    startedAt: now,
    makeupFor: job.makeupFor,
    reason: job.reason,
    trial: trial,
  );
  await RoundStore.save(s);
  await SyncQueue.add({
    'op': 'start',
    'id': s.id,
    'route': s.route,
    'work_date': _d(today),
    'makeup_for': s.makeupFor == null ? null : _d(s.makeupFor!),
    'makeup_reason': s.reason,
    'trial': trial,
    'at': now.toUtc().toIso8601String(),
  });
  return s;
}

String _d(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// M4 · แผนที่ระหว่างเก็บ + M5 แผงถึงจุด + M6 สาเหตุเก็บไม่ได้
class TruckRoundScreen extends StatefulWidget {
  const TruckRoundScreen({
    super.key,
    required this.bundle,
    required this.session,
    this.title,
    this.repairs = const [],
  });

  final TruckBundle bundle;

  /// งานแก้ไขปัญหา แสดงเป็นหมุดสีม่วง
  final List<RepairJob> repairs;
  final RoundSession session;
  final String? title;

  @override
  State<TruckRoundScreen> createState() => _TruckRoundScreenState();
}

class _TruckRoundScreenState extends State<TruckRoundScreen> {
  final _map = MapController();
  late List<RepairJob> _repairs = [for (final r in widget.repairs) if (r.lat != null) r];

  Future<void> _openRepair(RepairJob j) async {
    final done = await openResolve(context, j);
    if (done == true && mounted) setState(() => _repairs = [..._repairs]..remove(j));
  }
  late final RoundSession _s = widget.session;
  late final List<TruckBin> _bins = [...(widget.bundle.route(_s.route)?.bins ?? const <TruckBin>[])]
    ..sort((a, b) => a.seq.compareTo(b.seq));

  StreamSubscription<GpsFix>? _gpsSub;
  Timer? _syncTimer;
  GpsFix? _fix;
  DateTime? _lastPosSent;
  bool _follow = true;
  bool _satellite = false;

  /// จุดที่แจ้งเตือนอยู่ (จากระยะ) หรือที่แตะเลือกเอง
  AlertTarget? _target;
  bool _manual = false;
  String? _lastAlertId;
  final _dismissed = <String>{};
  int _pending = SyncQueue.count;
  bool _syncFailed = false;

  @override
  void initState() {
    super.initState();
    _gpsSub = AppServices.instance.truckChecks.positions().listen(_onFix, onError: (_) {});
    AppServices.instance.truckChecks.keepScreenOn(true);
    _syncTimer = Timer.periodic(const Duration(seconds: 20), (_) => _flush());
    _flush();
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _syncTimer?.cancel();
    AppServices.instance.truckChecks.keepScreenOn(false);
    // ส่งที่เหลือ (เช่น ตำแหน่งรถล่าสุด) ก่อนออกจากหน้าแผนที่
    SyncQueue.flush(AppServices.instance.truck).catchError((_) => SyncQueue.count);
    super.dispose();
  }

  Future<void> _flush() async {
    try {
      final left = await SyncQueue.flush(AppServices.instance.truck);
      if (mounted) {
        setState(() {
          _pending = left;
          _syncFailed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _pending = SyncQueue.count;
          _syncFailed = true;
        });
      }
    }
  }

  void _onFix(GpsFix fix) {
    _s.addFix(fix);
    final now = fix.at;
    if (_lastPosSent == null || now.difference(_lastPosSent!).inSeconds >= 30) {
      _lastPosSent = now;
      SyncQueue.add({
        'op': 'pos',
        'round_id': _s.id,
        'lat': fix.lat,
        'lng': fix.lng,
        'accuracy_m': fix.accuracy,
        'speed_mps': fix.speed,
        'at': now.toUtc().toIso8601String(),
      });
      RoundStore.save(_s);
    }
    final cfg = widget.bundle.settings;
    // จุดที่กด "ไม่ใช่จุดนี้" กลับมาแจ้งได้เมื่อรถออกห่างแล้ว
    _dismissed.removeWhere((id) {
      final b = _bins.where((x) => x.id == id).firstOrNull;
      return b == null || distanceM(fix.lat, fix.lng, b.lat, b.lng) > cfg.alertRadiusM * 2;
    });
    setState(() {
      _fix = fix;
      if (_manual && _target != null) {
        // แผงที่เปิดเองอัปเดตระยะตามตำแหน่งรถ
        final b = _target!.bin;
        _target = AlertTarget(bin: b, distance: distanceM(fix.lat, fix.lng, b.lat, b.lng), group: _target!.group);
      }
      if (!_manual && !_s.paused) {
        _target = alertFor(_bins, _s, fix, cfg, dismissed: _dismissed);
        final id = _target?.bin.id;
        if (id != null && id != _lastAlertId) {
          HapticFeedback.vibrate();
          SystemSound.play(SystemSoundType.alert);
        }
        _lastAlertId = id;
      }
    });
    if (_follow && AppServices.instance.showMap) {
      _map.move(LatLng(fix.lat, fix.lng), _map.camera.zoom < 16 ? 18 : _map.camera.zoom);
    }
  }

  void _openBin(TruckBin b) {
    final pending = [for (final x in _bins) if (_s.statusOf(x.id) == MarkStatus.pending) x];
    setState(() {
      _manual = true;
      _target = AlertTarget(
        bin: b,
        distance: _fix == null ? -1 : distanceM(_fix!.lat, _fix!.lng, b.lat, b.lng),
        group: _s.statusOf(b.id) == MarkStatus.pending ? groupAround(b, pending, widget.bundle.settings) : const [],
      );
    });
  }

  void _closePanel({bool dismiss = false}) {
    setState(() {
      if (dismiss && _target != null) _dismissed.add(_target!.bin.id);
      _target = null;
      _manual = false;
    });
  }

  Future<void> _record(List<TruckBin> bins, MarkStatus status, {String? reason, bool undoable = true}) async {
    final now = DateTime.now();
    final before = {for (final b in bins) b.id: _s.marks[b.id]};
    for (final b in bins) {
      _s.marks[b.id] = BinMark(status: status, reason: reason, at: now);
      await SyncQueue.add({
        'op': 'event',
        'id': newUuid(),
        'round_id': _s.id,
        'bin_id': b.id,
        'status': status.name,
        'reason': reason,
        'lat': _fix?.lat,
        'lng': _fix?.lng,
        'accuracy_m': _fix?.accuracy,
        'at': now.toUtc().toIso8601String(),
      });
    }
    await RoundStore.save(_s);
    if (!mounted) return;
    setState(() {
      _manual = false;
      _target = _s.paused ? null : alertFor(_bins, _s, _fix, widget.bundle.settings, dismissed: _dismissed);
      _lastAlertId = _target?.bin.id;
      _pending = SyncQueue.count;
    });
    _flush();
    if (!undoable) return;
    final label = switch (status) {
      MarkStatus.collected => 'เก็บแล้ว',
      MarkStatus.failed => 'เก็บไม่ได้',
      MarkStatus.skipped => 'ข้าม',
      MarkStatus.pending => 'รอเก็บ',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 4),
        content: Text('${bins.map((b) => b.code).join(', ')} · $label'),
        action: SnackBarAction(
          label: 'เลิกทำ',
          onPressed: () => _undo(bins, before),
        ),
      ));
  }

  Future<void> _undo(List<TruckBin> bins, Map<String, BinMark?> before) async {
    final now = DateTime.now();
    for (final b in bins) {
      final prev = before[b.id];
      if (prev == null) {
        _s.marks.remove(b.id);
      } else {
        _s.marks[b.id] = prev;
      }
      await SyncQueue.add({
        'op': 'event',
        'id': newUuid(),
        'round_id': _s.id,
        'bin_id': b.id,
        'status': (prev?.status ?? MarkStatus.pending).name,
        'reason': prev?.reason,
        'at': now.toUtc().toIso8601String(),
      });
    }
    await RoundStore.save(_s);
    if (mounted) setState(() => _pending = SyncQueue.count);
    _flush();
  }

  Future<void> _failReason(TruckBin b) async {
    final c = context.colors;
    final reasons = widget.bundle.settings.failReasons;
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.bgSurface,
      barrierColor: const Color(0x80000000),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('เก็บ ${b.code} ไม่ได้ เพราะ…', style: AppText.title.copyWith(color: c.textPrimary)),
              const SizedBox(height: 4),
              Text('แตะครั้งเดียว บันทึกทันที', style: AppText.body.copyWith(color: c.textSecondary)),
              const SizedBox(height: 16),
              for (final r in reasons) ...[
                AppButton(
                  key: ValueKey('fail-$r'),
                  label: r,
                  kind: ButtonStyleKind.secondary,
                  onPressed: () => Navigator.of(ctx).pop(r),
                ),
                const SizedBox(height: 10),
              ],
              AppButton(
                label: 'ยกเลิก',
                kind: ButtonStyleKind.outline,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
    if (reason != null) await _record([b], MarkStatus.failed, reason: reason);
  }

  Future<void> _menu() async {
    final c = context.colors;
    final pick = await showAppSheet<String>(
      context,
      title: 'เมนูรอบเก็บ',
      children: (ctx) => [
        SheetRow(
          key: const Key('menu-list'),
          divider: false,
          title: 'รายการจุด',
          subtitle: 'ค้นหาและดูสถานะทุกจุด',
          onTap: () => Navigator.of(ctx).pop('list'),
        ),
        SheetRow(
          key: const Key('menu-incident'),
          title: 'แจ้งเหตุขัดข้อง',
          titleColor: c.statusFailed,
          subtitle: 'รถเสีย ถนนปิด รถเต็ม ส่งถึงหัวหน้างานทันที',
          onTap: () => Navigator.of(ctx).pop('incident'),
        ),
        SheetRow(
          key: const Key('menu-summary'),
          title: 'สรุปและจบรอบ',
          onTap: () => Navigator.of(ctx).pop('summary'),
        ),
      ],
    );
    if (!mounted) return;
    switch (pick) {
      case 'list':
        final b = await Navigator.of(context).push<TruckBin>(MaterialPageRoute(
          builder: (_) => TruckBinsScreen(bins: _bins, session: _s, fix: _fix, title: widget.title),
        ));
        if (b != null && mounted) {
          _follow = false;
          if (AppServices.instance.showMap) _map.move(LatLng(b.lat, b.lng), 18);
          _openBin(b);
        }
      case 'incident':
        await _incident();
      case 'summary':
        await _openSummary();
    }
  }

  Future<void> _incident() async {
    final r = await Navigator.of(context).push<IncidentReport>(MaterialPageRoute(
      builder: (_) => TruckIncidentScreen(bins: _bins, fix: _fix),
    ));
    if (r == null || !mounted) return;
    await SyncQueue.add({
      'op': 'incident',
      'id': r.id,
      'round_id': _s.id,
      'kind': r.kind,
      'note': r.note,
      'near_bin': r.nearBin?.code,
      'lat': _fix?.lat,
      'lng': _fix?.lng,
      'pause': r.pause,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    if (r.pause) _s.pauseIncidentId = r.id;
    await RoundStore.save(_s);
    if (!mounted) return;
    setState(() {
      if (r.pause) {
        _target = null;
        _manual = false;
      }
      _pending = SyncQueue.count;
    });
    _flush();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('แจ้งเหตุ "${r.kind}" ถึงหัวหน้างานแล้ว')));
  }

  Future<void> _resume() async {
    final id = _s.pauseIncidentId;
    if (id == null) return;
    await SyncQueue.add({'op': 'resume', 'incident_id': id, 'at': DateTime.now().toUtc().toIso8601String()});
    _s.pauseIncidentId = null;
    await RoundStore.save(_s);
    if (!mounted) return;
    setState(() {
      _pending = SyncQueue.count;
      _target = alertFor(_bins, _s, _fix, widget.bundle.settings, dismissed: _dismissed);
      _lastAlertId = _target?.bin.id;
    });
    _flush();
  }

  /// M7 · แจ้งตำแหน่งจริงของถัง (ยืนอยู่ตรงถัง) หมุดยังไม่ย้ายจนกว่าหัวหน้างานจะอนุมัติ
  Future<void> _reportLocation(TruckBin b) async {
    final c = context.colors;
    final fix = _fix;
    final minAcc = widget.bundle.settings.requestMinAccuracyM;
    final d = fix == null ? null : distanceM(fix.lat, fix.lng, b.lat, b.lng);
    final ok = fix != null && fix.accuracy <= minAcc;
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.bgSurfaceRaised,
        title: Text('แจ้งตำแหน่งจริงของ ${b.code}', style: AppText.title.copyWith(color: c.textPrimary)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (AppServices.instance.showMap && fix != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 170,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCameraFit: CameraFit.coordinates(
                          coordinates: [LatLng(b.lat, b.lng), LatLng(fix.lat, fix.lng)],
                          padding: const EdgeInsets.all(40),
                          maxZoom: 19,
                        ),
                        interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                      ),
                      children: [
                        const AppMapTiles(satellite: true),
                        PolylineLayer(polylines: [
                          Polyline(
                            points: [LatLng(b.lat, b.lng), LatLng(fix.lat, fix.lng)],
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        ]),
                        MarkerLayer(markers: [
                          Marker(
                            point: LatLng(b.lat, b.lng),
                            width: 40,
                            height: 40,
                            child: MapPinMarker(label: 'เดิม', color: c.statusFailed, size: 38),
                          ),
                          Marker(
                            point: LatLng(fix.lat, fix.lng),
                            width: 20,
                            height: 20,
                            child: Container(
                              decoration: BoxDecoration(
                                color: c.statusCollected,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                              ),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
              if (AppServices.instance.showMap && fix != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    MapPinMarker(label: '', color: c.statusFailed, size: 12),
                    const SizedBox(width: 4),
                    Text('หมุดเดิม', style: AppText.caption.copyWith(color: c.textSecondary)),
                    const SizedBox(width: 12),
                    MapPinMarker(label: '', color: c.statusCollected, size: 12),
                    const SizedBox(width: 4),
                    Text('ที่คุณยืน', style: AppText.caption.copyWith(color: c.textSecondary)),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Text('ยืนอยู่ตรงถังจริงใช่ไหม', style: AppText.headline.copyWith(color: c.textPrimary)),
              Text(
                fix == null
                    ? 'ยังไม่มีตำแหน่ง GPS รอสักครู่'
                    : 'ห่างจากหมุดเดิม ${formatDistance(d!)} · GPS ±${fix.accuracy.round()} ม.',
                key: const Key('location-detail'),
                style: AppText.body.copyWith(color: c.textSecondary),
              ),
              if (fix != null && !ok)
                Text('GPS ยังไม่แม่นพอ (ต้องดีกว่า ±$minAcc ม.) ยืนนิ่ง ๆ ที่โล่งสักครู่แล้วลองใหม่',
                    style: AppText.label.copyWith(color: c.statusFailed)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: c.bgSubtle, borderRadius: BorderRadius.circular(10)),
                child: Text('หมุดจะยังไม่ย้ายจนกว่าหัวหน้างานจะอนุมัติ',
                    style: AppText.caption.copyWith(color: c.textSecondary)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('ยกเลิก')),
          FilledButton(
            key: const Key('location-send'),
            onPressed: ok ? () => Navigator.of(ctx).pop(true) : null,
            child: const Text('ส่งคำขอ'),
          ),
        ],
      ),
    );
    if (send != true || fix == null || !mounted) return;
    await SyncQueue.add({
      'op': 'location',
      'id': newUuid(),
      'round_id': _s.id,
      'bin_id': b.id,
      'lat': fix.lat,
      'lng': fix.lng,
      'accuracy_m': fix.accuracy,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    if (!mounted) return;
    setState(() => _pending = SyncQueue.count);
    _flush();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('ส่งคำขอย้ายหมุด ${b.code} แล้ว รอหัวหน้างานอนุมัติ')));
  }

  Future<void> _openSummary({TruckBin? focus}) async {
    final r = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(builder: (_) => TruckSummaryScreen(bundle: widget.bundle, session: _s, title: widget.title)),
    );
    if (!mounted) return;
    setState(() => _pending = SyncQueue.count);
    if (r == TruckSummaryScreen.ended) {
      Navigator.of(context).pop(true);
    } else if (r is TruckBin) {
      _follow = false;
      if (AppServices.instance.showMap) _map.move(LatLng(r.lat, r.lng), 18);
      _openBin(r);
    }
  }

  Color _pinColor(AppColors c, TruckBin b) => switch (_s.statusOf(b.id)) {
        MarkStatus.collected => c.statusCollected,
        MarkStatus.skipped => c.statusSkipped,
        MarkStatus.failed => c.statusFailed,
        MarkStatus.pending => _target?.bin.id == b.id ? c.statusAlert : c.statusPending,
      };

  Widget _mapView(AppColors c) {
    if (!AppServices.instance.showMap) {
      // เทสต์: แทนแผนที่ด้วยปุ่มของแต่ละจุด
      return SingleChildScrollView(
        padding: const EdgeInsets.only(top: 150, bottom: 400),
        child: Wrap(
          children: [
            for (final b in _bins)
              TextButton(key: ValueKey('pin-${b.code}'), onPressed: () => _openBin(b), child: Text(b.code)),
            for (final r in _repairs)
              TextButton(key: ValueKey('repair-pin-${r.caseNo}'), onPressed: () => _openRepair(r), child: Text(r.caseLabel)),
          ],
        ),
      );
    }
    final pts = [for (final b in _bins) LatLng(b.lat, b.lng)];
    final center = _fix != null ? LatLng(_fix!.lat, _fix!.lng) : (pts.isEmpty ? const LatLng(18.29, 99.49) : pts.first);
    final t = _target?.bin;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: center,
        initialZoom: 17,
        maxZoom: 20,
        onPositionChanged: (_, hasGesture) {
          if (hasGesture && _follow) setState(() => _follow = false);
        },
      ),
      children: [
        AppMapTiles(satellite: _satellite),
        if (pts.length > 1)
          PolylineLayer(polylines: [
            Polyline(points: pts, color: c.statusTruck.withAlpha(140), strokeWidth: 3),
          ]),
        if (t != null && !_manual)
          CircleLayer(circles: [
            CircleMarker(
              point: LatLng(t.lat, t.lng),
              radius: widget.bundle.settings.alertRadiusM.toDouble(),
              useRadiusInMeter: true,
              color: c.statusAlert.withAlpha(50),
              borderColor: c.statusAlert,
              borderStrokeWidth: 1.5,
            ),
          ]),
        if (_fix != null)
          CircleLayer(circles: [
            CircleMarker(
              point: LatLng(_fix!.lat, _fix!.lng),
              radius: _fix!.accuracy,
              useRadiusInMeter: true,
              color: c.statusTruck.withAlpha(40),
            ),
          ]),
        MarkerLayer(markers: [
          for (final r in _repairs)
            Marker(
              point: LatLng(r.lat!, r.lng!),
              width: 34,
              height: 34,
              child: GestureDetector(
                onTap: () => _openRepair(r),
                child: MapPinMarker(label: '!', color: c.statusRequest, size: 32),
              ),
            ),
          for (final b in _bins)
            Marker(
              point: LatLng(b.lat, b.lng),
              width: t?.id == b.id ? 40 : 30,
              height: t?.id == b.id ? 40 : 30,
              child: GestureDetector(
                onTap: () => _openBin(b),
                child: MapPinMarker(label: '${b.seq}', color: _pinColor(c, b), size: t?.id == b.id ? 38 : 28),
              ),
            ),
          if (_fix != null)
            Marker(
              point: LatLng(_fix!.lat, _fix!.lng),
              width: 24,
              height: 24,
              child: Container(
                decoration: BoxDecoration(
                  color: c.statusTruck,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4)],
                ),
              ),
            ),
        ]),
        const AppMapAttribution(),
      ],
    );
  }

  Widget _statusCard(AppColors c) {
    final (col, skip, fail, rest) = _s.counts(_bins);
    final total = _bins.isEmpty ? 1 : _bins.length;
    final next = nextPending(_bins, _s);
    final acc = _fix?.accuracy;
    final gpsColor = acc == null
        ? c.textSecondary
        : acc <= widget.bundle.settings.gpsAcceptM
            ? c.statusCollected
            : c.statusFailed;
    int flex(int v) => (v * 1000 ~/ total).clamp(1, 1000);
    return Container(
      key: const Key('round-status'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: c.overlaySurface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon('satellite', size: 18, color: gpsColor),
              const SizedBox(width: 4),
              Text(acc == null ? 'กำลังหา GPS' : 'GPS ±${acc.round()} ม.',
                  style: AppText.label.copyWith(color: gpsColor)),
              const Spacer(),
              Text('เหลือ $rest / ${_bins.length} จุด',
                  key: const Key('round-left'), style: AppText.headline.copyWith(color: c.textPrimary)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 6,
              child: Row(
                children: [
                  if (col > 0) Expanded(flex: flex(col), child: Container(color: c.statusCollected)),
                  if (skip > 0) Expanded(flex: flex(skip), child: Container(color: c.statusSkipped)),
                  if (fail > 0) Expanded(flex: flex(fail), child: Container(color: c.statusFailed)),
                  if (rest > 0) Expanded(flex: flex(rest), child: Container(color: c.bgSubtle)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            next == null
                ? 'เก็บครบทุกจุดแล้ว'
                : 'ถัดไป: ${next.code} (ลำดับ ${next.seq})'
                    '${_fix == null ? '' : ' · ${formatDistance(distanceM(_fix!.lat, _fix!.lng, next.lat, next.lng))}'}',
            key: const Key('round-next'),
            style: AppText.body.copyWith(color: c.textSecondary),
          ),
          if (_pending > 0) ...[
            const SizedBox(height: 4),
            Text(
              _syncFailed ? 'ค้างส่ง $_pending รายการ · จะส่งเองเมื่อมีสัญญาณ' : 'กำลังส่ง $_pending รายการ…',
              key: const Key('round-pending'),
              style: AppText.caption.copyWith(color: c.statusSkipped),
            ),
          ],
        ],
      ),
    );
  }

  Widget _panel(AppColors c, AlertTarget t) {
    final b = t.bin;
    final status = _s.statusOf(b.id);
    final radius = widget.bundle.settings.alertRadiusM;
    final near = t.distance >= 0 && t.distance <= radius;
    // เส้นทางจริงบันทึกได้เฉพาะเมื่อรถอยู่ในรัศมีของจุด (เส้นทางทดลองกดได้ทุกที่ ไว้ฝึกใช้)
    final canRecord = _s.trial || near;
    final parts = [
      'ลำดับที่ ${b.seq}',
      if (t.distance >= 0) 'ห่าง ${formatDistance(t.distance)}',
      if (t.group.isNotEmpty) 'มีจุดใกล้กัน ${t.group.length} จุด',
      if (b.note != null && b.note!.isNotEmpty) b.note!,
    ];
    return Container(
      key: const Key('arrive-panel'),
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
      decoration: BoxDecoration(
        color: c.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: c.borderDefault, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    near && status == MarkStatus.pending ? 'ถึงจุด ${b.code}' : 'จุด ${b.code}',
                    key: const Key('panel-title'),
                    style: AppText.title.copyWith(fontSize: 28, color: c.textPrimary),
                  ),
                ),
                IconButton(
                  key: const Key('panel-close'),
                  tooltip: 'ปิด',
                  onPressed: () => _closePanel(dismiss: !_manual),
                  icon: AppIcon('x', size: 22, color: c.textSecondary),
                ),
              ],
            ),
            Text(parts.join(' · '), style: AppText.body.copyWith(color: c.textSecondary)),
            const SizedBox(height: 14),
            if (status != MarkStatus.pending) ...[
              Text(
                switch (status) {
                  MarkStatus.collected => 'บันทึกว่าเก็บแล้ว',
                  MarkStatus.skipped => 'บันทึกว่าข้าม',
                  MarkStatus.failed => 'เก็บไม่ได้ · ${_s.marks[b.id]?.reason ?? ''}',
                  MarkStatus.pending => '',
                },
                style: AppText.bodyStrong.copyWith(color: c.textPrimary),
              ),
              const SizedBox(height: 12),
              AppButton(
                key: const Key('mark-reset'),
                label: 'เปลี่ยนเป็นรอเก็บ',
                kind: ButtonStyleKind.secondary,
                onPressed: () => _record([b], MarkStatus.pending, undoable: false),
              ),
            ] else ...[
              if (!canRecord) ...[
                Container(
                  key: const Key('too-far'),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: c.tintSkipped, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    t.distance < 0
                        ? 'ยังไม่มีตำแหน่ง GPS บันทึกได้เมื่อรถอยู่ห่างจุดไม่เกิน $radius ม.'
                        : 'อยู่ห่าง ${formatDistance(t.distance)} บันทึกได้เมื่อรถอยู่ห่างจุดไม่เกิน $radius ม.',
                    style: AppText.label.copyWith(color: c.statusSkipped),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              AppButton(
                key: const Key('mark-collected'),
                label: 'เก็บแล้ว',
                onPressed: canRecord ? () => _record([b], MarkStatus.collected) : null,
              ),
              if (t.group.isNotEmpty) ...[
                const SizedBox(height: 10),
                AppButton(
                  key: const Key('mark-group'),
                  label: 'เก็บแล้วทั้งกลุ่ม ${t.group.length + 1} จุด '
                      '(${([b, ...t.group]..sort((x, y) => x.seq.compareTo(y.seq))).map((x) => x.seq).join(', ')})',
                  kind: ButtonStyleKind.secondary,
                  onPressed: !canRecord ? null : () => _record([b, ...t.group], MarkStatus.collected),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      key: const Key('mark-failed'),
                      label: 'เก็บไม่ได้',
                      kind: ButtonStyleKind.outline,
                      size: ButtonSize.medium,
                      onPressed: !canRecord ? null : () => _failReason(b),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppButton(
                      key: const Key('mark-skipped'),
                      label: 'ข้ามจุด',
                      kind: ButtonStyleKind.outline,
                      size: ButtonSize.medium,
                      onPressed: !canRecord ? null : () => _record([b], MarkStatus.skipped),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppButton(
                      key: const Key('mark-notthis'),
                      label: 'ไม่ใช่จุดนี้',
                      kind: ButtonStyleKind.outline,
                      size: ButtonSize.medium,
                      onPressed: () => _closePanel(dismiss: true),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                key: const Key('report-location'),
                onPressed: () => _reportLocation(b),
                icon: AppIcon('pin', size: 18, color: c.textSecondary),
                label: Text('หมุดไม่ตรงถัง? แจ้งตำแหน่งจริงให้หัวหน้างาน',
                    style: AppText.label.copyWith(color: c.textSecondary)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final allDone = _bins.isNotEmpty && nextPending(_bins, _s) == null;
    return Scaffold(
      appBar: AppTopBar(
        title: widget.title ?? _s.route,
        showBack: true,
        actions: [
          TopBarButton(
            key: const Key('sync-button'),
            icon: _pending == 0 ? 'cloud_check' : 'cloud_off',
            tooltip: _pending == 0 ? 'ส่งข้อมูลครบแล้ว' : 'ค้างส่ง $_pending รายการ แตะเพื่อส่ง',
            color: _pending == 0 ? null : c.statusSkipped,
            onPressed: _flush,
          ),
          TopBarButton(
            icon: 'layers',
            tooltip: _satellite ? 'แผนที่ถนน' : 'ภาพดาวเทียม',
            onPressed: () => setState(() => _satellite = !_satellite),
          ),
          TopBarButton(
            key: const Key('round-menu'),
            icon: 'more',
            tooltip: 'เมนู',
            onPressed: _menu,
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(child: _mapView(c)),
          Positioned(left: 12, right: 12, top: 12, child: _statusCard(c)),
          if (!_follow && _target == null)
            Positioned(
              right: 16,
              bottom: allDone ? 120 : 24,
              child: Material(
                color: c.bgSurfaceRaised,
                shape: const CircleBorder(),
                elevation: 3,
                child: IconButton(
                  key: const Key('follow-truck'),
                  tooltip: 'ตามตำแหน่งรถ',
                  iconSize: 24,
                  padding: const EdgeInsets.all(16),
                  onPressed: () {
                    setState(() => _follow = true);
                    if (_fix != null && AppServices.instance.showMap) _map.move(LatLng(_fix!.lat, _fix!.lng), 18);
                  },
                  icon: AppIcon('locate', size: 24, color: c.textPrimary),
                ),
              ),
            ),
          if (_s.paused)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: Container(
                  key: const Key('pause-banner'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: c.tintFailed, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('พักรอบอยู่ · ไม่แจ้งเตือนจุด', style: AppText.headline.copyWith(color: c.statusFailed)),
                      const SizedBox(height: 10),
                      AppButton(key: const Key('resume-round'), label: 'กลับมาเก็บต่อ', onPressed: _resume),
                    ],
                  ),
                ),
              ),
            )
          else if (_target != null)
            Positioned(left: 0, right: 0, bottom: 0, child: _panel(c, _target!))
          else if (allDone)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('เก็บครบทุกจุดแล้ว', style: AppText.headline.copyWith(color: c.textPrimary)),
                      const SizedBox(height: 10),
                      AppButton(key: const Key('go-summary'), label: 'สรุปและจบรอบ', onPressed: _openSummary),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
