import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app.dart';
import '../../data/admin_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';

void _snack(BuildContext context, String m) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));
}

Future<String?> _textDialog(BuildContext context, {required String title, String? hint, String initial = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(title: title, hint: hint, initial: initial),
    );

/// กล่องกรอกข้อความ: ตัวควบคุมข้อความอยู่กับ widget ของกล่องเอง
/// (ไม่ dispose ระหว่างที่กล่องกำลังปิด ซึ่งทำให้แอปล้มตอนกดยกเลิก)
class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, this.hint, this.initial = ''});

  final String title;
  final String? hint;
  final String initial;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          key: const Key('dialog-field'),
          controller: _ctl,
          autofocus: true,
          decoration: InputDecoration(hintText: widget.hint),
        ),
        actions: [
          TextButton(
            key: const Key('dialog-cancel'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            key: const Key('dialog-ok'),
            onPressed: () => Navigator.of(context).pop(_ctl.text.trim()),
            child: const Text('ตกลง'),
          ),
        ],
      );
}

/// S11 · รถและอุปกรณ์: มือถือ 1 เครื่องต่อรถ 1 คัน ผูกด้วย QR
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key});

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  List<Vehicle>? _items;
  String? _error;
  String? _expanded; // รถที่เปิด QR อยู่
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    // นับถอยหลังอายุ QR และดึงสถานะใหม่ (รู้ว่ามือถือสแกนผูกแล้ว)
    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_expanded != null) _load();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final v = await AppServices.instance.admin.vehicles();
      if (mounted) {
        setState(() {
          _items = v;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'โหลดรายการรถไม่ได้');
    }
  }

  Future<void> _add() async {
    final plate = await _textDialog(context, title: 'เพิ่มรถ', hint: 'ทะเบียน เช่น 82-1234 เชียงใหม่');
    if (plate == null || plate.isEmpty || !mounted) return;
    try {
      await AppServices.instance.admin.saveVehicle(plate: plate);
      await _load();
    } catch (e) {
      if (mounted) _snack(context, e.toString().contains('มีอยู่แล้ว') ? 'ทะเบียน $plate มีอยู่แล้ว' : 'เพิ่มรถไม่สำเร็จ');
    }
  }

  Future<void> _newQr(Vehicle v) async {
    try {
      await AppServices.instance.admin.newPairToken(v.id);
      setState(() => _expanded = v.id);
      await _load();
    } catch (_) {
      if (mounted) _snack(context, 'สร้าง QR ไม่สำเร็จ');
    }
  }

  Future<void> _unpair(Vehicle v) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ยกเลิกเครื่องของ ${v.plate}?'),
        content: const Text('มือถือเครื่องเดิมจะใช้กับรถคันนี้ไม่ได้ ต้องสแกน QR ผูกใหม่'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('ไม่ใช่')),
          TextButton(
            key: const Key('confirm-unpair'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ยกเลิกเครื่อง'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await AppServices.instance.admin.unpair(v.id);
      await _load();
    } catch (_) {
      if (mounted) _snack(context, 'ยกเลิกเครื่องไม่สำเร็จ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    final now = DateTime.now();
    return Scaffold(
      appBar: const AppTopBar(title: 'รถและอุปกรณ์', showBack: true),
      body: RefreshIndicator(
        color: c.accentPrimary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('มือถือ 1 เครื่องต่อรถ 1 คัน', style: AppText.label.copyWith(color: c.textSecondary)),
                ),
                SizedBox(
                  width: 150,
                  child: AppButton(
                    key: const Key('add-vehicle'),
                    label: '+ เพิ่มรถ',
                    kind: ButtonStyleKind.secondary,
                    size: ButtonSize.medium,
                    onPressed: _add,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (items == null)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(
                  child: _error == null
                      ? CircularProgressIndicator(color: c.accentPrimary)
                      : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
                ),
              )
            else if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text(
                  'ยังไม่มีรถในระบบ กด "+ เพิ่มรถ" ใส่ทะเบียน แล้วให้มือถือประจำรถสแกน QR เพื่อผูกเครื่อง',
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: c.textSecondary),
                ),
              )
            else
              for (final v in items) ...[
                _VehicleCard(
                  vehicle: v,
                  now: now,
                  expanded: _expanded == v.id || (!v.isPaired && v.pairPayload != null),
                  onTap: () => setState(() => _expanded = _expanded == v.id ? null : v.id),
                  onNewQr: () => _newQr(v),
                  onUnpair: () => _unpair(v),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({
    required this.vehicle,
    required this.now,
    required this.expanded,
    required this.onTap,
    required this.onNewQr,
    required this.onUnpair,
  });

  final Vehicle vehicle;
  final DateTime now;
  final bool expanded;
  final VoidCallback onTap;
  final VoidCallback onNewQr;
  final VoidCallback onUnpair;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = vehicle;
    final (pill, fg, bg) = !v.isPaired
        ? ('ยังไม่ผูกเครื่อง', c.textSecondary, c.bgSubtle)
        : v.isOnline(now)
            ? ('ออนไลน์', c.statusCollected, c.tintCollected)
            : ('ขาดสัญญาณ', c.statusSkipped, c.tintSkipped);
    final detail = v.isPaired
        ? [
            v.deviceModel ?? 'มือถือประจำรถ',
            if (v.osVersion != null) v.osVersion!,
            if (v.appVersion != null) 'แอป ${v.appVersion}',
            'ล่าสุด ${v.lastSeen == null ? '—' : ThaiFormat.isToday(v.lastSeen!) ? ThaiFormat.time(v.lastSeen!) : ThaiFormat.dateTime(v.lastSeen!)}',
          ].join(' · ')
        : 'กดเพื่อสร้าง QR ให้มือถือประจำรถสแกน';
    final left = v.pairExpires?.difference(now);
    return Material(
      color: c.bgSurface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('vehicle-${v.plate}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppIcon('truck', size: 20, color: c.textPrimary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(v.plate, style: AppText.bodyStrong.copyWith(color: c.textPrimary))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Text(pill, style: AppText.caption.copyWith(color: fg)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(detail, style: AppText.caption.copyWith(color: c.textSecondary)),
              if (v.isPaired && !expanded) ...[
                const SizedBox(height: 2),
                Text('แตะเพื่อเปลี่ยนเครื่องหรือยกเลิกเครื่องเดิม',
                    style: AppText.caption.copyWith(color: c.accentPrimary)),
              ],
              if (expanded && v.isPaired) ...[
                const SizedBox(height: 8),
                Text(
                  'เปลี่ยนเครื่อง: สร้าง QR ใหม่แล้วสแกนด้วยมือถือเครื่องใหม่ เครื่องเดิมจะหลุดเอง '
                  'ถ้าเครื่องหายหรือเสีย กดยกเลิกเครื่องเดิมได้ทันที',
                  style: AppText.caption.copyWith(color: c.textSecondary),
                ),
              ],
              if (expanded) ...[
                const SizedBox(height: 12),
                if (v.pairPayload != null && left != null && !left.isNegative) ...[
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      color: Colors.white,
                      child: QrImageView(
                        key: const Key('pair-qr'),
                        data: v.pairPayload!,
                        size: 160,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ให้มือถือประจำรถเปิดแอป แล้วสแกน QR นี้ · รหัส ${v.pairToken} · '
                    'หมดอายุใน ${left.inMinutes < 1 ? 'ไม่ถึง 1' : left.inMinutes} นาที',
                    textAlign: TextAlign.center,
                    style: AppText.caption.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        key: ValueKey('new-qr-${v.plate}'),
                        label: v.pairPayload == null ? 'สร้าง QR ผูกเครื่อง' : 'สร้าง QR ใหม่',
                        kind: ButtonStyleKind.outline,
                        size: ButtonSize.medium,
                        onPressed: onNewQr,
                      ),
                    ),
                    if (v.isPaired) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppButton(
                          key: ValueKey('unpair-${v.plate}'),
                          label: 'ยกเลิกเครื่องเดิม',
                          kind: ButtonStyleKind.danger,
                          size: ButtonSize.medium,
                          onPressed: onUnpair,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// S12 · ตั้งค่าการแจ้งเตือน (มีผลกับรถทุกคันตั้งแต่รอบถัดไป)
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppSettings? _saved;
  AppSettings? _s;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AppServices.instance.admin.settings().then((s) {
      if (mounted) {
        setState(() {
          _saved = s;
          _s = s;
        });
      }
    }, onError: (_) {
      if (mounted) _snack(context, 'โหลดค่าตั้งไม่ได้');
    });
  }

  Future<void> _save() async {
    final s = _s;
    if (s == null) return;
    setState(() => _busy = true);
    try {
      await AppServices.instance.admin.saveSettings(s);
      if (!mounted) return;
      setState(() => _saved = s);
      _snack(context, 'บันทึกแล้ว มีผลกับรถทุกคันตั้งแต่รอบถัดไป');
    } catch (_) {
      if (mounted) _snack(context, 'บันทึกไม่สำเร็จ');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addReason() async {
    final r = await _textDialog(context, title: 'เพิ่มสาเหตุเก็บไม่ได้', hint: 'เช่น ถนนน้ำท่วม');
    if (r == null || r.isEmpty || !mounted) return;
    final s = _s!;
    if (s.failReasons.contains(r)) return;
    setState(() => _s = s.copyWith(failReasons: [...s.failReasons, r]));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = _s;
    Widget stepper(String key, String label, int value, String unit, int min, int max, int step,
            ValueChanged<int> onChanged) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(child: Text(label, style: AppText.body.copyWith(color: c.textPrimary))),
              Container(
                decoration: BoxDecoration(color: c.bgSubtle, borderRadius: BorderRadius.circular(10)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: ValueKey('$key-minus'),
                      visualDensity: VisualDensity.compact,
                      onPressed: value - step < min ? null : () => onChanged(value - step),
                      icon: Text('−', style: AppText.headline.copyWith(color: c.accentPrimary)),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text('$value $unit',
                          key: ValueKey('$key-value'),
                          textAlign: TextAlign.center,
                          style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                    ),
                    IconButton(
                      key: ValueKey('$key-plus'),
                      visualDensity: VisualDensity.compact,
                      onPressed: value + step > max ? null : () => onChanged(value + step),
                      icon: Text('+', style: AppText.headline.copyWith(color: c.accentPrimary)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    return Scaffold(
      appBar: const AppTopBar(title: 'ตั้งค่าการแจ้งเตือน', showBack: true),
      body: s == null
          ? Center(child: CircularProgressIndicator(color: c.accentPrimary))
          : ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              children: [
                Text('มีผลกับรถทุกคันตั้งแต่รอบถัดไป', style: AppText.caption.copyWith(color: c.textSecondary)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    children: [
                      stepper('radius', 'รัศมีแจ้งเตือน', s.alertRadiusM, 'ม.', 5, 100, 5,
                          (v) => setState(() => _s = s.copyWith(alertRadiusM: v))),
                      stepper('lookahead', 'จุดที่มองล่วงหน้า', s.lookaheadPoints, 'จุด', 1, 10, 1,
                          (v) => setState(() => _s = s.copyWith(lookaheadPoints: v))),
                      stepper('group', 'ระยะรวมกลุ่ม (0 = ปิด)', s.groupRadiusM, 'ม.', 0, 30, 1,
                          (v) => setState(() => _s = s.copyWith(groupRadiusM: v))),
                      stepper('gps', 'ความแม่น GPS ที่ยอมรับ', s.gpsAcceptM, 'ม.', 5, 100, 5,
                          (v) => setState(() => _s = s.copyWith(gpsAcceptM: v))),
                      stepper('reqacc', 'ความแม่นขั้นต่ำตอนแจ้งตำแหน่ง', s.requestMinAccuracyM, 'ม.', 3, 50, 1,
                          (v) => setState(() => _s = s.copyWith(requestMinAccuracyM: v))),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('ตัวเลือกสาเหตุเก็บไม่ได้', style: AppText.headline.copyWith(color: c.textPrimary)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final r in s.failReasons)
                            InputChip(
                              key: ValueKey('reason-$r'),
                              label: Text(r, style: AppText.caption.copyWith(color: c.textPrimary)),
                              backgroundColor: c.bgSubtle,
                              side: BorderSide.none,
                              deleteIcon: Icon(Icons.close, size: 16, color: c.textSecondary),
                              deleteButtonTooltipMessage: 'ลบ',
                              onDeleted: s.failReasons.length <= 1
                                  ? null
                                  : () => setState(() => _s = s.copyWith(
                                        failReasons: [for (final x in s.failReasons) if (x != r) x],
                                      )),
                            ),
                          ActionChip(
                            key: const Key('add-reason'),
                            label: Text('+ เพิ่ม', style: AppText.caption.copyWith(color: c.accentPrimary)),
                            backgroundColor: c.tintAccent,
                            side: BorderSide.none,
                            onPressed: _addReason,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: s == null
          ? null
          : BottomActionBar(
              children: [
                AppButton(
                  key: const Key('reset-settings'),
                  label: 'คืนค่าเริ่มต้น',
                  kind: ButtonStyleKind.outline,
                  onPressed: s == AppSettings.defaults ? null : () => setState(() => _s = AppSettings.defaults),
                ),
                AppButton(
                  key: const Key('save-settings'),
                  label: 'บันทึก',
                  loading: _busy,
                  onPressed: s == _saved ? null : _save,
                ),
              ],
            ),
    );
  }
}

/// ประวัติการแก้ไขทั้งระบบ (ใครแก้อะไร เมื่อไร)
class EditLogScreen extends StatefulWidget {
  const EditLogScreen({super.key});

  @override
  State<EditLogScreen> createState() => _EditLogScreenState();
}

class _EditLogScreenState extends State<EditLogScreen> {
  List<EditLogEntry>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    AppServices.instance.admin.recentEdits().then((v) {
      if (mounted) setState(() => _items = v);
    }, onError: (_) {
      if (mounted) setState(() => _error = 'โหลดประวัติไม่ได้');
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    return Scaffold(
      appBar: const AppTopBar(title: 'ประวัติการแก้ไข', showBack: true),
      body: items == null
          ? Center(
              child: _error == null
                  ? CircularProgressIndicator(color: c.accentPrimary)
                  : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
            )
          : items.isEmpty
              ? Center(child: Text('ยังไม่มีการแก้ไข', style: AppText.body.copyWith(color: c.textSecondary)))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final x = items[i];
                    final e = x.edit;
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(14)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('${x.binCode} · ${e.actionLabel}',
                                    style: AppText.bodyStrong.copyWith(
                                      color: e.action == 'delete' ? c.statusFailed : c.textPrimary,
                                    )),
                              ),
                              Text(ThaiFormat.dateTime(e.createdAt),
                                  style: AppText.caption.copyWith(color: c.textSecondary)),
                            ],
                          ),
                          Text(
                            [x.routeCode == 'TEST' ? 'เส้นทางทดลอง' : x.routeCode, if (e.by != null) 'โดย ${e.by}']
                                .join(' · '),
                            style: AppText.caption.copyWith(color: c.textSecondary),
                          ),
                          if (e.reason != null)
                            Text('เหตุผล: ${e.reason}', style: AppText.caption.copyWith(color: c.textPrimary)),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
