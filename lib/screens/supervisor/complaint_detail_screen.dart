import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../app.dart';
import '../../data/complaint_admin_repository.dart';
import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';
import 'complaints_tab.dart';

/// S17 · รายละเอียดเรื่อง และมอบหมายงานแก้ไข
class ComplaintDetailScreen extends StatefulWidget {
  const ComplaintDetailScreen({super.key, required this.record});

  final ComplaintRecord record;

  @override
  State<ComplaintDetailScreen> createState() => _ComplaintDetailScreenState();
}

class _ComplaintDetailScreenState extends State<ComplaintDetailScreen> {
  final _note = TextEditingController();
  List<CollectionDay> _routes = const [];
  Map<String, String> _photoUrls = const {};
  String? _route;
  bool _busy = false;

  ComplaintRecord get r => widget.record;
  bool get _closed => r.status == ComplaintStatus.resolved;

  @override
  void initState() {
    super.initState();
    _note.text = r.assignNote ?? '';
    _route = r.assignedRoute;
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// เส้นทางที่ผ่านหมู่ของเรื่องนี้ หรือเส้นทางที่ผู้แจ้งดูอยู่ตอนแจ้ง
  bool _recommended(CollectionDay d) {
    final moo = r.villageNo;
    if (moo != null && (d.villages ?? '').split(',').map((s) => s.trim()).contains(moo)) return true;
    return d.code == r.routeCode;
  }

  Future<void> _load() async {
    final s = AppServices.instance;
    try {
      final routes = List.of(await s.citizen.days());
      routes.sort((a, b) => (_recommended(b) ? 1 : 0) - (_recommended(a) ? 1 : 0));
      if (!mounted) return;
      setState(() {
        _routes = routes;
        _route ??= routes.where(_recommended).map((d) => d.code).firstOrNull;
      });
    } catch (_) {}
    try {
      final urls = await s.complaintAdmin.photoUrls([...r.photos, ...r.resolutionPhotos]);
      if (mounted) setState(() => _photoUrls = urls);
    } catch (_) {}
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _assign() async {
    final route = _route;
    if (route == null) return _snack('เลือกเส้นทางที่จะมอบหมายก่อน');
    setState(() => _busy = true);
    try {
      await AppServices.instance.complaintAdmin.assign(r.id, route, _note.text.trim());
      if (!mounted) return;
      _snack('มอบหมายเรื่อง ${r.caseLabel} ให้เส้นทาง $route แล้ว');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _snack('มอบหมายไม่สำเร็จ ลองใหม่อีกครั้ง');
      }
    }
  }

  Future<void> _resolve() async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _ResolveDialog(caseLabel: r.caseLabel),
    );
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppServices.instance.complaintAdmin.resolve(r.id, note);
      if (!mounted) return;
      _snack('ปิดเรื่อง ${r.caseLabel} แล้ว');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _snack('ปิดเรื่องไม่สำเร็จ ลองใหม่อีกครั้ง');
      }
    }
  }

  void _viewPhoto(String url) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppTopBar(title: 'รูปจากผู้แจ้ง ${r.caseLabel}', showBack: true),
        body: Center(child: InteractiveViewer(child: Image.network(url))),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final when = ThaiFormat.isToday(r.createdAt)
        ? ThaiFormat.time(r.createdAt)
        : ThaiFormat.dateTime(r.createdAt);
    return Scaffold(
      appBar: AppTopBar(title: 'เรื่อง ${r.caseLabel}', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Photos(paths: r.photos, urls: _photoUrls, onTap: _viewPhoto),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(r.type.label, style: AppText.headline.copyWith(color: c.textPrimary)),
              ),
              ComplaintStatusPill(status: r.status),
            ],
          ),
          if (r.detail != null) ...[
            const SizedBox(height: 8),
            Text('"${r.detail}"', style: AppText.body.copyWith(color: c.textPrimary)),
          ],
          const SizedBox(height: 10),
          if (r.position != null) _MiniMap(record: r),
          const SizedBox(height: 6),
          Text(
            [r.locationLabel, if (r.place != null && r.siteAddress != null) r.place!, 'แจ้งโดย${r.channelLabel} $when']
                .join(' · '),
            style: AppText.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          _InfoCard(title: 'ผู้แจ้ง', rows: [
            ('ชื่อ-นามสกุล', r.reporter ?? '-'),
            ('เบอร์โทรศัพท์', r.phone ?? '-'),
            if (r.lineId != null) ('ID Line', r.lineId!),
            if (r.email != null) ('Email', r.email!),
            ('ที่อยู่', r.address ?? '-'),
            ('เลขบัตรประชาชน', r.maskedCitizenId),
          ]),
          const SizedBox(height: 12),
          _InfoCard(title: 'สถานที่จัดเก็บขยะ', rows: [
            ('ขอใช้บริการ', r.wantsService ? 'ขอใช้บริการจัดเก็บขยะ (ชำระค่าธรรมเนียม)' : '-'),
            ('หมู่บ้าน', [if (r.villageName != null) r.villageName!, if (r.villageNo != null) 'หมู่ที่ ${r.villageNo}'].join(' ').ifEmpty('-')),
            ('จุดสังเกต', r.siteAddress ?? '-'),
          ]),
          const SizedBox(height: 12),
          if (_closed) ...[
            _InfoCard(title: 'แก้ไขแล้ว', rows: [
              if (r.assignedRoute != null) ('มอบหมายให้', 'เส้นทาง ${r.assignedRoute}'),
              if (r.resolvedAt != null) ('ปิดเรื่องเมื่อ', ThaiFormat.dateTime(r.resolvedAt!)),
              ('บันทึก', r.resolutionNote ?? '-'),
            ]),
            if (r.resolutionPhotos.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('รูปหลังแก้ไข', style: AppText.label.copyWith(color: c.textSecondary)),
              const SizedBox(height: 6),
              _Photos(paths: r.resolutionPhotos, urls: _photoUrls, onTap: _viewPhoto),
            ],
          ] else ...[
            _AssignCard(
              routes: _routes,
              selected: _route,
              recommended: _recommended,
              onSelect: (code) => setState(() => _route = code),
            ),
            const SizedBox(height: 12),
            Text('หมายเหตุถึงพนักงาน', style: AppText.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: 6),
            TextField(
              key: const Key('assign-note'),
              controller: _note,
              minLines: 1,
              maxLines: 3,
              style: AppText.body.copyWith(color: c.textPrimary),
              cursorColor: c.accentPrimary,
              decoration: InputDecoration(
                hintText: 'เช่น เก็บกองหน้าวัดแล้วถ่ายรูปยืนยัน',
                hintStyle: AppText.body.copyWith(color: c.textSecondary),
                filled: true,
                fillColor: c.bgSurface,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: c.borderDefault),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: c.accentPrimary, width: 2),
                ),
              ),
            ),
          ],
        ],
        ),
      ),
      bottomNavigationBar: _closed
          ? null
          : BottomActionBar(
              children: [
                AppButton(
                  key: const Key('resolve-button'),
                  label: 'ปิดเรื่อง',
                  kind: ButtonStyleKind.outline,
                  onPressed: _busy ? null : _resolve,
                ),
                AppButton(
                  key: const Key('assign-button'),
                  label: r.status == ComplaintStatus.assigned ? 'บันทึก' : 'มอบหมายงาน',
                  loading: _busy,
                  onPressed: _assign,
                ),
              ],
            ),
    );
  }
}

/// ยืนยันปิดเรื่อง คืนค่าบันทึกการแก้ไข ('' ถ้าไม่ได้กรอก) หรือ null ถ้ายกเลิก
class _ResolveDialog extends StatefulWidget {
  const _ResolveDialog({required this.caseLabel});

  final String caseLabel;

  @override
  State<_ResolveDialog> createState() => _ResolveDialogState();
}

class _ResolveDialogState extends State<_ResolveDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      backgroundColor: c.bgSurface,
      title: Text('ปิดเรื่อง ${widget.caseLabel}?', style: AppText.headline.copyWith(color: c.textPrimary)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'เรื่องจะย้ายไป "แก้ไขแล้ว" และแก้ไขต่อไม่ได้',
            style: AppText.body.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('resolve-note'),
            controller: _note,
            minLines: 2,
            maxLines: 3,
            style: AppText.body.copyWith(color: c.textPrimary),
            decoration: const InputDecoration(
              hintText: 'บันทึกการแก้ไข (ไม่บังคับ) เช่น เก็บแล้ว 9:30',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('ยกเลิก')),
        FilledButton(
          key: const Key('resolve-confirm'),
          style: FilledButton.styleFrom(backgroundColor: c.accentPrimary),
          onPressed: () => Navigator.of(context).pop(_note.text.trim()),
          child: const Text('ปิดเรื่อง'),
        ),
      ],
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class _Photos extends StatelessWidget {
  const _Photos({required this.paths, required this.urls, required this.onTap});

  final List<String> paths;
  final Map<String, String> urls;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (paths.isEmpty) {
      return Container(
        height: 80,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.bgSubtle, borderRadius: BorderRadius.circular(12)),
        child: Text('ผู้แจ้งไม่ได้แนบรูป', style: AppText.caption.copyWith(color: c.textSecondary)),
      );
    }
    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: paths.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final url = urls[paths[i]];
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: paths.length == 1 ? MediaQuery.sizeOf(context).width - 48 : 180,
              color: c.bgSubtle,
              alignment: Alignment.center,
              child: url == null
                  ? AppIcon('alert', size: 28, color: c.textSecondary)
                  : GestureDetector(
                      onTap: () => onTap(url),
                      child: Image.network(
                        url,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        errorBuilder: (_, __, ___) => AppIcon('alert', size: 28, color: c.textSecondary),
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _MiniMap extends StatelessWidget {
  const _MiniMap({required this.record});

  final ComplaintRecord record;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = record.position!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 110,
        child: !AppServices.instance.showMap
            ? Container(color: c.bgSubtle)
            : IgnorePointer(
                child: FlutterMap(
                  options: MapOptions(initialCenter: p, initialZoom: 16),
                  children: [
                    const AppMapTiles(),
                    MarkerLayer(markers: [
                      Marker(
                        point: p,
                        width: 32,
                        height: 32,
                        alignment: Alignment.topCenter,
                        child: AppIcon('pin', size: 32, color: c.statusRequest),
                      ),
                    ]),
                  ],
                ),
              ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.rows});

  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppText.headline.copyWith(color: c.textPrimary)),
          const SizedBox(height: 6),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 112,
                    child: Text(label, style: AppText.label.copyWith(color: c.textSecondary)),
                  ),
                  Expanded(child: Text(value, style: AppText.body.copyWith(color: c.textPrimary))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _AssignCard extends StatelessWidget {
  const _AssignCard({
    required this.routes,
    required this.selected,
    required this.recommended,
    required this.onSelect,
  });

  final List<CollectionDay> routes;
  final String? selected;
  final bool Function(CollectionDay) recommended;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('มอบหมายให้', style: AppText.headline.copyWith(color: c.textPrimary)),
          const SizedBox(height: 4),
          if (routes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('กำลังโหลดเส้นทาง…', style: AppText.caption.copyWith(color: c.textSecondary)),
            ),
          for (var i = 0; i < routes.length; i++)
            _RouteOption(
              day: routes[i],
              selected: routes[i].code == selected,
              recommended: recommended(routes[i]),
              divider: i > 0,
              onTap: () => onSelect(routes[i].code),
            ),
        ],
      ),
    );
  }
}

class _RouteOption extends StatelessWidget {
  const _RouteOption({
    required this.day,
    required this.selected,
    required this.recommended,
    required this.divider,
    required this.onTap,
  });

  final CollectionDay day;
  final bool selected;
  final bool recommended;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: selected ? c.tintAccent : Colors.transparent,
      child: InkWell(
        key: ValueKey('route-${day.code}'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            border: divider && !selected ? Border(top: BorderSide(color: c.borderDefault)) : null,
          ),
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? c.accentPrimary : null,
                  border: Border.all(color: selected ? c.accentPrimary : c.borderDefault, width: 2),
                ),
                child: selected ? Icon(Icons.check, size: 12, color: c.textOnAccent) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'รถเส้นทาง${day.name} (${day.code})',
                      style: AppText.bodyStrong.copyWith(color: c.textPrimary),
                    ),
                    Text(
                      [
                        if (day.villagesLabel.isNotEmpty) 'ผ่าน${day.villagesLabel}',
                        if (recommended) 'แนะนำ: ผ่านจุดที่แจ้ง',
                      ].join(' · '),
                      style: AppText.caption.copyWith(
                        color: recommended ? c.accentPrimary : c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
