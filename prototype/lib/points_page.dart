import 'package:flutter/material.dart';

import 'models.dart';

/// รายการจุด: ลากเพื่อแก้ลำดับ (บทบาทหัวหน้าฝ่าย) และแตะเพื่อเปลี่ยนสถานะเอง
class PointsPage extends StatefulWidget {
  final List<BinPoint> points;
  const PointsPage({super.key, required this.points});

  @override
  State<PointsPage> createState() => _PointsPageState();
}

class _PointsPageState extends State<PointsPage> {
  List<BinPoint> get _pts => widget.points;

  void _renumber() {
    for (var i = 0; i < _pts.length; i++) {
      _pts[i].seq = i + 1;
    }
  }

  Color _color(BinStatus s) => switch (s) {
        BinStatus.pending => Colors.blueGrey,
        BinStatus.collected => Colors.green,
        BinStatus.failed => Colors.red,
        BinStatus.skipped => Colors.orange,
      };

  Future<void> _edit(BinPoint b) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text('${b.seq}. ${b.name}')),
          for (final s in BinStatus.values)
            ListTile(
              leading: Icon(Icons.circle, color: _color(s)),
              title: Text('ตั้งเป็น "${s.label}"'),
              onTap: () => Navigator.pop(ctx, s.name),
            ),
          ListTile(
            leading: const Icon(Icons.edit),
            title: const Text('เปลี่ยนชื่อ'),
            onTap: () => Navigator.pop(ctx, 'rename'),
          ),
          ListTile(
            leading: const Icon(Icons.delete, color: Colors.red),
            title: const Text('ลบจุดนี้'),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'delete') {
      setState(() {
        _pts.remove(b);
        _renumber();
      });
    } else if (action == 'rename') {
      final ctrl = TextEditingController(text: b.name);
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('ชื่อจุด'),
          content: TextField(controller: ctrl, autofocus: true),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('ยกเลิก')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                child: const Text('บันทึก')),
          ],
        ),
      );
      if (name != null && name.isNotEmpty) setState(() => b.name = name);
    } else {
      final s = BinStatus.values.byName(action);
      setState(() {
        b.status = s;
        b.reason = null;
        b.doneAt = s == BinStatus.pending ? null : DateTime.now();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('รายการจุด (${_pts.length})')),
      body: _pts.isEmpty
          ? const Center(
              child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                  'ยังไม่มีจุด\nกดค้างบนแผนที่ หรือใช้เมนู "เพิ่มจุดที่ตำแหน่งปัจจุบัน"',
                  textAlign: TextAlign.center),
            ))
          : ReorderableListView.builder(
              itemCount: _pts.length,
              onReorder: (oldIndex, newIndex) {
                setState(() {
                  if (newIndex > oldIndex) newIndex -= 1;
                  final item = _pts.removeAt(oldIndex);
                  _pts.insert(newIndex, item);
                  _renumber();
                });
              },
              itemBuilder: (ctx, i) {
                final b = _pts[i];
                return ListTile(
                  key: ValueKey(b.id),
                  leading: CircleAvatar(
                      backgroundColor: _color(b.status),
                      child: Text('${b.seq}',
                          style: const TextStyle(color: Colors.white))),
                  title: Text(b.name),
                  subtitle: Text(b.status.label +
                      (b.reason != null ? ' · ${b.reason}' : '')),
                  onTap: () => _edit(b),
                  trailing: const Icon(Icons.drag_handle),
                );
              },
            ),
    );
  }
}
