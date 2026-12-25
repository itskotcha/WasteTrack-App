import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/app_prefs.dart';
import '../../data/round_engine.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu_sheet.dart';
import '../../widgets/app_top_bar.dart';
import 'truck_today_screen.dart';

/// แบตเตอรี่ต่ำกว่านี้ต้องเสียบชาร์จก่อนออกงาน
const minBatteryPercent = 20;

enum _St { checking, pass, fail }

class _Item {
  const _Item(this.state, this.detail, {this.action, this.onAction});
  final _St state;
  final String detail;
  final String? action;
  final VoidCallback? onAction;
}

/// M2 · ตรวจความพร้อม — ผ่านครบ 6 ข้อก่อนออกงาน
class TruckReadyScreen extends StatefulWidget {
  const TruckReadyScreen({super.key, required this.plate, this.justPaired = false});

  final String plate;
  final bool justPaired;

  @override
  State<TruckReadyScreen> createState() => _TruckReadyScreenState();
}

class _TruckReadyScreenState extends State<TruckReadyScreen> with WidgetsBindingObserver {
  TruckChecks get _checks => AppServices.instance.truckChecks;

  LocationAccess? _access;
  bool? _gps;
  double? _accuracy;
  bool _measuring = false;
  (int, bool)? _battery;
  int _pending = 0;
  TruckBundle? _bundle = TruckBundle.cached();
  bool _downloading = false;
  String? _downloadError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAll(autoDownload: true);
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
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// กลับมาจากหน้าตั้งค่าของเครื่อง (เปิด GPS / ให้สิทธิ์) ตรวจใหม่
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAll();
  }

  Future<void> _checkAll({bool autoDownload = false}) async {
    final access = await _checks.locationAccess();
    final gps = await _checks.gpsEnabled();
    final battery = await _checks.battery();
    if (!mounted) return;
    setState(() {
      _access = access;
      _gps = gps;
      _battery = battery;
      _pending = AppPrefs.instance.truckPendingCount;
    });
    await _sendPending();
    if (access == LocationAccess.granted && gps) await _measure();
    // โหลดใหม่ทุกครั้งที่เปิด (ตาราง/วันหยุดอาจเปลี่ยนระหว่างวัน) ถ้าไม่มีสัญญาณก็ใช้ข้อมูลเดิมในเครื่อง
    if (autoDownload) await _download(keepFresh: true);
  }

  bool _sending = false;
  bool _sendFailed = false;

  /// ส่งข้อมูลรอบก่อนที่ค้างในเครื่อง
  Future<void> _sendPending() async {
    if (AppPrefs.instance.truckPendingCount == 0 || _sending) return;
    setState(() => _sending = true);
    try {
      final left = await SyncQueue.flush(AppServices.instance.truck);
      if (mounted) {
        setState(() {
          _pending = left;
          _sendFailed = false;
        });
      }
    } catch (e) {
      debugPrint('ส่งข้อมูลค้างไม่ได้: $e');
      if (mounted) {
        setState(() {
          _pending = AppPrefs.instance.truckPendingCount;
          _sendFailed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _measure() async {
    if (_measuring) return;
    setState(() => _measuring = true);
    final a = await _checks.gpsAccuracy();
    if (!mounted) return;
    setState(() {
      _accuracy = a;
      _measuring = false;
    });
  }

  Future<void> _requestAccess() async {
    if (_access == LocationAccess.deniedForever) {
      await _checks.openAppSettings();
      return;
    }
    final a = await _checks.locationAccess(request: true);
    if (!mounted) return;
    setState(() => _access = a);
    if (a == LocationAccess.granted && (_gps ?? false)) await _measure();
  }

  /// keepFresh: ถ้าข้อมูลในเครื่องเป็นของวันนี้อยู่แล้ว โหลดไม่สำเร็จก็ไม่ถือว่าไม่ผ่าน
  Future<void> _download({bool keepFresh = false}) async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _downloadError = null;
    });
    try {
      final b = await AppServices.instance.truck.downloadBundle();
      if (mounted) setState(() => _bundle = b);
    } catch (e) {
      debugPrint('อัปเดตข้อมูลเส้นทางไม่ได้: $e');
      final fresh = _bundle?.isFresh(DateTime.now()) ?? false;
      if (mounted && !(keepFresh && fresh)) {
        setState(() => _downloadError = 'อัปเดตไม่ได้ ตรวจสัญญาณแล้วลองใหม่');
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  int get _gpsLimit => (_bundle?.settings.gpsAcceptM ?? 30);

  String _when(DateTime t) {
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    if (ThaiFormat.isToday(t, now)) return 'วันนี้ ${ThaiFormat.time(t)}';
    if (ThaiFormat.isToday(t, yesterday)) return 'เมื่อวาน ${ThaiFormat.time(t)}';
    return ThaiFormat.dateTime(t);
  }

  List<(String, _Item)> get _items {
    final access = switch (_access) {
      null => const _Item(_St.checking, 'กำลังตรวจ…'),
      LocationAccess.granted => const _Item(_St.pass, 'อนุญาตแล้ว'),
      LocationAccess.deniedForever => _Item(_St.fail, 'ถูกปิดไว้ เปิดในตั้งค่าของแอป',
          action: 'ตั้งค่า', onAction: _requestAccess),
      LocationAccess.denied => _Item(_St.fail, 'ยังไม่อนุญาต', action: 'อนุญาต', onAction: _requestAccess),
    };
    final gps = switch (_gps) {
      null => const _Item(_St.checking, 'กำลังตรวจ…'),
      true => const _Item(_St.pass, 'เปิดอยู่'),
      false => _Item(_St.fail, 'ปิดอยู่', action: 'เปิด', onAction: _checks.openLocationSettings),
    };
    final limit = '(ต้องดีกว่า ±$_gpsLimit ม.)';
    final _Item accuracy;
    if (_measuring) {
      accuracy = const _Item(_St.checking, 'กำลังวัด…');
    } else if (_access != LocationAccess.granted || _gps != true) {
      accuracy = _Item(_St.fail, 'ต้องอนุญาตและเปิด GPS ก่อน $limit');
    } else if (_accuracy == null) {
      accuracy = _Item(_St.fail, 'หาตำแหน่งไม่ได้ ออกไปที่โล่ง', action: 'วัดใหม่', onAction: _measure);
    } else if (_accuracy! <= _gpsLimit) {
      accuracy = _Item(_St.pass, '±${_accuracy!.round()} ม. $limit');
    } else {
      accuracy = _Item(_St.fail, '±${_accuracy!.round()} ม. $limit ออกไปที่โล่ง',
          action: 'วัดใหม่', onAction: _measure);
    }
    final battery = switch (_battery) {
      null => const _Item(_St.checking, 'กำลังตรวจ…'),
      (final p, true) => _Item(_St.pass, '$p% · กำลังชาร์จ'),
      (final p, false) when p >= minBatteryPercent => _Item(_St.pass, '$p%'),
      (final p, false) => _Item(_St.fail, '$p% เสียบชาร์จก่อนออกงาน', action: 'ตรวจใหม่', onAction: _checkAll),
    };
    final pending = _pending == 0
        ? const _Item(_St.pass, 'ไม่มี')
        : _sending
            ? _Item(_St.checking, 'กำลังส่ง $_pending รายการ…')
            : _Item(
                _St.fail,
                _sendFailed ? 'ค้าง $_pending รายการ ส่งไม่ได้ ตรวจสัญญาณ' : 'ค้าง $_pending รายการ',
                action: 'ส่ง',
                onAction: _sendPending,
              );
    final b = _bundle;
    final _Item route;
    if (_downloading) {
      route = const _Item(_St.checking, 'กำลังอัปเดต…');
    } else if (b != null && b.isFresh(DateTime.now())) {
      route = _Item(_St.pass, 'อัปเดต${_when(b.downloadedAt)} · ${b.routes.length} เส้นทาง ${b.binCount} จุด');
    } else {
      route = _Item(
        _St.fail,
        _downloadError ?? (b == null ? 'ยังไม่มีข้อมูลในเครื่อง' : 'อัปเดต${_when(b.downloadedAt)}'),
        action: 'อัปเดต',
        onAction: _download,
      );
    }
    return [
      ('สิทธิ์เข้าถึงตำแหน่ง', access),
      ('GPS', gps),
      ('ความแม่น GPS', accuracy),
      ('แบตเตอรี่', battery),
      ('ข้อมูลค้างส่งจากรอบก่อน', pending),
      ('ข้อมูลเส้นทางในเครื่อง', route),
    ];
  }

  void _go() {
    final b = _bundle;
    if (b == null) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => TruckTodayScreen(plate: widget.plate, bundle: b)),
    );
  }

  /// ข้ามได้เฉพาะเมื่อข้อที่ไม่ผ่านคือข้อมูลเส้นทาง (มีข้อมูลเดิม) หรือข้อมูลค้างส่ง
  void _skip(List<(String, _Item)> items) {
    final failing = [for (final (n, i) in items) if (i.state != _St.pass) n];
    const skippable = {'ข้อมูลค้างส่งจากรอบก่อน', 'ข้อมูลเส้นทางในเครื่อง'};
    final ok = _bundle != null && failing.isNotEmpty && failing.every(skippable.contains);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(ok
            ? 'ใช้ข้อมูลเส้นทางเดิมในเครื่อง (${_when(_bundle!.downloadedAt)})'
            : _bundle == null
                ? 'ยังไม่มีข้อมูลเส้นทางในเครื่อง ต้องอัปเดตอย่างน้อยครั้งแรก'
                : 'ข้ามได้เฉพาะข้อมูลเส้นทางและข้อมูลค้างส่ง ข้ออื่นต้องผ่านก่อน'),
      ));
    if (ok) _go();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    final passed = items.where((e) => e.$2.state == _St.pass).length;
    final all = passed == items.length;
    return Scaffold(
      appBar: AppTopBar(
        title: 'ตรวจความพร้อม',
        actions: [TopBarButton(icon: 'more', tooltip: 'เมนู', onPressed: () => showAppMenuSheet(context))],
      ),
      body: RefreshIndicator(
        color: c.accentPrimary,
        onRefresh: _checkAll,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('รถ ${widget.plate}', key: const Key('truck-plate'),
                style: AppText.title.copyWith(color: c.textPrimary)),
            const SizedBox(height: 4),
            Text(
              'ผ่านครบทุกข้อก่อนออกงาน · ผ่านแล้ว $passed / ${items.length}',
              key: const Key('ready-count'),
              style: AppText.body.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 4),
              decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++)
                    _CheckRow(title: items[i].$1, item: items[i].$2, divider: i > 0),
                ],
              ),
            ),
            const SizedBox(height: 32),
            GestureDetector(
              key: const Key('ready-skip'),
              onLongPress: all ? null : () => _skip(items),
              child: AppButton(
                key: const Key('ready-go'),
                label: 'พร้อมออกงาน',
                onPressed: all ? _go : null,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'ปุ่มจะกดได้เมื่อผ่านครบ ถ้าไม่มีสัญญาณ ใช้ข้อมูลเส้นทางเดิมในเครื่องได้ (กดค้างเพื่อข้าม)',
              style: AppText.caption.copyWith(color: c.textSecondary),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.title, required this.item, required this.divider});

  final String title;
  final _Item item;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg, icon) = switch (item.state) {
      _St.pass => (c.tintCollected, c.statusCollected, 'check'),
      _St.fail => (c.tintFailed, c.statusFailed, 'x'),
      _St.checking => (c.bgSubtle, c.textSecondary, null),
    };
    return Container(
      key: ValueKey('check-$title'),
      decoration: BoxDecoration(
        border: divider ? Border(top: BorderSide(color: c.borderDefault)) : null,
      ),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: icon == null
                ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                : AppIcon(icon, size: 18, color: fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.body.copyWith(color: c.textPrimary)),
                Text(
                  item.detail,
                  style: AppText.caption.copyWith(color: item.state == _St.fail ? c.statusFailed : c.textSecondary),
                ),
              ],
            ),
          ),
          if (item.action != null) ...[
            const SizedBox(width: 8),
            SizedBox(
              width: 104,
              child: AppButton(
                key: ValueKey('action-$title'),
                label: item.action!,
                kind: ButtonStyleKind.secondary,
                size: ButtonSize.medium,
                onPressed: item.onAction,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
