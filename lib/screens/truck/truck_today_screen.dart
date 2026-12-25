import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/truck_plan.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu_sheet.dart';
import '../../widgets/app_top_bar.dart';
import 'truck_day_screen.dart';
import 'truck_repairs_screen.dart';
import 'truck_round_screen.dart';
import 'truck_summary_screen.dart';

/// คำอธิบายเส้นทาง เช่น "หมู่ 1, 13, 10 · 206 จุด"
String routeSummary(TruckRoute? r) {
  if (r == null) return 'ไม่มีข้อมูลเส้นทางนี้ในเครื่อง';
  final v = r.villages;
  return '${v == null || v.isEmpty ? '' : 'หมู่ $v · '}${r.bins.length} จุด';
}

/// ชื่อเส้นทาง เช่น "วันที่ 5 · Day5"
String routeTitle(TruckBundle b, String code) {
  final r = b.route(code);
  return r == null || r.name == code ? code : '${r.name} · $code';
}

/// เริ่มหรือเก็บต่อรอบของงานนี้ (M4) ถ้ารอบจบแล้วเปิดสรุป (M10)
Future<void> startRound(BuildContext context, TruckBundle b, TruckJob job,
    {bool trial = false, DateTime? now, List<RepairJob> repairs = const []}) async {
  final s = await openRound(b, job, now ?? DateTime.now(), trial: trial);
  if (!context.mounted) return;
  final title = trial ? 'เส้นทางทดลอง' : routeTitle(b, job.route);
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => s.ended
        ? TruckSummaryScreen(bundle: b, session: s, title: title)
        : TruckRoundScreen(bundle: b, session: s, title: title, repairs: trial ? const [] : repairs),
  ));
}

/// M3 · งานวันนี้
class TruckTodayScreen extends StatefulWidget {
  const TruckTodayScreen({super.key, required this.plate, required this.bundle, this.now});

  final String plate;
  final TruckBundle bundle;

  /// สำหรับเทสต์ (ไม่ใส่ = ตอนนี้)
  final DateTime? now;

  @override
  State<TruckTodayScreen> createState() => _TruckTodayScreenState();
}

class _TruckTodayScreenState extends State<TruckTodayScreen> {
  late TruckBundle _b = widget.bundle;

  /// M11 งานแก้ไขปัญหา (โหลดเมื่อมีสัญญาณ)
  List<RepairJob> _repairs = const [];

  @override
  void initState() {
    super.initState();
    _loadRepairs();
  }

  Future<void> _loadRepairs() async {
    try {
      final r = await AppServices.instance.truck.repairJobs();
      if (mounted) setState(() => _repairs = r);
    } catch (_) {}
  }

  DateTime get _now => widget.now ?? DateTime.now();

  Future<void> _refresh() async {
    _loadRepairs();
    try {
      final b = await AppServices.instance.truck.downloadBundle();
      if (mounted) setState(() => _b = b);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('อัปเดตไม่ได้ ใช้ข้อมูลเดิมในเครื่อง')));
    }
  }

  Future<void> _start(TruckJob job, {bool trial = false}) async {
    await startRound(context, _b, job, trial: trial, now: widget.now, repairs: _repairs);
    if (mounted) setState(() {});
    _loadRepairs();
  }

  Future<void> _changeDay() async {
    final started = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(builder: (_) => TruckDayScreen(bundle: _b, now: widget.now)),
    );
    if (!mounted) return;
    setState(() {});
    if (started == TruckDayScreen.trial) {
      final t = _b.routes.where((r) => r.code.toUpperCase() == 'TEST').firstOrNull;
      if (t != null) await _start(TruckJob(route: t.code), trial: true);
      return;
    }
    final job = jobToday(_b, _now);
    if (started == true && job != null) await _start(job);
  }

  /// locked = ยังกดเริ่มไม่ได้ เพราะต้องเก็บของวันนี้ (lockedBy) ให้เสร็จก่อน
  Widget _jobCard(TruckJob job, {required bool first, required DateTime now, String? lockedBy}) {
    final c = context.colors;
    final progress = progressFor(_b, job.makeupFor ?? dateOnly(now), job.route);
    final sched = scheduledOn(_b, now);
    final String? note;
    if (job.makeupFor != null) {
      note = '${first ? 'ทำแทน' : 'ต่อด้วยรอบของ'} ${ThaiFormat.shortDay(job.makeupFor!)}'
          '${job.reason == null ? '' : ' · ${job.reason}'}';
    } else if (first && sched?.route != job.route) {
      note = 'เปลี่ยนจากตาราง${job.reason == null ? '' : ' · ${job.reason}'}';
    } else {
      note = null;
    }
    return Container(
      key: ValueKey(first ? 'job-card-0' : 'job-card-1'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!first) ...[
            Text('เก็บของวันนี้เสร็จแล้ว ต่อด้วย (ค้างจากวันหยุดราชการ)', style: AppText.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: first ? c.tintAccent : c.tintSkipped, borderRadius: BorderRadius.circular(12)),
                child: AppIcon('map', size: 24, color: first ? c.accentPrimary : c.statusSkipped),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(routeTitle(_b, job.route),
                        key: first ? const Key('today-job') : const Key('makeup-job'),
                        style: (first ? AppText.title : AppText.headline).copyWith(color: c.textPrimary)),
                    Text(
                      first
                          ? '${routeSummary(_b.route(job.route))} · เริ่ม ${_b.schedule?.startTime ?? '03:00'}'
                          : routeSummary(_b.route(job.route)),
                      style: AppText.body.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 12),
            _Notice(key: first ? const Key('makeup-note') : const Key('makeup-note-2'), text: note),
          ],
          if (progress != null) ...[
            const SizedBox(height: 14),
            _Progress(p: progress),
          ],
          const SizedBox(height: 16),
          AppButton(
            key: first ? const Key('start-round') : const Key('start-makeup'),
            label: lockedBy != null
                ? 'เริ่มได้เมื่อเก็บ $lockedBy เสร็จ'
                : progress == null
                    ? (first ? 'เริ่มงาน' : 'เริ่มเก็บ ${job.route}')
                    : progress.complete
                        ? 'เก็บครบแล้ว · เปิดดู'
                        : 'เก็บต่อ',
            kind: first ? ButtonStyleKind.primary : ButtonStyleKind.secondary,
            onPressed: lockedBy != null ? null : () => _start(job),
          ),
        ],
      ),
    );
  }

  Widget _weekCell(ScheduledDay d) {
    final c = context.colors;
    if (d.holiday) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('งดเก็บ${d.holidayName == null ? '' : ' · ${d.holidayName}'}',
              style: AppText.body.copyWith(color: c.statusSkipped)),
          if (d.deferredRoute != null)
            Text(
              '${d.deferredRoute} ไปเก็บต่อ${d.deferredTo == null ? 'วันทำงานถัดไป' : ' ${ThaiFormat.shortDay(d.deferredTo!)}'}',
              style: AppText.caption.copyWith(color: c.textSecondary),
            ),
        ],
      );
    }
    if (d.route == null) {
      return Text(d.off ? 'ไม่ออกงาน' : 'ไม่มีรอบ', style: AppText.body.copyWith(color: c.textSecondary));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(routeTitle(_b, d.route!), style: AppText.body.copyWith(color: c.textPrimary)),
        Text(routeSummary(_b.route(d.route!)), style: AppText.caption.copyWith(color: c.textSecondary)),
        if (d.makeupRoute != null)
          Text(
            '+ ${d.makeupRoute} ของ ${ThaiFormat.shortDay(d.makeupFor ?? d.day)} (วันหยุด)',
            style: AppText.caption.copyWith(color: c.statusSkipped),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = _now;
    final jobs = jobsToday(_b, now);
    final sched = scheduledOn(_b, now);
    final trial = _b.routes.where((r) => r.code.toUpperCase() == 'TEST').firstOrNull;
    // 5 วันทำงานถัดไป (ไม่แสดงวันที่ไม่ออกงาน เช่น เสาร์ อาทิตย์)
    final week = [
      for (final d in scheduleFor(_b))
        if (d.day.isAfter(dateOnly(now)) && (!d.off || d.holiday)) d,
    ].take(5).toList();

    final String idleTitle;
    final String idleSub;
    if (sched?.holiday ?? false) {
      idleTitle = 'วันนี้งดเก็บ';
      idleSub = [
        sched!.holidayName ?? 'วันหยุดราชการ',
        if (sched.deferredRoute != null)
          '${sched.deferredRoute} ไปเก็บต่อ${sched.deferredTo == null ? 'วันทำงานถัดไป' : ' ${ThaiFormat.shortDay(sched.deferredTo!)}'}',
      ].join(' · ');
    } else if (sched?.off ?? false) {
      idleTitle = 'วันนี้ไม่ออกงาน';
      idleSub = 'วัน${ThaiFormat.weekdayDate(now).split(' ').first}ไม่ใช่วันทำงาน';
    } else {
      idleTitle = 'วันนี้ไม่มีรอบ';
      idleSub = sched == null ? 'ไม่มีตารางงานของวันนี้ในเครื่อง' : 'ไม่มีงานของรถคันนี้ตามตาราง';
    }

    return Scaffold(
      appBar: AppTopBar(
        title: 'งานวันนี้',
        actions: [TopBarButton(icon: 'more', tooltip: 'เมนู', onPressed: () => showAppMenuSheet(context))],
      ),
      body: RefreshIndicator(
        color: c.accentPrimary,
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${ThaiFormat.weekdayDate(now)} · รถ ${widget.plate}',
                  key: const Key('today-caption'), style: AppText.label.copyWith(color: c.textSecondary)),
              const SizedBox(height: 12),
              if (jobs.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration:
                                BoxDecoration(color: c.tintAccent, borderRadius: BorderRadius.circular(12)),
                            child: AppIcon('calendar', size: 24, color: c.accentPrimary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(idleTitle,
                                    key: const Key('today-job'), style: AppText.title.copyWith(color: c.textPrimary)),
                                Text(idleSub, style: AppText.body.copyWith(color: c.textSecondary)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      AppButton(
                        key: const Key('choose-makeup'),
                        label: 'เลือกวันที่จะเก็บแทน',
                        kind: ButtonStyleKind.secondary,
                        onPressed: _changeDay,
                      ),
                    ],
                  ),
                )
              else ...[
                _jobCard(jobs.first, first: true, now: now),
                if (jobs.length > 1) ...[
                  const SizedBox(height: 12),
                  _jobCard(
                    jobs[1],
                    first: false,
                    now: now,
                    lockedBy: (progressFor(_b, jobs.first.makeupFor ?? dateOnly(now), jobs.first.route)?.complete ??
                            false)
                        ? null
                        : jobs.first.route,
                  ),
                ],
              ],
              const SizedBox(height: 12),
              Material(
                color: c.bgSurface,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('change-day'),
                  onTap: _changeDay,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        AppIcon('calendar', size: 20, color: c.textPrimary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('เปลี่ยนวันปฏิบัติงาน', style: AppText.body.copyWith(color: c.textPrimary)),
                              Text('กรณีวันหยุดราชการ ต้องมาทำแทนวันอื่น',
                                  style: AppText.caption.copyWith(color: c.textSecondary)),
                            ],
                          ),
                        ),
                        Text('›', style: AppText.title.copyWith(color: c.textSecondary)),
                      ],
                    ),
                  ),
                ),
              ),
              ...[
                const SizedBox(height: 12),
                Material(
                  color: _repairs.isEmpty ? c.bgSurface : c.tintAccent,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('repairs-card'),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => TruckRepairsScreen(plate: widget.plate, jobs: _repairs),
                      ));
                      _loadRepairs();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          AppIcon('alert', size: 24, color: _repairs.isEmpty ? c.textSecondary : c.statusRequest),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    _repairs.isEmpty
                                        ? 'งานแก้ไขปัญหา · ไม่มีงานค้าง'
                                        : 'งานแก้ไขปัญหา ${_repairs.length} งาน',
                                    key: const Key('repairs-title'),
                                    style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                                Text('หัวหน้างานมอบหมายจากเรื่องแจ้ง · แตะเพื่อดู',
                                    style: AppText.caption.copyWith(color: c.textSecondary)),
                              ],
                            ),
                          ),
                          Text('›',
                              style: AppText.title
                                  .copyWith(color: _repairs.isEmpty ? c.textSecondary : c.statusRequest)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text('วันทำงานถัดไป', style: AppText.headline.copyWith(color: c.textPrimary)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
                child: week.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text('ไม่มีตารางงานในเครื่อง ดึงหน้าลงเพื่ออัปเดต',
                            style: AppText.caption.copyWith(color: c.textSecondary)),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < week.length; i++)
                            Container(
                              decoration: BoxDecoration(
                                border: i == 0 ? null : Border(top: BorderSide(color: c.borderDefault)),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 56,
                                    child: Text(ThaiFormat.shortDay(week[i].day).split(' ').take(2).join(' '),
                                        style: AppText.label.copyWith(color: c.textSecondary)),
                                  ),
                                  Expanded(child: _weekCell(week[i])),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              if (trial != null) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    key: const Key('trial-route'),
                    onTap: () => _start(TruckJob(route: trial.code), trial: true),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppIcon('locate', size: 18, color: c.textSecondary),
                          const SizedBox(width: 6),
                          Text('เส้นทางทดลอง (ฝึกใช้ ไม่นับในรายงาน)',
                              style: AppText.label.copyWith(color: c.textSecondary)),
                        ],
                      ),
                    ),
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

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: c.tintSkipped, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          AppIcon('calendar', size: 18, color: c.statusSkipped),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: AppText.label.copyWith(color: c.statusSkipped))),
        ],
      ),
    );
  }
}

int _flex(int v, int total) => (v * 1000 ~/ total).clamp(1, 1000);

class _Progress extends StatelessWidget {
  const _Progress({required this.p});
  final DayProgress p;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final total = p.total == 0 ? 1 : p.total;
    final rest = (p.total - p.done).clamp(0, p.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('เก็บแล้ว', style: AppText.label.copyWith(color: c.textSecondary)),
            const Spacer(),
            Text('${p.collected} / ${p.total} จุด', key: const Key('today-progress'),
                style: AppText.label.copyWith(color: c.textPrimary)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 8,
            child: Row(
              children: [
                if (p.collected > 0) Expanded(flex: _flex(p.collected, total), child: Container(color: c.statusCollected)),
                if (p.skipped > 0) Expanded(flex: _flex(p.skipped, total), child: Container(color: c.statusSkipped)),
                if (p.failed > 0) Expanded(flex: _flex(p.failed, total), child: Container(color: c.statusFailed)),
                if (rest > 0) Expanded(flex: _flex(rest, total), child: Container(color: c.bgSubtle)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
