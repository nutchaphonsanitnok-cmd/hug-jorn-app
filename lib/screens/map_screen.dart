import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/haversine.dart';
import '../widgets/common.dart';
import 'home_shell.dart';

Color statusColor(StrayStatus s) => switch (s) {
      StrayStatus.normal => AppColors.green,
      StrayStatus.injured => const Color(0xFFE5B53B),
      StrayStatus.sick => const Color(0xFFE08A3C),
      StrayStatus.urgent => const Color(0xFFD9534F),
    };

/// หน้าแผนที่: แสดงหมุดสัตว์จรจัดรอบตัวผู้ใช้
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

  @override
  void initState() {
    super.initState();
    _locate(silent: true);
  }

  Future<void> _locate({bool silent = false}) async {
    final loc = await LocationService.current();
    if (!mounted) return;
    if (loc == null) {
      if (!silent) showSnack(context, 'ไม่สามารถระบุพิกัด GPS ได้');
      return;
    }
    _store.setUserLocation(loc);
    if (_mapReady) _map.move(loc, 16);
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
                const SizedBox(height: 12),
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
              MarkerLayer(
                markers: [
                  Marker(
                    point: _store.userLocation,
                    width: 22,
                    height: 22,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.blue,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                    ),
                  ),
                  for (final s in strays)
                    Marker(
                      point: s.location,
                      width: 40,
                      height: 40,
                      alignment: Alignment.topCenter,
                      child: GestureDetector(
                        onTap: () => setState(() => _selected = s),
                        child: Icon(
                          Icons.location_on,
                          size: _selected == s ? 40 : 32,
                          color: statusColor(s.status),
                          shadows: const [
                            Shadow(color: Colors.black26, blurRadius: 4)
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          Positioned(
            right: 10,
            bottom: 10,
            child: FloatingActionButton.small(
              heroTag: 'locate',
              backgroundColor: Colors.white,
              foregroundColor: AppColors.brown,
              onPressed: _locate,
              child: const Icon(Icons.my_location),
            ),
          ),
        ],
      ),
    );
  }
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
          PhotoBox(bytes: report.image, width: 52, height: 52),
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
                bytes: r.image, height: 180, width: double.infinity, radius: 16),
            const SizedBox(height: 14),
            Text(r.title,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              TagChip(r.type.label),
              TagChip(r.status.label,
                  color: statusColor(r.status).withValues(alpha: 0.5)),
              TagChip('ห่าง ${formatDistance(store.distanceTo(r.location))}'),
            ]),
            if (r.symptoms.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('อาการเบื้องต้น: ${r.symptoms}'),
            ],
            const SizedBox(height: 6),
            Text('แจ้งเมื่อ ${timeAgo(r.reportedAt)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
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
