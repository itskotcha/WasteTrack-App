import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../data/location_request_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';

/// S5 · ตรวจคำขอแก้ตำแหน่ง: หมุดเดิม vs ตำแหน่งที่แจ้ง บนภาพดาวเทียม
class LocationReviewScreen extends StatefulWidget {
  const LocationReviewScreen({super.key, required this.request});

  final LocationRequest request;

  @override
  State<LocationReviewScreen> createState() => _LocationReviewScreenState();
}

class _LocationReviewScreenState extends State<LocationReviewScreen> {
  bool _satellite = true;
  bool _adjusting = false;
  LatLng? _adjusted;
  bool _busy = false;

  LocationRequest get r => widget.request;

  /// ตำแหน่งที่จะใช้ถ้าอนุมัติ
  LatLng get _target => _adjusted ?? (r.isPending ? r.reported : (r.approved ?? r.reported));
  double get _distance => const Distance().as(LengthUnit.Meter, r.before, _target);

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _decide(bool approve) async {
    setState(() => _busy = true);
    try {
      final repo = AppServices.instance.locationRequests;
      if (approve) {
        await repo.approve(r.id, adjusted: _adjusted);
      } else {
        await repo.reject(r.id);
      }
      if (!mounted) return;
      _snack(approve ? 'ย้ายหมุด ${r.binCode} แล้ว' : 'ปฏิเสธคำขอ ${r.binCode} แล้ว');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.toString().contains('ตัดสินไปแล้ว')
          ? 'คำขอนี้ถูกตัดสินไปแล้ว'
          : 'บันทึกไม่สำเร็จ ลองใหม่อีกครั้ง');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final acc = r.accuracy;
    final when = ThaiFormat.isToday(r.createdAt) ? ThaiFormat.time(r.createdAt) : ThaiFormat.dateTime(r.createdAt);
    return Scaffold(
      appBar: AppTopBar(title: 'คำขอ · ${r.binCode}', showBack: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 330,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: !AppServices.instance.showMap
                        ? Container(color: c.bgSubtle)
                        : FlutterMap(
                            options: MapOptions(
                              initialCenter: r.before,
                              initialZoom: 19,
                              initialCameraFit: CameraFit.coordinates(
                                coordinates: [r.before, _target],
                                padding: const EdgeInsets.all(70),
                                maxZoom: 20,
                              ),
                              interactionOptions: const InteractionOptions(
                                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                              ),
                              onTap: _adjusting ? (_, p) => setState(() => _adjusted = p) : null,
                            ),
                            children: [
                              AppMapTiles(satellite: _satellite),
                              if (acc != null)
                                CircleLayer(circles: [
                                  CircleMarker(
                                    point: r.reported,
                                    radius: acc,
                                    useRadiusInMeter: true,
                                    color: c.tintCollected,
                                    borderColor: c.statusCollected,
                                    borderStrokeWidth: 1.5,
                                  ),
                                ]),
                              PolylineLayer(polylines: [
                                Polyline(
                                  points: [r.before, _target],
                                  color: Colors.white,
                                  strokeWidth: 2,
                                  pattern: StrokePattern.dashed(segments: const [6, 4]),
                                ),
                              ]),
                              MarkerLayer(markers: [
                                Marker(
                                  point: r.before,
                                  width: 40,
                                  height: 40,
                                  child: MapPinMarker(label: 'เดิม', color: c.statusFailed, size: 40),
                                ),
                                Marker(
                                  point: r.reported,
                                  width: 22,
                                  height: 22,
                                  child: _Dot(color: c.statusCollected),
                                ),
                                if (_adjusted != null)
                                  Marker(
                                    point: _adjusted!,
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.topCenter,
                                    child: AppIcon('pin', size: 36, color: c.accentPrimary),
                                  ),
                              ]),
                              if (_satellite)
                                const Align(
                                  alignment: Alignment.bottomRight,
                                  child: Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Text('© Esri',
                                        style: TextStyle(fontSize: 9, color: Colors.white70)),
                                  ),
                                )
                              else
                                const AppMapAttribution(),
                            ],
                          ),
                  ),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: _Overlay(
                      child: Text('${_distance.toStringAsFixed(1)} ม.',
                          style: AppText.caption.copyWith(color: c.textPrimary)),
                    ),
                  ),
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Material(
                      color: c.overlaySurface,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        key: const Key('toggle-satellite'),
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setState(() => _satellite = !_satellite),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(_satellite ? 'map' : 'satellite', size: 16, color: c.textPrimary),
                              const SizedBox(width: 6),
                              Text(_satellite ? 'แผนที่' : 'ดาวเทียม',
                                  style: AppText.caption.copyWith(color: c.textPrimary)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    right: 40,
                    bottom: 10,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: _Overlay(
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            _Legend(color: c.statusFailed, label: 'หมุดเดิม'),
                            _Legend(color: c.statusCollected, label: 'ที่แจ้ง'),
                            if (_adjusted != null)
                              _Legend(color: c.accentPrimary, label: 'ปรับเอง')
                            else if (acc != null)
                              _Legend(color: c.tintCollected, label: 'ความคลาดเคลื่อน'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_adjusting)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _adjusted == null ? 'แตะบนแผนที่ตรงตำแหน่งถังจริง' : 'แตะที่อื่นเพื่อย้ายหมุดที่ปรับเอง',
                style: AppText.caption.copyWith(color: c.accentPrimary),
              ),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                Row(children: [
                  Expanded(child: _Field(label: 'จุด', value: r.title)),
                  const SizedBox(width: 12),
                  Expanded(child: _Field(label: 'ระยะที่ย้าย', value: '${_distance.toStringAsFixed(1)} ม.')),
                ]),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: _Field(
                      label: 'GPS ตอนแจ้ง',
                      value: acc == null
                          ? 'ไม่ทราบ'
                          : '±${acc.round()} ม. (${r.gpsOk ? 'ผ่าน' : 'เกิน'}เกณฑ์ ≤${LocationRequest.maxGpsError.round()})',
                      valueColor: acc != null && !r.gpsOk ? c.statusSkipped : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: _Field(label: 'แจ้งโดย', value: '${r.deviceLabel} · $when')),
                ]),
                if (!r.isPending) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _Field(label: 'ผล', value: r.statusLabel)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Field(
                        label: 'ตัดสินเมื่อ',
                        value: r.decidedAt == null ? '-' : ThaiFormat.dateTime(r.decidedAt!),
                      ),
                    ),
                  ]),
                ],
              ],
            ),
          ),
          if (r.isPending && r.withinGpsError) ...[
            const SizedBox(height: 12),
            Text(
              'ระยะที่ขอย้ายน้อยกว่าความคลาดเคลื่อนของ GPS หมุดเดิมอาจถูกอยู่แล้ว',
              style: AppText.caption.copyWith(color: c.statusSkipped),
            ),
          ],
          if (r.isPending) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                key: const Key('adjust-toggle'),
                onTap: () => setState(() {
                  _adjusting = !_adjusting;
                  if (!_adjusting) _adjusted = null;
                }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon('locate', size: 18, color: c.accentPrimary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _adjusting ? 'ยกเลิกการปรับเอง (ใช้ตำแหน่งที่แจ้ง)' : 'ปรับตำแหน่งเอง (แตะบนแผนที่)',
                          style: AppText.label.copyWith(color: c.accentPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: !r.isPending
          ? null
          : BottomActionBar(
              children: [
                AppButton(
                  key: const Key('reject-button'),
                  label: 'ปฏิเสธ',
                  kind: ButtonStyleKind.outline,
                  onPressed: _busy ? null : () => _decide(false),
                ),
                AppButton(
                  key: const Key('approve-button'),
                  label: _adjusted == null ? 'อนุมัติ ย้ายหมุด' : 'ย้ายไปจุดที่ปรับ',
                  loading: _busy,
                  onPressed: () => _decide(true),
                ),
              ],
            ),
    );
  }
}

class _Overlay extends StatelessWidget {
  const _Overlay({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: context.colors.overlaySurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: child,
      );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: AppText.caption.copyWith(color: context.colors.textSecondary)),
        ],
      );
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 3)],
        ),
      );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.caption.copyWith(color: c.textSecondary)),
        const SizedBox(height: 2),
        Text(value, style: AppText.bodyStrong.copyWith(color: valueColor ?? c.textPrimary)),
      ],
    );
  }
}
