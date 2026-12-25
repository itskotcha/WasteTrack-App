import 'package:flutter/material.dart';

import '../../data/truck_plan.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import 'truck_today_screen.dart';

/// M13 · เลือกวันปฏิบัติงาน — วันหยุดราชการ/รถเสีย ต้องมาเก็บแทนรอบของวันอื่น
/// คืนค่า true เมื่อกด "เริ่มงาน" หรือ [TruckDayScreen.trial] เมื่อเลือกเส้นทางทดลอง
class TruckDayScreen extends StatefulWidget {
  const TruckDayScreen({super.key, required this.bundle, this.now});

  /// ค่าที่ pop คืนเมื่อเลือกเส้นทางทดลอง
  static const trial = 'trial';

  final TruckBundle bundle;
  final DateTime? now;

  @override
  State<TruckDayScreen> createState() => _TruckDayScreenState();
}

class _TruckDayScreenState extends State<TruckDayScreen> {
  late final DateTime _now = widget.now ?? DateTime.now();
  /// เส้นทางทดลอง (TEST) ต่อท้ายรายการ ถ้ามีในเครื่อง
  late final List<DayOption> _options = [
    ...dayOptions(widget.bundle, _now),
    for (final r in widget.bundle.routes)
      if (r.code.toUpperCase() == 'TEST') DayOption(kind: DayOptionKind.trial, day: dateOnly(_now), route: r.code),
  ];
  late final ScheduledDay? _today = scheduledOn(widget.bundle, _now);
  late int _selected;
  late String _reason;

  @override
  void initState() {
    super.initState();
    final chosen = ChosenJob.load(_now);
    final todayIndex = _options.indexWhere((o) => o.kind == DayOptionKind.today);
    int pick = todayIndex;
    if (chosen != null && chosen.makeupFor != null) {
      final i = _options.indexWhere((o) => o.kind != DayOptionKind.today && sameDay(o.day, chosen.makeupFor!));
      if (i >= 0) pick = i;
    } else if (chosen == null && _today?.route == null) {
      // วันนี้ไม่มีรอบ: เสนอวันที่ผ่านมาที่ยังเก็บไม่ครบก่อน
      final i = _options.indexWhere((o) => o.kind == DayOptionKind.past && !(o.progress?.complete ?? false));
      if (i >= 0) pick = i;
    }
    _selected = pick;
    _reason = chosen?.reason ?? makeupReasons.first;
  }

  DayOption get _opt => _options[_selected];

  String _title(DayOption o) {
    if (o.kind == DayOptionKind.trial) return 'เส้นทางทดลอง · ${o.route}';
    if (o.kind == DayOptionKind.today) {
      if (o.route != null) return 'ตามตารางวันนี้ · ${o.route}';
      if (_today?.holiday ?? false) return 'ตามตารางวันนี้ · งดเก็บ';
      return (_today?.off ?? false) ? 'ตามตารางวันนี้ · ไม่ออกงาน' : 'ตามตารางวันนี้ · ไม่มีรอบ';
    }
    final r = widget.bundle.route(o.route!);
    final name = r == null || r.name == o.route ? '' : ' · ${r.name}';
    return '${ThaiFormat.shortDay(o.day)}$name · ${o.route}';
  }

  (String, bool) _subtitle(DayOption o) {
    switch (o.kind) {
      case DayOptionKind.trial:
        return ('ฝึกใช้ ไม่นับในรายงาน · ${widget.bundle.route(o.route!)?.bins.length ?? 0} จุด', false);
      case DayOptionKind.today:
        return o.route == null ? ('ไม่ออกงาน', false) : (routeSummary(widget.bundle.route(o.route!)), false);
      case DayOptionKind.ahead:
        return ('ล่วงหน้า (ตามตาราง)', false);
      case DayOptionKind.past:
        final p = o.progress;
        if (p == null) {
          if (!o.holiday) return ('ยังไม่ได้เก็บ', true);
          final to = o.deferredTo;
          final planned = to != null && !to.isBefore(dateOnly(_now))
              ? ' · ตามตารางเก็บต่อ ${sameDay(to, _now) ? 'วันนี้' : ThaiFormat.shortDay(to)}'
              : '';
          return ('วันหยุดราชการ · ยังไม่ได้เก็บ$planned', true);
        }
        final made = p.makeupOn == null ? '' : ' · เก็บแทนเมื่อ ${ThaiFormat.shortDay(p.makeupOn!)}';
        return p.complete
            ? ('เก็บแล้ว ${p.collected}/${p.total}$made', false)
            : ('เก็บแล้ว ${p.collected}/${p.total} · ยังไม่ครบ$made', true);
    }
  }

  Future<void> _confirm() async {
    final o = _opt;
    if (o.kind == DayOptionKind.trial) {
      // ไม่เปลี่ยนงานของวันนี้ แค่เปิดรอบทดลอง
      Navigator.of(context).pop(TruckDayScreen.trial);
      return;
    }
    if (o.kind == DayOptionKind.today) {
      await ChosenJob.save(_now, null);
    } else {
      await ChosenJob.save(_now, TruckJob(route: o.route!, makeupFor: o.day, reason: _reason));
    }
    if (mounted) Navigator.of(context).pop(o.route != null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final todayRoute = _today?.route;
    final banner = todayRoute == null
        ? 'วันนี้ ${ThaiFormat.shortDay(_now)} ${(_today?.off ?? false) ? 'ไม่ใช่วันทำงาน' : 'ไม่มีรอบตามตาราง'}'
            '${(_today?.holiday ?? false) && _today?.holidayName != null ? ' (${_today!.holidayName})' : ''}'
            ' เลือกได้ว่าจะเก็บแทนวันไหน'
        : 'วันนี้ตามตารางเก็บ $todayRoute ถ้าต้องเก็บแทนรอบของวันอื่น เลือกด้านล่าง';
    final o = _opt;
    return Scaffold(
      appBar: const AppTopBar(title: 'เลือกวันปฏิบัติงาน', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: todayRoute == null ? c.tintSkipped : c.tintAccent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  AppIcon('calendar', size: 20, color: todayRoute == null ? c.statusSkipped : c.accentPrimary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(banner,
                        key: const Key('day-banner'),
                        style: AppText.label.copyWith(color: todayRoute == null ? c.statusSkipped : c.accentPrimary)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('เก็บแทนรอบของวัน', style: AppText.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  for (var i = 0; i < _options.length; i++)
                    InkWell(
                      key: ValueKey('day-option-$i'),
                      onTap: () => setState(() => _selected = i),
                      child: Container(
                        decoration: BoxDecoration(
                          border: i == 0 ? null : Border(top: BorderSide(color: c.borderDefault)),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i == _selected ? c.accentPrimary : null,
                                border: Border.all(
                                    color: i == _selected ? c.accentPrimary : c.borderDefault, width: 2),
                              ),
                              child: i == _selected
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
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_title(_options[i]), style: AppText.body.copyWith(color: c.textPrimary)),
                                  Builder(builder: (_) {
                                    final (t, warn) = _subtitle(_options[i]);
                                    return Text(t,
                                        style: AppText.caption
                                            .copyWith(color: warn ? c.statusSkipped : c.textSecondary));
                                  }),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (o.kind != DayOptionKind.today && o.kind != DayOptionKind.trial) ...[
              const SizedBox(height: 20),
              Text('เหตุผล', style: AppText.label.copyWith(color: c.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in makeupReasons)
                    ChoiceChip(
                      key: ValueKey('reason-$r'),
                      label: Text(r),
                      selected: r == _reason,
                      showCheckmark: false,
                      labelStyle: AppText.label.copyWith(color: r == _reason ? c.accentPrimary : c.textPrimary),
                      selectedColor: c.tintAccent,
                      backgroundColor: c.bgSurface,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      onSelected: (_) => setState(() => _reason = r),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'หัวหน้างานจะเห็นในรายงานว่ารอบนี้ทำแทนวันไหน และตารางวันอื่นไม่เปลี่ยน',
                style: AppText.caption.copyWith(color: c.textSecondary),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          AppButton(
            key: const Key('day-confirm'),
            label: o.kind == DayOptionKind.trial
                ? 'เริ่มเส้นทางทดลอง'
                : o.route == null
                    ? 'ไม่ออกงานวันนี้'
                    : 'เริ่มงาน ${o.route}',
            kind: o.route == null ? ButtonStyleKind.secondary : ButtonStyleKind.primary,
            onPressed: _confirm,
          ),
        ],
      ),
    );
  }
}
