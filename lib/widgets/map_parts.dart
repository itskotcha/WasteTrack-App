import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';

/// พื้นหลังแผนที่ OpenStreetMap (โหมดมืดใช้ฟิลเตอร์ทำให้แผนที่มืด)
///
/// เดิมใช้ CARTO แต่ตอนนี้ CARTO บังคับใช้ API key แผนที่จึงขึ้น "API KEY REQUIRED"
class AppMapTiles extends StatelessWidget {
  const AppMapTiles({super.key, this.satellite = false});

  /// ภาพถ่ายดาวเทียม (Esri World Imagery) ใช้ดูว่าหมุดตรงถังจริงไหม
  final bool satellite;

  @override
  Widget build(BuildContext context) {
    if (satellite) {
      return TileLayer(
        urlTemplate:
            'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
        userAgentPackageName: 'th.ac.rmutl.wastetrack',
        maxNativeZoom: 19,
      );
    }
    final dark = ThemeScope.of(context).isDark;
    return TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'th.ac.rmutl.wastetrack',
      maxNativeZoom: 19,
      tileBuilder: dark ? darkModeTileBuilder : null,
    );
  }
}

class AppMapAttribution extends StatelessWidget {
  const AppMapAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomRight,
      child: Container(
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        color: context.colors.overlaySurface,
        child: Text(
          '© OpenStreetMap contributors',
          style: AppText.caption.copyWith(fontSize: 9, color: context.colors.textSecondary),
        ),
      ),
    );
  }
}

Color binStatusColor(AppColors c, BinStatus s) => switch (s) {
      BinStatus.pending => c.statusPending,
      BinStatus.collected => c.statusCollected,
      BinStatus.skipped => c.statusSkipped,
      BinStatus.failed => c.statusFailed,
    };

/// หมุดจุดเก็บ (คอมโพเนนต์ MapPin): วงกลมสีตามสถานะ ขอบขาว มีเลขลำดับ
class MapPinMarker extends StatelessWidget {
  const MapPinMarker({super.key, required this.label, required this.color, this.size = 26});

  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))],
      ),
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Text(
            label,
            style: AppText.label.copyWith(
              fontWeight: FontWeight.w600,
              color: context.colors.textOnAccent,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// ป้ายตำแหน่งรถ: จุดสีฟ้าในกรอบมน พร้อมข้อความ "รถขยะ"
class TruckMarker extends StatelessWidget {
  const TruckMarker({super.key, this.label = 'รถขยะ', this.live = true});

  final String label;

  /// false = ขาดสัญญาณ (สีเทา)
  final bool live;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 3, 8, 3),
      decoration: BoxDecoration(
        color: c.bgSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: live ? c.statusTruck : c.borderDefault, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: live ? c.statusTruck : c.textSecondary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(label, style: AppText.caption.copyWith(color: c.textPrimary, height: 1.2)),
        ],
      ),
    );
  }
}

/// คำอธิบายสีบนแผนที่
class MapLegend extends StatelessWidget {
  const MapLegend({super.key, required this.items});

  final List<(String, Color)> items;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.overlaySurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: items[i].$2, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(items[i].$1, style: AppText.caption.copyWith(color: c.textSecondary)),
          ],
        ],
      ),
    );
  }
}
