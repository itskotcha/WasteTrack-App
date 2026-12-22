import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/complaint_admin_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_icon.dart';
import 'complaint_detail_screen.dart';

/// S16 · เรื่องแจ้ง: แจ้งปัญหาขยะ / แก้ตำแหน่งหมุด
class ComplaintsTab extends StatefulWidget {
  const ComplaintsTab({super.key, this.pendingRequests = 0, this.onChanged});

  /// จำนวนคำขอแก้ตำแหน่งหมุดที่รออนุมัติ (จากหน้าภาพรวม)
  final int pendingRequests;

  /// มีการมอบหมาย / ปิดเรื่อง (ให้หน้าหลักอัปเดตป้ายจำนวน)
  final VoidCallback? onChanged;

  @override
  State<ComplaintsTab> createState() => ComplaintsTabState();
}

class ComplaintsTabState extends State<ComplaintsTab> {
  List<ComplaintRecord>? _items;
  Map<String, String> _thumbs = const {};
  String? _error;
  int _segment = 0;
  ComplaintStatus? _filter; // null = ทั้งหมด

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final repo = AppServices.instance.complaintAdmin;
    try {
      final items = await repo.list();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
      final first = [for (final i in items) if (i.photos.isNotEmpty) i.photos.first];
      final urls = await repo.photoUrls(first);
      if (mounted) setState(() => _thumbs = urls);
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      setState(() => _error = s.contains('SocketException') || s.contains('host lookup')
          ? 'ไม่มีสัญญาณอินเทอร์เน็ต'
          : 'โหลดเรื่องแจ้งไม่ได้');
    }
  }

  Future<void> _open(ComplaintRecord r) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ComplaintDetailScreen(record: r)),
    );
    if (changed == true) {
      await refresh();
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    int count(ComplaintStatus? s) => items == null ? 0 : items.where((i) => s == null || i.status == s).length;
    final shown = items?.where((i) => _filter == null || i.status == _filter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: _Segmented(
            index: _segment,
            labels: ['แจ้งปัญหาขยะ ${count(null)}', 'แก้ตำแหน่งหมุด ${widget.pendingRequests}'],
            onChanged: (i) => setState(() => _segment = i),
          ),
        ),
        if (_segment == 1)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'คำขอแก้ตำแหน่งหมุดจากมือถือประจำรถ (S4–S5) จะเพิ่มในขั้นถัดไป',
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: c.textSecondary),
                ),
              ),
            ),
          )
        else ...[
          SizedBox(
            height: 60,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
              children: [
                for (final s in [ComplaintStatus.newCase, ComplaintStatus.assigned, ComplaintStatus.resolved, null])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _FilterChip(
                      key: ValueKey('filter-${s?.value ?? 'all'}'),
                      label: '${s?.label ?? 'ทั้งหมด'} ${count(s)}',
                      selected: _filter == s,
                      onTap: () => setState(() => _filter = s),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: c.accentPrimary,
              onRefresh: refresh,
              child: shown == null
                  ? ListView(children: [
                      const SizedBox(height: 80),
                      Center(
                        child: _error == null
                            ? CircularProgressIndicator(color: c.accentPrimary)
                            : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
                      ),
                    ])
                  : shown.isEmpty
                      ? ListView(children: [
                          const SizedBox(height: 80),
                          Center(
                            child: Text(
                              _filter == null ? 'ยังไม่มีเรื่องแจ้ง' : 'ไม่มีเรื่อง "${_filter!.label}"',
                              style: AppText.body.copyWith(color: c.textSecondary),
                            ),
                          ),
                        ])
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                          itemCount: shown.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (_, i) => _ComplaintCard(
                            record: shown[i],
                            thumb: shown[i].photos.isEmpty ? null : _thumbs[shown[i].photos.first],
                            onTap: () => _open(shown[i]),
                          ),
                        ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.index, required this.labels, required this.onChanged});

  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Material(
                color: i == index ? c.bgSurfaceRaised : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  key: ValueKey('segment-$i'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => onChanged(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                    child: Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      style: AppText.label.copyWith(color: i == index ? c.textPrimary : c.textSecondary),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: selected ? c.tintAccent : c.bgSurface,
      shape: StadiumBorder(side: BorderSide(color: selected ? c.accentPrimary : c.borderDefault)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: AppText.label.copyWith(color: selected ? c.accentPrimary : c.textPrimary),
          ),
        ),
      ),
    );
  }
}

/// ป้ายสถานะเรื่อง (ใหม่ / มอบหมายแล้ว / แก้ไขแล้ว)
class ComplaintStatusPill extends StatelessWidget {
  const ComplaintStatusPill({super.key, required this.status});

  final ComplaintStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (fg, bg) = switch (status) {
      ComplaintStatus.newCase => (c.statusRequest, c.tintAccent),
      ComplaintStatus.assigned => (c.statusSkipped, c.tintSkipped),
      ComplaintStatus.resolved => (c.statusCollected, c.tintCollected),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(status.label, style: AppText.caption.copyWith(color: fg)),
        ],
      ),
    );
  }
}

class _ComplaintCard extends StatelessWidget {
  const _ComplaintCard({required this.record, required this.thumb, required this.onTap});

  final ComplaintRecord record;
  final String? thumb;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = record;
    final when = ThaiFormat.isToday(r.createdAt)
        ? 'วันนี้ ${ThaiFormat.time(r.createdAt)}'
        : ThaiFormat.dateTime(r.createdAt);
    return Material(
      color: c.bgSurface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('complaint-${r.caseNo}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 56,
                  height: 56,
                  color: c.bgSubtle,
                  alignment: Alignment.center,
                  child: thumb == null
                      ? AppIcon('alert', size: 20, color: c.textSecondary)
                      : Image.network(
                          thumb!,
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => AppIcon('alert', size: 20, color: c.textSecondary),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.type.label,
                            style: AppText.bodyStrong.copyWith(color: c.textPrimary),
                          ),
                        ),
                        Text(r.caseLabel, style: AppText.caption.copyWith(color: c.textSecondary)),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      r.locationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption.copyWith(color: c.textSecondary),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${r.channelLabel} · $when',
                            style: AppText.caption.copyWith(color: c.textSecondary),
                          ),
                        ),
                        ComplaintStatusPill(status: r.status),
                      ],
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
