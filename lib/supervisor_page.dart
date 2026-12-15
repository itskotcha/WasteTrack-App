import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'repo.dart';

/// PIN ของหัวหน้างาน (ต้นแบบ) ตั้งใน env.json ด้วย SUPERVISOR_PIN ถ้าไม่ตั้งใช้ 1234
/// ระบบจริงควรใช้ Supabase Auth + RLS แยกสิทธิ์แทน
const supervisorPin =
    String.fromEnvironment('SUPERVISOR_PIN', defaultValue: '1234');

/// ถาม PIN แล้วเปิดหน้าหัวหน้างาน
Future<void> openSupervisor(BuildContext context) async {
  final ctrl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('สำหรับหัวหน้างาน'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'PIN'),
        onSubmitted: (_) => Navigator.pop(ctx, ctrl.text == supervisorPin),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text == supervisorPin),
            child: const Text('เข้า')),
      ],
    ),
  );
  if (!context.mounted) return;
  if (ok == true) {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const SupervisorPage()));
  } else if (ok == false && ctrl.text.isNotEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('PIN ไม่ถูกต้อง')));
  }
}

class _Req {
  final Map<String, dynamic> r;
  _Req(this.r);
  String get id => r['id'] as String;
  String get status => r['status'] as String;
  String get bin => '${r['bin_code']} (ลำดับ ${r['bin_seq']})';
  String get route => (r['route_name'] ?? r['route_code']) as String;
  LatLng get newPos => LatLng(_d(r['lat']), _d(r['lng']));
  LatLng get curPos => LatLng(_d(r['cur_lat']), _d(r['cur_lng']));
  LatLng? get oldPos => r['old_lat'] == null
      ? null
      : LatLng(_d(r['old_lat']), _d(r['old_lng']));
  /// ตำแหน่งก่อนย้าย: รออนุมัติ = ตำแหน่งปัจจุบันของจุด, อนุมัติแล้ว = old_*
  LatLng get fromPos => oldPos ?? curPos;
  double get moved => distanceM(fromPos, newPos);
  double? get acc => (r['accuracy_m'] as num?)?.toDouble();
  DateTime get at => DateTime.parse(r['created_at'] as String).toLocal();
  static double _d(Object? v) => (v as num).toDouble();
}

String _fmt(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
}

const _statusTh = {
  'pending': 'รออนุมัติ',
  'approved': 'อนุมัติแล้ว',
  'rejected': 'ปฏิเสธ',
  'reverted': 'ย้อนกลับแล้ว',
};

class SupervisorPage extends StatefulWidget {
  const SupervisorPage({super.key});
  @override
  State<SupervisorPage> createState() => _SupervisorPageState();
}

class _SupervisorPageState extends State<SupervisorPage> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('คำขอแก้ตำแหน่งจุด'),
          bottom: const TabBar(tabs: [
            Tab(text: 'รออนุมัติ'),
            Tab(text: 'ประวัติ'),
          ]),
        ),
        body: const TabBarView(children: [
          _ReqList(pending: true),
          _ReqList(pending: false),
        ]),
      ),
    );
  }
}

class _ReqList extends StatefulWidget {
  final bool pending;
  const _ReqList({required this.pending});
  @override
  State<_ReqList> createState() => _ReqListState();
}

class _ReqListState extends State<_ReqList> {
  late Future<List<_Req>> _f;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _f = Repo.instance
        .fetchLocationRequests(pending: widget.pending)
        .then((l) => [for (final r in l) _Req(r)]);
  }

  Future<void> _refresh() async {
    setState(_load);
    await _f;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_Req>>(
      future: _f,
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
              child: Text('โหลดไม่ได้ (ต้องต่ออินเทอร์เน็ต)\n${snap.error}',
                  textAlign: TextAlign.center));
        }
        final list = snap.data!;
        if (list.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(children: [
              const SizedBox(height: 120),
              Center(
                  child: Text(widget.pending
                      ? 'ไม่มีคำขอที่รออนุมัติ'
                      : 'ยังไม่มีประวัติ')),
            ]),
          );
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (ctx, i) {
              final q = list[i];
              return ListTile(
                leading: Icon(
                  switch (q.status) {
                    'pending' => Icons.pending_actions,
                    'approved' => Icons.check_circle,
                    'reverted' => Icons.undo,
                    _ => Icons.cancel,
                  },
                  color: switch (q.status) {
                    'pending' => Colors.amber,
                    'approved' => Colors.green,
                    _ => Colors.grey,
                  },
                ),
                title: Text('${q.bin} · ${q.route}'),
                subtitle: Text(
                    'ย้าย ${q.moved.toStringAsFixed(0)} ม.'
                    '${q.acc != null ? ' · GPS ±${q.acc!.toStringAsFixed(0)} ม.' : ''}'
                    ' · ${_fmt(q.at)}'
                    '${widget.pending ? '' : ' · ${_statusTh[q.status]}'}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final changed = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                          builder: (_) => _ReqDetail(req: q)));
                  if (changed == true) _refresh();
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _ReqDetail extends StatefulWidget {
  final _Req req;
  const _ReqDetail({required this.req});
  @override
  State<_ReqDetail> createState() => _ReqDetailState();
}

class _ReqDetailState extends State<_ReqDetail> {
  bool _busy = false;

  Future<void> _do(String action) async {
    setState(() => _busy = true);
    try {
      await Repo.instance.decideLocationRequest(widget.req.id, action);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(switch (action) {
        'approve' => 'อนุมัติแล้ว ย้ายหมุดเรียบร้อย',
        'reject' => 'ปฏิเสธคำขอแล้ว',
        _ => 'ย้อนกลับเป็นตำแหน่งเดิมแล้ว',
      })));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ทำไม่สำเร็จ: $e')));
    }
  }

  Widget _pin(Color c, String label) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: c, borderRadius: BorderRadius.circular(6)),
            child: Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ),
          Icon(Icons.location_on, color: c, size: 30),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final q = widget.req;
    final mid = LatLng((q.fromPos.latitude + q.newPos.latitude) / 2,
        (q.fromPos.longitude + q.newPos.longitude) / 2);
    return Scaffold(
      appBar: AppBar(title: Text(q.bin)),
      body: Column(children: [
        Expanded(
          child: FlutterMap(
            options: MapOptions(initialCenter: mid, initialZoom: 19),
            children: [
              TileLayer(
                urlTemplate:
                    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'th.ac.rmutl.wastetrack_proto',
                maxNativeZoom: 19,
              ),
              TileLayer(
                urlTemplate:
                    'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'th.ac.rmutl.wastetrack_proto',
                maxNativeZoom: 19,
              ),
              const SimpleAttributionWidget(
                  source: Text('Esri, Maxar, Earthstar Geographics')),
              if (q.acc != null)
                CircleLayer(circles: [
                  CircleMarker(
                    point: q.newPos,
                    radius: q.acc!,
                    useRadiusInMeter: true,
                    color: const Color(0x334CAF50),
                    borderColor: Colors.greenAccent,
                    borderStrokeWidth: 1,
                  ),
                ]),
              PolylineLayer(polylines: [
                Polyline(
                    points: [q.fromPos, q.newPos],
                    strokeWidth: 3,
                    color: Colors.white,
                    pattern: StrokePattern.dashed(segments: const [8, 6])),
              ]),
              MarkerLayer(markers: [
                Marker(
                    point: q.fromPos,
                    width: 70,
                    height: 56,
                    alignment: Alignment.topCenter,
                    child: _pin(Colors.red, 'เดิม')),
                Marker(
                    point: q.newPos,
                    width: 70,
                    height: 56,
                    alignment: Alignment.topCenter,
                    child: _pin(Colors.green, 'ใหม่')),
              ]),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${q.route} · สถานะ: ${_statusTh[q.status]}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('ย้าย ${q.moved.toStringAsFixed(1)} ม.'
                    '${q.acc != null ? ' · GPS ตอนแจ้ง ±${q.acc!.toStringAsFixed(0)} ม.' : ''}'
                    ' · แจ้งเมื่อ ${_fmt(q.at)}'),
                if (q.acc != null && q.moved < q.acc!)
                  const Text(
                      'ระยะที่ย้ายน้อยกว่าความคลาดเคลื่อนของ GPS อาจไม่จำเป็นต้องย้าย',
                      style: TextStyle(color: Colors.orange)),
                const SizedBox(height: 12),
                if (q.status == 'pending')
                  Row(children: [
                    Expanded(
                        child: OutlinedButton(
                            onPressed: _busy ? null : () => _do('reject'),
                            child: const Text('ปฏิเสธ'))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: FilledButton(
                            onPressed: _busy ? null : () => _do('approve'),
                            child: const Text('อนุมัติ ย้ายหมุด'))),
                  ])
                else if (q.status == 'approved')
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _do('revert'),
                      icon: const Icon(Icons.undo),
                      label: const Text('ย้อนกลับเป็นตำแหน่งเดิม')),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}
