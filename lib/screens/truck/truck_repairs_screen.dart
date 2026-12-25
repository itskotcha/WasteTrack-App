import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../data/complaint_repository.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';

/// M11 · งานแก้ไขปัญหา (เรื่องแจ้งที่หัวหน้างานมอบหมาย)
class TruckRepairsScreen extends StatefulWidget {
  const TruckRepairsScreen({super.key, required this.plate, required this.jobs});

  final String plate;
  final List<RepairJob> jobs;

  @override
  State<TruckRepairsScreen> createState() => _TruckRepairsScreenState();
}

class _TruckRepairsScreenState extends State<TruckRepairsScreen> {
  late List<RepairJob> _jobs = widget.jobs;

  Future<void> _reload() async {
    try {
      final j = await AppServices.instance.truck.repairJobs();
      if (mounted) setState(() => _jobs = j);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('โหลดงานไม่ได้ ตรวจสัญญาณแล้วลองใหม่')));
    }
  }

  Future<void> _report(RepairJob j) async {
    final done = await openResolve(context, j);
    if (done == true) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: const AppTopBar(title: 'งานแก้ไขปัญหา', showBack: true),
      body: RefreshIndicator(
        color: c.accentPrimary,
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            Text('รถ ${widget.plate} · ได้รับมอบหมาย ${_jobs.length} งาน',
                style: AppText.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: 12),
            if (_jobs.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Center(
                  child: Text('ไม่มีงานค้าง', style: AppText.body.copyWith(color: c.textSecondary)),
                ),
              ),
            for (final j in _jobs) ...[
              Container(
                key: ValueKey('repair-${j.caseNo}'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.bgSubtle, borderRadius: BorderRadius.circular(12)),
                          child: AppIcon('alert', size: 22, color: c.statusRequest),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(j.type.label, style: AppText.title.copyWith(color: c.textPrimary)),
                              Text(
                                [if (j.where.isNotEmpty) j.where, 'เรื่อง ${j.caseLabel}'].join(' · '),
                                style: AppText.caption.copyWith(color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (j.detail != null && j.detail!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(j.detail!, style: AppText.body.copyWith(color: c.textPrimary)),
                    ],
                    if (j.note != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(color: c.bgSubtle, borderRadius: BorderRadius.circular(10)),
                        child: Text('หัวหน้างาน: ${j.note}', style: AppText.caption.copyWith(color: c.textPrimary)),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            key: ValueKey('repair-map-${j.caseNo}'),
                            label: 'ดูบนแผนที่',
                            kind: ButtonStyleKind.secondary,
                            size: ButtonSize.medium,
                            onPressed: j.lat == null
                                ? null
                                : () => Navigator.of(context).push(MaterialPageRoute(
                                      builder: (_) => _RepairMapScreen(job: j),
                                    )),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AppButton(
                            key: ValueKey('repair-report-${j.caseNo}'),
                            label: 'รายงานผล',
                            size: ButtonSize.medium,
                            onPressed: () => _report(j),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text('งานแก้ไขปัญหาแสดงบนแผนที่ระหว่างเก็บเป็นหมุดสีม่วงด้วย',
                style: AppText.caption.copyWith(color: c.textSecondary)),
          ],
        ),
      ),
    );
  }
}

/// เปิดหน้ารายงานผล (M12) คืน true เมื่อปิดเรื่องแล้ว
Future<bool?> openResolve(BuildContext context, RepairJob j) =>
    Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => TruckResolveScreen(job: j)));

class _RepairMapScreen extends StatelessWidget {
  const _RepairMapScreen({required this.job});
  final RepairJob job;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = LatLng(job.lat!, job.lng!);
    return Scaffold(
      appBar: AppTopBar(title: '${job.type.label} ${job.caseLabel}', showBack: true),
      body: AppServices.instance.showMap
          ? FlutterMap(
              options: MapOptions(initialCenter: p, initialZoom: 18, maxZoom: 20),
              children: [
                const AppMapTiles(),
                MarkerLayer(markers: [
                  Marker(
                    point: p,
                    width: 40,
                    height: 40,
                    child: MapPinMarker(label: '!', color: c.statusRequest, size: 38),
                  ),
                ]),
                const AppMapAttribution(),
              ],
            )
          : Center(child: Text(job.where)),
    );
  }
}

/// M12 · รายงานผลการแก้ไข — ต้องมีรูปหลังแก้ไขอย่างน้อย 1 รูป
class TruckResolveScreen extends StatefulWidget {
  const TruckResolveScreen({super.key, required this.job});
  final RepairJob job;

  @override
  State<TruckResolveScreen> createState() => _TruckResolveScreenState();
}

class _TruckResolveScreenState extends State<TruckResolveScreen> {
  final _photos = <ComplaintPhoto>[];
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _take() async {
    final p = await AppServices.instance.device.pickPhoto(camera: true);
    if (p != null && mounted) setState(() => _photos.add(p));
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await AppServices.instance.truck.resolveRepair(
        widget.job.id,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        photos: _photos,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ปิดเรื่อง ${widget.job.caseLabel} แล้ว ผู้แจ้งจะเห็นว่าแก้ไขแล้ว')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('รายงานผลไม่สำเร็จ: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('ส่งไม่สำเร็จ ต้องมีสัญญาณเพื่อส่งรูป ลองใหม่อีกครั้ง')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final j = widget.job;
    return Scaffold(
      appBar: const AppTopBar(title: 'รายงานผล', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(j.type.label, style: AppText.title.copyWith(color: c.textPrimary)),
                  Text([if (j.where.isNotEmpty) j.where, 'เรื่อง ${j.caseLabel}'].join(' · '),
                      style: AppText.caption.copyWith(color: c.textSecondary)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('รูปหลังแก้ไข (ต้องมีอย่างน้อย 1 รูป)', style: AppText.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              children: [
                for (var i = 0; i < _photos.length; i++)
                  Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(_photos[i].bytes, fit: BoxFit.cover,
                            errorBuilder: (_, e, st) => Container(
                                  color: c.tintCollected,
                                  alignment: Alignment.center,
                                  child: AppIcon('check', size: 36, color: c.statusCollected),
                                )),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: IconButton.filledTonal(
                          tooltip: 'ลบรูป',
                          onPressed: () => setState(() => _photos.removeAt(i)),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                      ),
                    ],
                  ),
                InkWell(
                  key: const Key('take-photo'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: _busy ? null : _take,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.borderDefault, width: 1.5),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIcon('upload', size: 32, color: c.accentPrimary),
                        const SizedBox(height: 6),
                        Text('ถ่ายรูป', style: AppText.label.copyWith(color: c.accentPrimary)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (j.photoCount > 0) ...[
              const SizedBox(height: 10),
              Text('ผู้แจ้งแนบรูปไว้ ${j.photoCount} รูป (หัวหน้างานดูได้ในหน้ารายละเอียดเรื่อง)',
                  style: AppText.caption.copyWith(color: c.textSecondary)),
            ],
            const SizedBox(height: 20),
            Text('หมายเหตุ (ถ้ามี)', style: AppText.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: 6),
            TextField(
              key: const Key('resolve-note'),
              controller: _note,
              maxLines: 3,
              style: AppText.body.copyWith(color: c.textPrimary),
              decoration: InputDecoration(
                hintText: 'เช่น เก็บแล้ว 6 ถุง',
                hintStyle: AppText.body.copyWith(color: c.textSecondary),
                filled: true,
                fillColor: c.bgSurface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          AppButton(
            key: const Key('resolve-submit'),
            label: 'ดำเนินการแก้ไขแล้ว',
            loading: _busy,
            onPressed: _photos.isEmpty || _busy ? null : _submit,
          ),
        ],
      ),
    );
  }
}
