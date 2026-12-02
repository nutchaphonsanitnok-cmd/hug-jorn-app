import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/location_service.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/haversine.dart';
import '../widgets/common.dart';
import 'home_shell.dart';

Color pinColor(StrayStatus s) => switch (s) {
      StrayStatus.normal => const Color(0xFF8DA33C), // เขียวมะกอก
      StrayStatus.injured => const Color(0xFFDCA432), // เหลืองทอง
      StrayStatus.sick => const Color(0xFFE2843A), // ส้ม
      StrayStatus.urgent => const Color(0xFFD9534F), // แดง
    };

Color statusColor(StrayStatus s) => pinColor(s);

/// หน้าแผนที่: แสดงวงพื้นที่ความหนาแน่น + หมุดทรงมินิมอลตามดีไซน์
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _store = AppStore.instance;
  final _map = MapController();
  bool _mapReady = false;
  String _query = '';
  StrayReport? _selected;
  bool _showDensityZones = true;

  @override
  void initState() {
    super.initState();
    _locate(silent: true);
  }

  Future<void> _locate({bool silent = false}) async {
    final loc = await LocationService.current();
    if (!mounted) return;
    if (loc == null) {
      if (!silent) {
        showSnack(context,
            'ไม่สามารถระบุพิกัด GPS ได้ (ใช้พิกัดเริ่มต้น ม.รามคำแหง หัวหมาก)');
      }
      return;
    }
    _store.setUserLocation(loc);
    if (_mapReady) _map.move(loc, 15);
  }

  List<StrayReport> _visible() {
    final q = _query.trim();
    final list = _store.strayByDistance();
    if (q.isEmpty) return list;
    return list
        .where((s) =>
            s.title.contains(q) ||
            s.symptoms.contains(q) ||
            s.status.label.contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final strays = _visible();
          final focus = _selected != null && strays.contains(_selected)
              ? _selected
              : (strays.isNotEmpty ? strays.first : null);

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, kNavBarSpace),
            child: Column(
              children: [
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'ค้นหาพื้นที่ใกล้คุณ',
                    prefixIcon: Icon(Icons.search, color: AppColors.muted),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(child: _buildMap(strays)),
                const SizedBox(height: 12),
                if (focus != null) _StrayCard(report: focus),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMap(List<StrayReport> strays) {
    final zones = _store.computeDensityZones(strays);

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _store.userLocation,
              initialZoom: 15,
              backgroundColor: AppColors.mapWater,
              onMapReady: () => _mapReady = true,
              onTap: (_, __) => setState(() => _selected = null),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.stray_animal_app',
              ),

              // 1. วงพื้นที่ความหนาแน่น (คำนวณอัตโนมัติจากตำแหน่งหมุดจริงทุกจุด)
              if (_showDensityZones)
                CircleLayer(
                  circles: [
                    for (final z in zones)
                      CircleMarker(
                        point: z.center,
                        radius: z.radiusMeters,
                        useRadiusInMeter: true,
                        color: switch (z.densityLevel) {
                          'high' =>
                            const Color(0xFFE5884B).withValues(alpha: 0.28),
                          'medium' =>
                            const Color(0xFFF5D06F).withValues(alpha: 0.30),
                          _ =>
                            const Color(0xFF8BC34A).withValues(alpha: 0.24),
                        },
                        borderColor: switch (z.densityLevel) {
                          'high' => const Color(0xFFD67332),
                          'medium' => const Color(0xFFDDAE27),
                          _ => const Color(0xFF72A738),
                        },
                        borderStrokeWidth: 2.0,
                      ),
                  ],
                ),

              // 2. หมุดสัตว์จรจัด (ทรง Outline + จุดกึ่งกลาง)
              MarkerLayer(
                markers: [
                  // หมุดตำแหน่งผู้ใช้ปัจจุบัน (จุดสีฟ้า)
                  Marker(
                    point: _store.userLocation,
                    width: 22,
                    height: 22,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF2196F3),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 4)
                        ],
                      ),
                    ),
                  ),

                  // หมุดสัตว์จรจัด
                  for (final s in strays)
                    Marker(
                      point: s.location,
                      width: 38,
                      height: 38,
                      alignment: Alignment.topCenter,
                      child: OutlineMapPin(
                        color: pinColor(s.status),
                        isSelected: _selected == s,
                        onTap: () {
                          setState(() => _selected = s);
                          if (_mapReady) {
                            _map.move(s.location, _map.camera.zoom);
                          }
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),

          // แถบคำอธิบายสีความหนาแน่น (Legend) แบบ Responsive ไม่ล้นจอ
          Positioned(
            left: 10,
            right: 10,
            top: 10,
            child: Align(
              alignment: Alignment.topLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(
                        color: Colors.black12,
                        blurRadius: 4,
                        offset: Offset(0, 2))
                  ],
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    _legendDot(const Color(0xFFE5884B), 'หนาแน่นสูง'),
                    _legendDot(const Color(0xFFF5D06F), 'ปานกลาง'),
                    _legendDot(const Color(0xFF8BC34A), 'น้อย'),
                  ],
                ),
              ),
            ),
          ),

          // ป้ายอ้างอิงแผนที่ OpenStreetMap ด้านซ้ายล่าง
          Positioned(
            left: 10,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                '© OpenStreetMap',
                style: TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ),
          ),

          // ปุ่มเครื่องมือด้านขวาล่าง: สลับวงพื้นที่ & ปักตำแหน่งฉัน
          Positioned(
            right: 10,
            bottom: 10,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'toggle_density',
                  backgroundColor: _showDensityZones
                      ? const Color(0xFFBED37F)
                      : Colors.white,
                  foregroundColor: AppColors.brown,
                  tooltip: 'เปิด/ปิด วงพื้นที่ความหนาแน่น',
                  onPressed: () =>
                      setState(() => _showDensityZones = !_showDensityZones),
                  child: const Icon(Icons.layers_outlined),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'locate',
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.brown,
                  tooltip: 'ระบุตำแหน่งพิกัดของฉัน',
                  onPressed: () => _locate(silent: false),
                  child: const Icon(Icons.my_location),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(text,
            style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.brown)),
      ],
    );
  }
}

/// หมุดแบบ Outline ตามรูปที่ 3 (หัวมน มีรูวงกลมตรงกลาง)
class OutlineMapPin extends StatelessWidget {
  const OutlineMapPin({
    super.key,
    required this.color,
    this.isSelected = false,
    this.onTap,
  });

  final Color color;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final size = isSelected ? 38.0 : 30.0;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _OutlinePinPainter(color: color, isSelected: isSelected),
        ),
      ),
    );
  }
}

class _OutlinePinPainter extends CustomPainter {
  _OutlinePinPainter({required this.color, required this.isSelected});
  final Color color;
  final bool isSelected;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // รูปร่างหมุดหยดน้ำ (Teardrop)
    final path = Path();
    path.moveTo(w / 2, h);
    path.cubicTo(w * 0.12, h * 0.6, 0, h * 0.38, 0, h * 0.32);
    path.arcToPoint(
      Offset(w, h * 0.32),
      radius: Radius.circular(w / 2),
      clockwise: true,
    );
    path.cubicTo(w, h * 0.38, w * 0.88, h * 0.6, w / 2, h);
    path.close();

    if (isSelected) {
      canvas.drawShadow(path, Colors.black45, 5, true);
    }

    // พื้นหลังสีขาวเพื่อไม่ให้เส้นถนนด้านล่างทะลุ
    final fillPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // เส้นขอบหมุด
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 3.0 : 2.2;
    canvas.drawPath(path, strokePaint);

    // จุดวงกลมตรงกลางตามแบบรูปที่ 3
    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w / 2, h * 0.32), w * 0.16, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _OutlinePinPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isSelected != isSelected;
}

class _StrayCard extends StatelessWidget {
  const _StrayCard({required this.report});
  final StrayReport report;

  @override
  Widget build(BuildContext context) {
    final dist = AppStore.instance.distanceTo(report.location);
    return AppCard(
      onTap: () => showStrayDetail(context, report),
      child: Row(
        children: [
          PhotoBox(
              bytes: report.image,
              imageUrl: report.imageUrl,
              width: 52,
              height: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(report.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  'ห่างจากคุณ ${formatDistance(dist)} · ${timeAgo(report.reportedAt)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'นำทางไปยังจุดนี้',
            onPressed: () => MapLauncher.showNavigationSheet(
              context,
              title: report.title,
              location: report.location,
            ),
            icon: const Icon(Icons.directions_outlined, color: AppColors.brown),
          ),
          TextButton(
            onPressed: () => showStrayDetail(context, report),
            child: const Text('ดูเคส',
                style: TextStyle(
                    color: AppColors.berry, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

void showStrayDetail(BuildContext context, StrayReport r) {
  final store = AppStore.instance;
  final nearest = store.nearestFoundations();
  final nearestFoundation = nearest.isEmpty
      ? null
      : (nearest..sort((a, b) => distanceBetween(a.location, r.location)
              .compareTo(distanceBetween(b.location, r.location))))
          .first;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cream,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PhotoBox(
                bytes: r.image,
                imageUrl: r.imageUrl,
                height: 180,
                width: double.infinity,
                radius: 16),
            const SizedBox(height: 14),
            Text(r.title,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              TagChip(r.type.label),
              TagChip(r.status.label,
                  color: pinColor(r.status).withValues(alpha: 0.5)),
              TagChip('ห่าง ${formatDistance(store.distanceTo(r.location))}'),
            ]),
            if (r.symptoms.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('อาการเบื้องต้น: ${r.symptoms}'),
            ],
            const SizedBox(height: 6),
            Text('แจ้งเมื่อ ${timeAgo(r.reportedAt)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFBED37F),
                foregroundColor: AppColors.brown,
              ),
              onPressed: () => MapLauncher.showNavigationSheet(
                ctx,
                title: r.title,
                location: r.location,
              ),
              icon: const Icon(Icons.directions),
              label: const Text('นำทางไปยังจุดที่พบ (Google / Apple Maps)'),
            ),
            if (nearestFoundation != null) ...[
              const Divider(height: 28),
              const Text('มูลนิธิที่ใกล้จุดนี้ที่สุด',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.home_work_outlined),
                title: Text(nearestFoundation.name),
                subtitle: Text(
                    '${formatDistance(distanceBetween(nearestFoundation.location, r.location))} · ${nearestFoundation.email}'),
                trailing: IconButton(
                  tooltip: 'นำทางไปมูลนิธิ',
                  icon: const Icon(Icons.directions_outlined,
                      color: AppColors.berry),
                  onPressed: () => MapLauncher.showNavigationSheet(
                    ctx,
                    title: nearestFoundation.name,
                    location: nearestFoundation.location,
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

/// ใช้ในหน้าอื่นเพื่อแปลงระยะทางจากผู้ใช้
String distanceText(LatLng p) =>
    formatDistance(AppStore.instance.distanceTo(p));
