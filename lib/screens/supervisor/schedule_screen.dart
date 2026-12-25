import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/admin_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/app_top_bar.dart';

/// S10 · ตารางงาน: รถคันไหนเก็บเส้นทางไหน วันไหน (รายสัปดาห์ เริ่มวันจันทร์)
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, this.today});

  /// สำหรับเทสต์ (ไม่ใส่ = วันนี้)
  final DateTime? today;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  static const _wd = ['จ.', 'อ.', 'พ.', 'พฤ.', 'ศ.', 'ส.', 'อา.'];

  late final DateTime _today;
  late DateTime _monday;
  Schedule? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    final t = widget.today ?? DateTime.now();
    _today = DateTime(t.year, t.month, t.day);
    _monday = _today.subtract(Duration(days: _today.weekday - 1));
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await AppServices.instance.admin.schedule(_monday, _monday.add(const Duration(days: 6)));
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'โหลดตารางงานไม่ได้');
    }
  }

  void _week(int delta) {
    setState(() {
      _monday = _monday.add(Duration(days: 7 * delta));
      _data = null;
    });
    _load();
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _run(Future<void> Function() f, String fail) async {
    try {
      await f();
      await _load();
    } catch (_) {
      _snack(fail);
    }
  }

  Future<String?> _askName() => showDialog<String>(context: context, builder: (_) => const _HolidayDialog());

  Future<void> _tapDay(ScheduleDay d) async {
    if (d.off && !d.holiday) {
      _snack('${_label(d.day)} ไม่ใช่วันทำงาน ไม่ต้องตั้งงดเก็บ');
      return;
    }
    if (d.holiday) {
      final ok = await showAppSheet<bool>(
        context,
        title: '${_label(d.day)} · ${d.holidayName ?? 'งดเก็บ'}',
        children: (ctx) => [
          SheetRow(
            key: const Key('unset-holiday'),
            divider: false,
            title: 'ยกเลิกงดเก็บ',
            subtitle: 'กลับมาเก็บตามตาราง และไม่ต้องเก็บรอบนี้ต่อในวันถัดไป',
            onTap: () => Navigator.of(ctx).pop(true),
          ),
        ],
      );
      if (ok == true) await _run(() => AppServices.instance.admin.setHoliday(d.day, on: false), 'บันทึกไม่สำเร็จ');
      return;
    }
    final name = await _askName();
    if (name == null) return;
    await _run(() => AppServices.instance.admin.setHoliday(d.day, name: name, on: true), 'บันทึกไม่สำเร็จ');
  }

  Future<void> _tapJob(ScheduleDay d, ScheduleJob j) async {
    final routes = _data?.routes ?? const <String>[];
    final c = context.colors;
    final v = await showAppSheet<String>(
      context,
      title: '${_label(d.day)} · ${j.plate ?? 'ทุกรถ'}',
      children: (ctx) => [
        for (var i = 0; i < routes.length; i++)
          SheetRow(
            key: ValueKey('pick-${routes[i]}'),
            divider: i > 0,
            title: routes[i],
            titleColor: routes[i] == j.route ? c.accentPrimary : null,
            subtitle: routes[i] == j.route ? 'ตอนนี้' : null,
            onTap: () => Navigator.of(ctx).pop(routes[i]),
          ),
        if (j.override)
          SheetRow(
            key: const Key('pick-reset'),
            title: 'ใช้ตามรอบประจำ',
            onTap: () => Navigator.of(ctx).pop(''),
          ),
      ],
    );
    if (v == null || (v == j.route && !j.override)) return;
    await _run(
      () => AppServices.instance.admin.setOverride(d.day, j.vehicleKey, v.isEmpty ? null : v),
      'บันทึกไม่สำเร็จ',
    );
  }

  Future<void> _editRotation() async {
    final d = _data;
    if (d == null) return;
    final anchor = await showDatePicker(
      context: context,
      helpText: 'วันที่เริ่มนับ ${d.routes.isEmpty ? 'Day1' : d.routes.first}',
      initialDate: d.anchor,
      firstDate: DateTime(2026, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (anchor == null || !mounted) return;
    final parts = d.startTime.split(':');
    final time = await showTimePicker(
      context: context,
      helpText: 'เวลาเริ่มเก็บ',
      initialTime: TimeOfDay(hour: int.tryParse(parts.first) ?? 3, minute: int.tryParse(parts.last) ?? 0),
    );
    if (time == null || !mounted) return;
    final hhmm = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    await _run(
      () => AppServices.instance.admin.saveScheduleConfig(anchor: anchor, startTime: hhmm),
      'บันทึกรอบประจำไม่สำเร็จ',
    );
  }

  Future<void> _toggleWorkday(int w) async {
    final d = _data;
    if (d == null) return;
    final next = {...d.workWeekdays};
    if (!next.remove(w)) next.add(w);
    if (next.isEmpty) {
      _snack('ต้องมีวันทำงานอย่างน้อย 1 วัน');
      return;
    }
    await _run(
      () => AppServices.instance.admin.saveScheduleConfig(
        anchor: d.anchor,
        startTime: d.startTime,
        workWeekdays: next.toList()..sort(),
      ),
      'บันทึกวันทำงานไม่สำเร็จ',
    );
  }

  Future<void> _addHoliday() async {
    final day = await showDatePicker(
      context: context,
      helpText: 'เลือกวันที่งดเก็บ',
      initialDate: _today,
      firstDate: _today.subtract(const Duration(days: 30)),
      lastDate: DateTime(_today.year + 1, 12, 31),
    );
    if (day == null || !mounted) return;
    final name = await _askName();
    if (name == null) return;
    await _run(() => AppServices.instance.admin.setHoliday(day, name: name, on: true), 'บันทึกไม่สำเร็จ');
  }

  String _label(DateTime d) => '${_wd[d.weekday - 1]} ${d.day}';

  String get _weekLabel {
    final end = _monday.add(const Duration(days: 6));
    return _monday.month == end.month
        ? '${_monday.day}–${ThaiFormat.date(end)}'
        : '${ThaiFormat.date(_monday)} – ${ThaiFormat.date(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = _data;
    return Scaffold(
      appBar: const AppTopBar(title: 'ตารางงาน', showBack: true),
      body: RefreshIndicator(
        color: c.accentPrimary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            Row(
              children: [
                IconButton(
                  key: const Key('prev-week'),
                  tooltip: 'สัปดาห์ก่อน',
                  onPressed: () => _week(-1),
                  icon: AppIcon('arrow_left', size: 20, color: c.textPrimary),
                ),
                Expanded(
                  child: Text(_weekLabel,
                      textAlign: TextAlign.center, style: AppText.headline.copyWith(color: c.textPrimary)),
                ),
                IconButton(
                  key: const Key('next-week'),
                  tooltip: 'สัปดาห์ถัดไป',
                  onPressed: () => _week(1),
                  icon: Transform.rotate(
                    angle: 3.14159265,
                    child: AppIcon('arrow_left', size: 20, color: c.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (d == null)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(
                  child: _error == null
                      ? CircularProgressIndicator(color: c.accentPrimary)
                      : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
                ),
              )
            else ...[
              Container(
                decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final day in d.days) _dayRow(day),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text('แตะวันที่เพื่อตั้งวันหยุดราชการ · แตะเส้นทางเพื่อเปลี่ยนเฉพาะวันนั้น',
                  style: AppText.caption.copyWith(color: c.textSecondary)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('รอบประจำ', style: AppText.headline.copyWith(color: c.textPrimary)),
                    const SizedBox(height: 4),
                    Text(
                      'วน ${d.routes.isEmpty ? '-' : '${d.routes.first} → ${d.routes.last}'} ตามวันทำงาน · '
                      '${d.routes.isEmpty ? '' : d.routes.first} เริ่มนับ ${ThaiFormat.shortDay(d.anchor)} ${d.anchor.year + 543} · '
                      'เริ่ม ${d.startTime}\n'
                      'วันหยุดราชการ: เส้นทางวันอื่นไม่เลื่อน วันทำงานถัดไปเก็บของวันตัวเองก่อน แล้วเก็บของวันหยุดต่อ (วันละ 1 รอบ)',
                      key: const Key('rotation-text'),
                      style: AppText.caption.copyWith(color: c.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    Text('วันทำงาน', style: AppText.label.copyWith(color: c.textSecondary)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var w = 1; w <= 7; w++)
                          FilterChip(
                            key: ValueKey('workday-$w'),
                            label: Text(_wd[w - 1]),
                            selected: d.workWeekdays.contains(w),
                            showCheckmark: false,
                            labelStyle: AppText.label.copyWith(
                                color: d.workWeekdays.contains(w) ? c.accentPrimary : c.textSecondary),
                            selectedColor: c.tintAccent,
                            backgroundColor: c.bgSubtle,
                            side: BorderSide.none,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                            onSelected: (_) => _toggleWorkday(w),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            key: const Key('edit-rotation'),
                            label: 'แก้รอบประจำ',
                            kind: ButtonStyleKind.secondary,
                            size: ButtonSize.medium,
                            onPressed: _editRotation,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AppButton(
                            key: const Key('add-holiday'),
                            label: 'งดเก็บวันหยุด',
                            kind: ButtonStyleKind.outline,
                            size: ButtonSize.medium,
                            onPressed: _addHoliday,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dayRow(ScheduleDay d) {
    final c = context.colors;
    final isToday = d.day == _today;
    return Container(
      key: ValueKey('day-${d.day.day}'),
      color: isToday ? c.tintAccent : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          InkWell(
            key: ValueKey('day-label-${d.day.day}'),
            onTap: () => _tapDay(d),
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 52,
              height: 40,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(_label(d.day),
                    style: AppText.label.copyWith(color: isToday ? c.accentPrimary : c.textSecondary)),
              ),
            ),
          ),
          Expanded(
            child: d.off && !d.holiday
                ? Text('ไม่ออกงาน', style: AppText.body.copyWith(color: c.textSecondary))
                : d.holiday
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'งดเก็บ${d.holidayName == null ? '' : ' · ${d.holidayName}'}',
                        style: AppText.body.copyWith(color: c.statusSkipped),
                      ),
                      for (final x in d.deferred)
                        Text(
                          '${x.route} ไปเก็บต่อ${x.toDay == null ? 'วันทำงานถัดไป' : ' ${ThaiFormat.shortDay(x.toDay!)}'}',
                          key: ValueKey('deferred-${d.day.day}'),
                          style: AppText.caption.copyWith(color: c.textSecondary),
                        ),
                    ],
                  )
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final j in d.jobs)
                        InkWell(
                          key: ValueKey('job-${d.day.day}-${j.plate ?? 'all'}'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _tapJob(d, j),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: j.override ? c.statusSkipped : c.borderDefault),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(j.plate ?? 'ทุกรถ', style: AppText.caption.copyWith(color: c.textSecondary)),
                                Text(j.route, style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                                if (j.makeupRoute != null)
                                  Text(
                                    '+ ${j.makeupRoute}${j.makeupFor == null ? '' : ' (ของ ${ThaiFormat.shortDay(j.makeupFor!).split(' ').take(2).join(' ')})'}',
                                    key: ValueKey('makeup-${d.day.day}'),
                                    style: AppText.caption.copyWith(color: c.statusSkipped),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _HolidayDialog extends StatefulWidget {
  const _HolidayDialog();

  @override
  State<_HolidayDialog> createState() => _HolidayDialogState();
}

class _HolidayDialogState extends State<_HolidayDialog> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('งดเก็บวันนี้'),
        content: TextField(
          key: const Key('holiday-name'),
          controller: _ctl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'ชื่อวันหยุด เช่น วันพ่อแห่งชาติ (ไม่บังคับ)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('ยกเลิก')),
          TextButton(
            key: const Key('holiday-ok'),
            onPressed: () => Navigator.of(context).pop(_ctl.text.trim()),
            child: const Text('งดเก็บ'),
          ),
        ],
      );
}
