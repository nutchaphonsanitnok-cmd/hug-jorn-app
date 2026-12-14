import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/gemini_search_service.dart';
import '../services/location_service.dart';
import '../services/map_launcher.dart';
import '../services/phone_launcher.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/haversine.dart';
import '../widgets/common.dart';
import '../widgets/density_heatmap_layer.dart';
import '../widgets/map_style.dart';
import 'chat_screen.dart';
import 'home_shell.dart';

const Color _googleBlue = Color(0xFF1A73E8);

/// สีหมุดตามระดับสภาพสัตว์: เขียว = ปกติ, ส้ม = ขาดอาหาร, แดง = บาดเจ็บ / ฉุกเฉิน
Color pinColor(StrayStatus s) => switch (s) {
      StrayStatus.normal => const Color(0xFF34A853), // เขียว: สภาพปกติ
      StrayStatus.malnourished => const Color(0xFFFA7B17), // ส้ม: ขาดอาหาร/ทุพโภชนาการ
      StrayStatus.injured => const Color(0xFFEF5350), // แดง: บาดเจ็บ
      StrayStatus.urgent => const Color(0xFFC62828), // แดงเข้ม: ฉุกเฉิน
    };

Color statusColor(StrayStatus s) => pinColor(s);

/// หน้าแผนที่สไตล์ Google Maps: เต็มจอ สะอาดตา ไล่สีความหนาแน่นต่อเนื่องทั้งแมพ พร้อมปุ่มฟิลเตอร์ครบ
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _store = AppStore.instance;
  final _map = MapController();
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  bool _mapReady = false;
  bool _locating = false;
  bool _searchFocused = false;
  String _query = '';
  bool _aiSearching = false;
  GeminiSearchResult? _aiResult;
  int _aiSeq = 0;

  // ตัวกรองหลายมิติบนแผนที่: ประเภทสัตว์ + ระดับเคส (เลือกผสมได้) + โหมดไล่สีความหนาแน่น
  AnimalType? _typeFilter; // null = ทั้งหมด, dog = หมา, cat = แมว
  final Set<StrayStatus> _statusFilters = {}; // ว่าง = ทุกสถานะ
  AppMapStyle _mapStyle = AppMapStyle.friendly;
  bool _showDensityHeatmap = true;
  bool _showStrayPins = true;
  bool _showFoundations = true;

  StrayReport? _selectedStray;
  Foundation? _selectedFoundation;

  int get _activeFilterCount =>
      (_typeFilter != null ? 1 : 0) +
      _statusFilters.length +
      (!_showStrayPins ? 1 : 0) +
      (!_showFoundations ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onSearchFocusChanged);
    _locate(silent: true);
  }

  void _onSearchFocusChanged() {
    if (!mounted) return;
    if (_searchFocused != _searchFocus.hasFocus) {
      setState(() => _searchFocused = _searchFocus.hasFocus);
    }
  }

  @override
  void dispose() {
    _searchFocus.removeListener(_onSearchFocusChanged);
    _searchFocus.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _runGeminiSearch() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) {
      setState(() {
        _query = '';
        _aiResult = null;
        _aiSearching = false;
      });
      return;
    }
    final seq = ++_aiSeq;
    setState(() {
      _query = q;
      _aiSearching = true;
    });
    final res = await GeminiSearchService.search(
      query: q,
      strays: _store.strayByDistance(),
      foundations: _store.nearestFoundations(),
      userLocation: _store.userLocation,
    );
    if (!mounted || seq != _aiSeq) return;
    setState(() {
      _aiSearching = false;
      _aiResult = res;
    });
  }

  void _clearSearch() {
    _aiSeq++;
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _aiResult = null;
      _aiSearching = false;
    });
  }

  Future<void> _locate({bool silent = false}) async {
    if (_locating) return;
    setState(() => _locating = true);
    final loc = await LocationService.current();
    if (!mounted) return;
    setState(() => _locating = false);

    if (loc == null) {
      if (!silent) {
        showSnack(context,
            'ไม่สามารถระบุพิกัด GPS ได้ (ใช้พิกัดเริ่มต้น ม.รามคำแหง หัวหมาก)');
      }
      return;
    }
    _store.setUserLocation(loc);
    if (_mapReady) _map.move(loc, 15.5);
  }

  void _zoomBy(double delta) {
    if (!_mapReady) return;
    final next = (_map.camera.zoom + delta).clamp(5.0, 18.5);
    _map.move(_map.camera.center, next);
  }

  List<StrayReport> _visibleStrays() {
    final base = _store.strayByDistance().where((s) {
      if (_typeFilter != null && s.type != _typeFilter) return false;
      if (_statusFilters.isNotEmpty && !_statusFilters.contains(s.status)) {
        return false;
      }
      return true;
    }).toList();

    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return base;

    final ai = _aiResult;
    if (ai != null && ai.query.toLowerCase() == q) {
      final byId = {for (final s in base) s.id: s};
      return [
        for (final id in ai.strayIds)
          if (byId.containsKey(id)) byId[id]!,
      ];
    }

    return base.where((s) {
      final hay =
          '${s.title} ${s.description} ${s.symptoms} ${s.status.label} ${s.typeLabel} ${s.coatColor} ${s.pattern}'
              .toLowerCase();
      if (hay.contains(q)) return true;
      if (q.contains('หมา') && hay.contains('สุนัข')) return true;
      return false;
    }).toList();
  }

  void _openFilterSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void update(VoidCallback fn) {
            setState(fn);
            setSheetState(() {});
          }

          final count = _visibleStrays().length;

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDADCE0),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'ตัวกรองแผนที่และโหมดความหนาแน่น',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.brown,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => update(() {
                            _typeFilter = null;
                            _statusFilters.clear();
                            _showDensityHeatmap = true;
                            _showStrayPins = true;
                            _showFoundations = true;
                          }),
                          child: const Text('ล้างตัวกรอง'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // 1. โหมดไล่สีความหนาแน่นทุกพื้นที่บนแมพ
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF8F3),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            activeTrackColor:
                                _googleBlue.withValues(alpha: 0.45),
                            activeThumbColor: _googleBlue,
                            secondary: const Icon(Icons.gradient,
                                color: Color(0xFFFA7B17)),
                            title: const Text(
                              'แผนที่ไล่สีความหนาแน่นทุกพื้นที่',
                              style: TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                            subtitle: const Text(
                              'ไล่เฉดสีเขียว → เหลือง → ส้ม → แดง ตามความหนาแน่นสัตว์ทั่วทั้งแมพ',
                              style: TextStyle(
                                  fontSize: 11.5, color: AppColors.muted),
                            ),
                            value: _showDensityHeatmap,
                            onChanged: (v) =>
                                update(() => _showDensityHeatmap = v),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Text('น้อย',
                                  style: TextStyle(
                                      fontSize: 11, color: AppColors.muted)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Container(
                                  height: 10,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(5),
                                    gradient: const LinearGradient(
                                      colors: kDensityGradientColors,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text('หนาแน่นมาก',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFDC2626))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            activeTrackColor:
                                _googleBlue.withValues(alpha: 0.45),
                            activeThumbColor: _googleBlue,
                            title: const Text('แสดงหมุดสัตว์ทับบนแผนที่',
                                style: TextStyle(fontSize: 13)),
                            value: _showStrayPins,
                            onChanged: (v) =>
                                update(() => _showStrayPins = v),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 2 & 3. กรองประเภทสัตว์: ทั้งหมด / สุนัข (หมา) / แมว
                    const Text(
                      'ประเภทสัตว์',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brown,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('ทั้งหมด'),
                          selected: _typeFilter == null,
                          selectedColor: const Color(0xFFE8F0FE),
                          onSelected: (_) => update(() => _typeFilter = null),
                        ),
                        ChoiceChip(
                          avatar: const Icon(Icons.pets, size: 16),
                          label: const Text('สุนัข (หมา) เท่านั้น'),
                          selected: _typeFilter == AnimalType.dog,
                          selectedColor: const Color(0xFFDCF5E3),
                          onSelected: (_) =>
                              update(() => _typeFilter = AnimalType.dog),
                        ),
                        ChoiceChip(
                          avatar: const Icon(Icons.favorite_outline, size: 16),
                          label: const Text('แมวเท่านั้น'),
                          selected: _typeFilter == AnimalType.cat,
                          selectedColor: const Color(0xFFFFE4C4),
                          onSelected: (_) =>
                              update(() => _typeFilter = AnimalType.cat),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // 4. กรองระดับเคส (เลือกได้หลายข้อพร้อมกัน เช่น ฉุกเฉิน / บาดเจ็บ / หรือทั้งคู่)
                    const Text(
                      'ระดับเคส (เลือกได้ 1 อย่างหรือหลายอย่างพร้อมกัน)',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brown,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('ทุกสถานะ'),
                          selected: _statusFilters.isEmpty,
                          selectedColor: const Color(0xFFE8F0FE),
                          onSelected: (_) =>
                              update(() => _statusFilters.clear()),
                        ),
                        for (final s in const [
                          StrayStatus.urgent,
                          StrayStatus.injured,
                          StrayStatus.malnourished,
                          StrayStatus.normal,
                        ])
                          FilterChip(
                            avatar: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: pinColor(s),
                                shape: BoxShape.circle,
                              ),
                            ),
                            label: Text(s.shortLabel,
                                style: const TextStyle(fontSize: 12.5)),
                            selected: _statusFilters.contains(s),
                            selectedColor: pinColor(s).withValues(alpha: 0.25),
                            onSelected: (v) => update(() {
                              if (v) {
                                _statusFilters.add(s);
                              } else {
                                _statusFilters.remove(s);
                              }
                            }),
                          ),
                      ],
                    ),

                    const SizedBox(height: 18),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _googleBlue,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text('แสดงผลบนแผนที่ ($count เคส)'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Foundation> _visibleFoundations() {
    if (!_showFoundations) return const [];
    final q = _query.trim().toLowerCase();
    final list = _store.nearestFoundations();
    if (q.isEmpty) return list;

    final ai = _aiResult;
    if (ai != null && ai.query.toLowerCase() == q) {
      final byId = {for (final f in list) f.id: f};
      return [
        for (final id in ai.foundationIds)
          if (byId.containsKey(id)) byId[id]!,
      ];
    }

    return list
        .where((f) =>
            f.name.toLowerCase().contains(q) ||
            f.address.toLowerCase().contains(q))
        .toList();
  }

  void _focusStray(StrayReport s) {
    setState(() {
      _selectedStray = s;
      _selectedFoundation = null;
    });
    if (_mapReady) {
      final z = _map.camera.zoom < 14.5 ? 15.5 : _map.camera.zoom;
      _map.move(s.location, z);
    }
  }

  void _focusFoundation(Foundation f) {
    setState(() {
      _selectedFoundation = f;
      _selectedStray = null;
    });
    if (_mapReady) {
      final z = _map.camera.zoom < 14.5 ? 15.5 : _map.camera.zoom;
      _map.move(f.location, z);
    }
  }

  void _openMapLayerSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDADCE0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'ประเภทแผนที่และเลเยอร์',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brown,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final style in AppMapStyle.values) ...[
                      Expanded(
                        child: _MapStyleChoiceTile(
                          style: style,
                          selected: _mapStyle == style,
                          onTap: () {
                            setState(() => _mapStyle = style);
                            setSheetState(() {});
                          },
                        ),
                      ),
                      if (style != AppMapStyle.values.last)
                        const SizedBox(width: 10),
                    ],
                  ],
                ),
                const Divider(height: 28, color: Color(0xFFEFECE6)),
                const Text(
                  'รายละเอียดบนแผนที่',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.brown,
                  ),
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: _googleBlue.withValues(alpha: 0.45),
                  activeThumbColor: _googleBlue,
                  secondary:
                      const Icon(Icons.gradient, color: Color(0xFFE5884B)),
                  title: const Text('แผนที่ไล่สีความหนาแน่นทั้งแมพ',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text(
                      'ไล่เฉดสีเขียว–เหลือง–ส้ม–แดงต่อเนื่องทุกพื้นที่',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  value: _showDensityHeatmap,
                  onChanged: (v) {
                    setState(() => _showDensityHeatmap = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: _googleBlue.withValues(alpha: 0.45),
                  activeThumbColor: _googleBlue,
                  secondary:
                      const Icon(Icons.home_work_outlined, color: _googleBlue),
                  title: const Text('หมุดมูลนิธิที่ได้รับอนุมัติ',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text('แสดงตำแหน่งมูลนิธิช่วยเหลือสัตว์ใกล้คุณ',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  value: _showFoundations,
                  onChanged: (v) {
                    setState(() {
                      _showFoundations = v;
                      if (!v) _selectedFoundation = null;
                    });
                    setSheetState(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final isTypingSearch = _searchFocused || viewInsetsBottom > 80;

    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final strays = _visibleStrays();
        final foundations = _visibleFoundations();

        final selectedStray = _selectedStray == null
            ? null
            : strays.where((s) => s.id == _selectedStray!.id).firstOrNull;
        final selectedFoundation = _selectedFoundation == null
            ? null
            : foundations
                .where((f) => f.id == _selectedFoundation!.id)
                .firstOrNull;
        final activeStray = selectedFoundation != null
            ? null
            : (selectedStray ?? (strays.isNotEmpty ? strays.first : null));
        final activeStrayIndex = activeStray != null
            ? strays.indexWhere((s) => s.id == activeStray.id)
            : -1;

        return Stack(
          children: [
            // 1. แผนที่เต็มจอสไตล์ Google Maps
            Positioned.fill(
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _store.userLocation,
                  initialZoom: 15,
                  minZoom: 5,
                  maxZoom: 19,
                  backgroundColor: _mapStyle.backgroundColor,
                  onMapReady: () => _mapReady = true,
                  onTap: (_, __) {
                    if (_searchFocus.hasFocus) {
                      _searchFocus.unfocus();
                    }
                    setState(() {
                      _selectedStray = null;
                      _selectedFoundation = null;
                    });
                  },
                ),
                children: [
                  buildAppTileLayer(_mapStyle, context: context),

                  // แผนที่ไล่สีความหนาแน่นต่อเนื่องทุกพื้นที่ (เขียว -> เหลือง -> ส้ม -> แดง)
                  if (_showDensityHeatmap)
                    ContinuousDensityHeatmapLayer(reports: strays),

                  // หมุดทั้งหมด (ตำแหน่งฉัน + มูลนิธิ + สัตว์จรจัด)
                  MarkerLayer(
                    markers: [
                      // จุดสีฟ้าพร้อมวงรัศมีแบบ Google Maps
                      Marker(
                        point: _store.userLocation,
                        width: 44,
                        height: 44,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: _googleBlue.withValues(alpha: 0.18),
                                shape: BoxShape.circle,
                              ),
                            ),
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: _googleBlue,
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 3),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // หมุดมูลนิธิใกล้เคียง
                      for (final f in foundations)
                        Marker(
                          point: f.location,
                          width: selectedFoundation == f ? 46 : 36,
                          height: selectedFoundation == f ? 46 : 36,
                          alignment: Alignment.topCenter,
                          child: _GooglePlacePin(
                            color: _googleBlue,
                            icon: Icons.home_work_rounded,
                            isSelected: selectedFoundation == f,
                            onTap: () => _focusFoundation(f),
                          ),
                        ),

                      // หมุดสัตว์จรจัดสไตล์ Google Maps Pin
                      if (_showStrayPins)
                        for (final s in strays)
                          Marker(
                            point: s.location,
                            width: activeStray == s ? 46 : 36,
                            height: activeStray == s ? 46 : 36,
                            alignment: Alignment.topCenter,
                            child: _GooglePlacePin(
                              color: pinColor(s.status),
                              icon: Icons.pets_rounded,
                              isSelected: activeStray == s,
                              onTap: () => _focusStray(s),
                            ),
                          ),
                    ],
                  ),
                ],
              ),
            ),

            // 2. Floating Search Bar + Quick Category Chips ด้านบน (สไตล์ Google Maps)
            Positioned(
              key: const ValueKey('map_search_top_overlay'),
              top: topPad + 10,
              left: 14,
              right: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildFloatingSearchBar(),
                  if (!isTypingSearch) ...[
                    const SizedBox(height: 10),
                    _buildFilterChipsRow(),
                    if (_aiResult != null && _query.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _buildAiSummaryBanner(_aiResult!),
                    ],
                  ] else if (_query.isNotEmpty || _aiSearching) ...[
                    const SizedBox(height: 8),
                    _buildSearchOverlayPanel(strays, foundations),
                  ],
                ],
              ),
            ),

            // 3. ปุ่มเปลี่ยนเลเยอร์แผนที่ด้านขวาบน (ซ่อนขณะกำลังพิมพ์ค้นหา)
            if (!isTypingSearch)
              Positioned(
                top: topPad + 124,
                right: 14,
                child: _MapCircleButton(
                  tooltip: 'เปลี่ยนรูปแบบแผนที่และเลเยอร์',
                  icon: Icons.layers_outlined,
                  badgeDot: _mapStyle != AppMapStyle.friendly,
                  onTap: _openMapLayerSheet,
                ),
              ),

            // 4-6. รวมกลุ่มด้านล่าง (ความหนาแน่น + เครดิตแผนที่ + ปุ่มซูม/GPS + การ์ดสรุป)
            // ซ้อนใน Column เดียวกันเพื่อไม่ให้ทับกันหรือขาดหาย และซ่อนทั้งหมดขณะกำลังพิมพ์ค้นหา
            if (!isTypingSearch)
              Positioned(
                left: 14,
                right: 14,
                bottom: kNavBarSpace,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // ด้านซ้าย: แถบความหนาแน่น + ป้ายเครดิตแผนที่
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_showDensityHeatmap) ...[
                                DensityGradientLegend(caseCount: strays.length),
                                const SizedBox(height: 6),
                              ],
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _mapStyle.attribution,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        // ด้านขวา: ปุ่มซูม +/- และ ปุ่มตำแหน่งฉัน
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.14),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  InkWell(
                                    borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(24)),
                                    onTap: () => _zoomBy(1.0),
                                    child: const SizedBox(
                                      width: 44,
                                      height: 40,
                                      child: Icon(Icons.add,
                                          size: 22, color: Color(0xFF3C4043)),
                                    ),
                                  ),
                                  const SizedBox(
                                    width: 24,
                                    child: Divider(
                                        height: 1, color: Color(0xFFE8EAED)),
                                  ),
                                  InkWell(
                                    borderRadius: const BorderRadius.vertical(
                                        bottom: Radius.circular(24)),
                                    onTap: () => _zoomBy(-1.0),
                                    child: const SizedBox(
                                      width: 44,
                                      height: 40,
                                      child: Icon(Icons.remove,
                                          size: 22, color: Color(0xFF3C4043)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            _MapCircleButton(
                              tooltip: 'ตำแหน่งปัจจุบันของฉัน',
                              icon: Icons.my_location,
                              iconColor: _store.hasRealLocation
                                  ? _googleBlue
                                  : const Color(0xFF3C4043),
                              loading: _locating,
                              onTap: () => _locate(silent: false),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (selectedFoundation != null) ...[
                      const SizedBox(height: 10),
                      _FoundationPreviewCard(
                        foundation: selectedFoundation,
                        onClose: () =>
                            setState(() => _selectedFoundation = null),
                      ),
                    ] else if (activeStray != null) ...[
                      const SizedBox(height: 10),
                      _StrayCard(
                        report: activeStray,
                        currentIndex: activeStrayIndex,
                        totalCount: strays.length,
                        onPrev: strays.length > 1
                            ? () {
                                final prev =
                                    (activeStrayIndex - 1 + strays.length) %
                                        strays.length;
                                _focusStray(strays[prev]);
                              }
                            : null,
                        onNext: strays.length > 1
                            ? () {
                                final next =
                                    (activeStrayIndex + 1) % strays.length;
                                _focusStray(strays[next]);
                              }
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildFloatingSearchBar() {
    return Material(
      key: const ValueKey('map_floating_search_bar'),
      color: Colors.white,
      elevation: 4,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(28),
      child: SizedBox(
        height: 50,
        child: Row(
          children: [
            // ปุ่มซ้ายคงที่ชนิด Widget เดิมตลอด (ไม่ใช้ Focusable widget เพื่อไม่ให้แย่งโฟกัส TextField บน Web)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_searchFocused) {
                  _searchFocus.unfocus();
                } else {
                  _searchFocus.requestFocus();
                }
              },
              child: SizedBox(
                width: 46,
                height: 50,
                child: Icon(
                  _searchFocused ? Icons.arrow_back : Icons.search,
                  color: const Color(0xFF5F6368),
                  size: 22,
                ),
              ),
            ),
            Expanded(
              key: const ValueKey('map_search_expanded'),
              child: TextField(
                key: const ValueKey('map_search_textfield'),
                controller: _searchCtrl,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                onChanged: (v) {
                  setState(() {
                    _query = v;
                    if (v.trim().isEmpty) {
                      _aiResult = null;
                      _aiSearching = false;
                    }
                  });
                },
                onSubmitted: (_) => _runGeminiSearch(),
                style: const TextStyle(fontSize: 14, color: AppColors.brown),
                decoration: const InputDecoration(
                  hintText: 'ค้นหาสัตว์ อาการ หรือถาม Gemini AI...',
                  hintStyle: TextStyle(color: Color(0xFF70757A), fontSize: 14),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            // กลุ่มปุ่มด้านขวาแยกไว้ใน Row ย่อยเพื่อไม่เปลี่ยนโครงสร้าง/จำนวนลูกของ Row หลักรอบ TextField
            Row(
              key: const ValueKey('map_search_trailing'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_aiSearching)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: _googleBlue,
                      ),
                    ),
                  )
                else if (_query.isNotEmpty) ...[
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _runGeminiSearch,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.auto_awesome,
                        size: 19,
                        color: _googleBlue,
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _clearSearch,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.close,
                        size: 18,
                        color: Color(0xFF5F6368),
                      ),
                    ),
                  ),
                ],
                if (!_searchFocused)
                  Padding(
                    padding: const EdgeInsets.only(left: 2, right: 6),
                    child: Badge(
                      isLabelVisible: _activeFilterCount > 0,
                      label: Text('$_activeFilterCount'),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _openFilterSheet,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _activeFilterCount > 0
                                ? _googleBlue
                                : const Color(0xFFF1F3F4),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.tune,
                            size: 19,
                            color: _activeFilterCount > 0
                                ? Colors.white
                                : const Color(0xFF3C4043),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAiSummaryBanner(GeminiSearchResult ai) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _googleBlue.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome, size: 16, color: _googleBlue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ai.summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.brown,
              ),
            ),
          ),
          InkWell(
            onTap: _clearSearch,
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.close, size: 16, color: AppColors.muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchOverlayPanel(
    List<StrayReport> strays,
    List<Foundation> foundations,
  ) {
    final maxH = (MediaQuery.sizeOf(context).height -
            MediaQuery.viewInsetsOf(context).bottom -
            MediaQuery.paddingOf(context).top -
            96)
        .clamp(120.0, 340.0);

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            // ปุ่มเรียก Gemini AI วิเคราะห์คำค้นหา
            ListTile(
              dense: true,
              leading: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F0FE),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _aiSearching
                    ? const Padding(
                        padding: EdgeInsets.all(8),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _googleBlue,
                        ),
                      )
                    : const Icon(Icons.auto_awesome,
                        size: 18, color: _googleBlue),
              ),
              title: Text(
                _aiSearching
                    ? 'Gemini AI กำลังวิเคราะห์คำค้นหา...'
                    : 'ค้นหาอัจฉริยะด้วย Gemini AI: "${_query.trim()}"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _googleBlue,
                ),
              ),
              subtitle: _aiResult != null &&
                      _aiResult!.query.toLowerCase() ==
                          _query.trim().toLowerCase()
                  ? Text(
                      _aiResult!.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, color: AppColors.brown),
                    )
                  : const Text(
                      'แตะหรือกดปุ่มค้นหาบนแป้นพิมพ์เพื่อให้ AI ช่วยจับคู่สัตว์/อาการ/มูลนิธิ',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
              onTap: _aiSearching ? null : _runGeminiSearch,
            ),
            if (foundations.isNotEmpty || strays.isNotEmpty)
              const Divider(height: 1, color: AppColors.border),
            for (final f in foundations.take(3))
              ListTile(
                dense: true,
                leading: const CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(0xFFE8F0FE),
                  child: Icon(Icons.home_work_outlined,
                      size: 16, color: _googleBlue),
                ),
                title: Text(
                  f.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'มูลนิธิ · ห่าง ${formatDistance(_store.distanceTo(f.location))}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
                onTap: () {
                  _searchFocus.unfocus();
                  _focusFoundation(f);
                },
              ),
            for (final s in strays.take(6))
              ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: pinColor(s.status).withValues(alpha: 0.16),
                  child: Icon(Icons.pets, size: 16, color: pinColor(s.status)),
                ),
                title: Text(
                  s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${s.status.label} · ห่าง ${formatDistance(_store.distanceTo(s.location))}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
                onTap: () {
                  _searchFocus.unfocus();
                  _focusStray(s);
                },
              ),
            if (!_aiSearching && strays.isEmpty && foundations.isEmpty)
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'ไม่พบรายการที่ตรงตรงตัว ลองกด "ค้นหาอัจฉริยะด้วย Gemini AI" ด้านบนได้เลยครับ',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChipsRow() {
    final isAllClear = _typeFilter == null && _statusFilters.isEmpty;
    final hasUrgent = _statusFilters.contains(StrayStatus.urgent);
    final hasInjured = _statusFilters.contains(StrayStatus.injured);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _FloatingFilterPill(
            icon: Icons.gradient,
            iconColor: const Color(0xFFFA7B17),
            label: 'ความหนาแน่น',
            selected: _showDensityHeatmap,
            onTap: () =>
                setState(() => _showDensityHeatmap = !_showDensityHeatmap),
          ),
          const SizedBox(width: 8),
          _FloatingFilterPill(
            icon: Icons.pets_rounded,
            label: 'ทั้งหมด',
            selected: isAllClear,
            onTap: () => setState(() {
              _typeFilter = null;
              _statusFilters.clear();
            }),
          ),
          const SizedBox(width: 8),
          _FloatingFilterPill(
            icon: Icons.pets_outlined,
            iconColor: const Color(0xFF34A853),
            label: 'สุนัข',
            selected: _typeFilter == AnimalType.dog,
            onTap: () => setState(() {
              _typeFilter =
                  _typeFilter == AnimalType.dog ? null : AnimalType.dog;
            }),
          ),
          const SizedBox(width: 8),
          _FloatingFilterPill(
            icon: Icons.favorite_outline,
            iconColor: const Color(0xFFFA7B17),
            label: 'แมว',
            selected: _typeFilter == AnimalType.cat,
            onTap: () => setState(() {
              _typeFilter =
                  _typeFilter == AnimalType.cat ? null : AnimalType.cat;
            }),
          ),
          const SizedBox(width: 8),
          _FloatingFilterPill(
            icon: Icons.emergency_outlined,
            iconColor: const Color(0xFFC62828),
            label: 'ฉุกเฉิน',
            selected: hasUrgent,
            onTap: () => setState(() {
              if (hasUrgent) {
                _statusFilters.remove(StrayStatus.urgent);
              } else {
                _statusFilters.add(StrayStatus.urgent);
              }
            }),
          ),
          const SizedBox(width: 8),
          _FloatingFilterPill(
            icon: Icons.healing_outlined,
            iconColor: const Color(0xFFEF5350),
            label: 'บาดเจ็บ',
            selected: hasInjured,
            onTap: () => setState(() {
              if (hasInjured) {
                _statusFilters.remove(StrayStatus.injured);
              } else {
                _statusFilters.add(StrayStatus.injured);
              }
            }),
          ),
          const SizedBox(width: 8),
          _FloatingFilterPill(
            icon: Icons.home_work_outlined,
            iconColor: _googleBlue,
            label: 'มูลนิธิ',
            selected: _showFoundations,
            onTap: () => setState(() {
              _showFoundations = !_showFoundations;
              if (!_showFoundations) _selectedFoundation = null;
            }),
          ),
        ],
      ),
    );
  }
}

class _FloatingFilterPill extends StatelessWidget {
  const _FloatingFilterPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _googleBlue : Colors.white,
      elevation: 3,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? Colors.white
                    : (iconColor ?? const Color(0xFF5F6368)),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : const Color(0xFF3C4043),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapCircleButton extends StatelessWidget {
  const _MapCircleButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.iconColor = const Color(0xFF3C4043),
    this.loading = false,
    this.badgeDot = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final Color iconColor;
  final bool loading;
  final bool badgeDot;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: Colors.white,
            elevation: 4,
            shadowColor: Colors.black26,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: _googleBlue,
                          ),
                        )
                      : Icon(icon, size: 22, color: iconColor),
                ),
              ),
            ),
          ),
          if (badgeDot)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _googleBlue,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MapStyleChoiceTile extends StatelessWidget {
  const _MapStyleChoiceTile({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final AppMapStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        children: [
          Container(
            height: 62,
            width: double.infinity,
            decoration: BoxDecoration(
              color: style.previewColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? _googleBlue : const Color(0xFFDADCE0),
                width: selected ? 2.5 : 1.2,
              ),
            ),
            child: Icon(
              style.icon,
              size: 28,
              color: style == AppMapStyle.satellite
                  ? Colors.white
                  : (selected ? _googleBlue : AppColors.brown),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            style.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? _googleBlue : AppColors.brown,
            ),
          ),
          Text(
            style.subtitle,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

/// หมุดทรงหยดน้ำสไตล์ Google Maps พร้อมขอบขาวและไอคอนตรงกลาง
class _GooglePlacePin extends StatelessWidget {
  const _GooglePlacePin({
    required this.color,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = isSelected ? 46.0 : 36.0;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            CustomPaint(
              size: Size(size, size),
              painter: _GooglePinPainter(color: color, isSelected: isSelected),
            ),
            Padding(
              padding: EdgeInsets.only(top: size * 0.16),
              child: Icon(
                icon,
                size: isSelected ? 19 : 15,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GooglePinPainter extends CustomPainter {
  _GooglePinPainter({required this.color, required this.isSelected});
  final Color color;
  final bool isSelected;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(w / 2, h)
      ..cubicTo(w * 0.12, h * 0.62, w * 0.06, h * 0.44, w * 0.06, h * 0.34)
      ..arcToPoint(
        Offset(w * 0.94, h * 0.34),
        radius: Radius.circular(w * 0.44),
        clockwise: true,
      )
      ..cubicTo(w * 0.94, h * 0.44, w * 0.88, h * 0.62, w / 2, h)
      ..close();

    canvas.drawShadow(
      path,
      Colors.black.withValues(alpha: isSelected ? 0.45 : 0.3),
      isSelected ? 6 : 3.5,
      true,
    );

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 2.8 : 2.0;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _GooglePinPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isSelected != isSelected;
}

class _StrayCard extends StatelessWidget {
  const _StrayCard({
    required this.report,
    required this.currentIndex,
    required this.totalCount,
    this.onPrev,
    this.onNext,
  });

  final StrayReport report;
  final int currentIndex;
  final int totalCount;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final dist = AppStore.instance.distanceTo(report.location);
    final badgeCol = pinColor(report.status);
    final photoCount = report.allImages.isNotEmpty
        ? report.allImages.length
        : report.allImageUrls.length;

    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showStrayDetail(context, report),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: photoCount > 0
                        ? () => showFullScreenGallery(
                              context,
                              bytesList: report.allImages,
                              imageUrls: report.allImageUrls,
                              title: report.title,
                              subtitle:
                                  'ห่าง ${formatDistance(dist)} · ${timeAgo(report.reportedAt)}',
                              badges: [
                                report.typeLabel,
                                report.status.label,
                                report.caseStatusLabel,
                              ],
                              description: report.symptoms.isNotEmpty
                                  ? 'อาการเบื้องต้น: ${report.symptoms}'
                                  : '',
                            )
                        : null,
                    child: Stack(
                      children: [
                        PhotoBox(
                          bytes: report.primaryImage,
                          imageUrl: report.primaryImageUrl,
                          width: 58,
                          height: 58,
                          radius: 14,
                        ),
                        if (photoCount > 1)
                          Positioned(
                            right: 3,
                            bottom: 3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$photoCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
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
                                report.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: AppColors.brown,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: badgeCol.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                report.status.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: badgeCol,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: report.isHelped
                                    ? const Color(0xFFDCF5E3)
                                    : (report.isInProgress
                                        ? const Color(0xFFFFF3C4)
                                        : const Color(0xFFE8F0FE)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                report.caseStatusLabel,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: report.isHelped
                                      ? const Color(0xFF1E7E34)
                                      : AppColors.brown,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'ห่าง ${formatDistance(dist)} · ${timeAgo(report.reportedAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11.5, color: AppColors.muted),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (totalCount > 1) ...[
                    _MiniIconBtn(icon: Icons.chevron_left, onTap: onPrev),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '${currentIndex + 1}/$totalCount',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    _MiniIconBtn(icon: Icons.chevron_right, onTap: onNext),
                  ],
                  const Spacer(),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      foregroundColor: AppColors.brown,
                      side: const BorderSide(color: Color(0xFFDADCE0)),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => showStrayDetail(context, report),
                    child: const Text('ดูเคส',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      backgroundColor: _googleBlue,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => MapLauncher.showNavigationSheet(
                      context,
                      title: report.title,
                      location: report.location,
                    ),
                    icon: const Icon(Icons.directions, size: 16),
                    label: const Text('นำทาง',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FoundationPreviewCard extends StatelessWidget {
  const _FoundationPreviewCard({
    required this.foundation,
    required this.onClose,
  });

  final Foundation foundation;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final dist = AppStore.instance.distanceTo(foundation.location);
    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F0FE),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.home_work_rounded,
                      color: _googleBlue, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        foundation.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: AppColors.brown,
                        ),
                      ),
                      Text(
                        '${formatDistance(dist)} · ${foundation.address}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: onClose,
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TagChip(
                    foundation.readinessLabel,
                    color: foundation.isReady
                        ? const Color(0xFFDCF5E3)
                        : const Color(0xFFFFE4C4),
                  ),
                ),
                const SizedBox(width: 6),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    foregroundColor: AppColors.brown,
                    side: const BorderSide(color: Color(0xFFDADCE0)),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => openChatWithFoundation(context, foundation),
                  icon: const Icon(Icons.chat_bubble_outline, size: 15),
                  label: const Text('แชท',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 6),
                IconButton.outlined(
                  tooltip: foundation.phone.isNotEmpty
                      ? 'โทรหา ${foundation.name} (${foundation.phone})'
                      : 'โทรหามูลนิธิ',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(36, 36),
                    maximumSize: const Size(36, 36),
                    padding: EdgeInsets.zero,
                    foregroundColor: const Color(0xFF1E7E34),
                    side: const BorderSide(color: Color(0xFFDADCE0)),
                  ),
                  onPressed: () => PhoneLauncher.call(
                    context,
                    foundation.phone,
                    contactName: foundation.name,
                  ),
                  icon: const Icon(Icons.call_outlined, size: 16),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    backgroundColor: _googleBlue,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => MapLauncher.showNavigationSheet(
                    context,
                    title: foundation.name,
                    location: foundation.location,
                  ),
                  icon: const Icon(Icons.directions, size: 15),
                  label: const Text('นำทาง',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniIconBtn extends StatelessWidget {
  const _MiniIconBtn({required this.icon, this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F3F4),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Icon(icon, size: 18, color: const Color(0xFF3C4043)),
      ),
    );
  }
}

void showStrayDetail(BuildContext context, StrayReport r) {
  final store = AppStore.instance;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cream,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => ListenableBuilder(
      listenable: store,
      builder: (ctx, _) {
        final current =
            store.strays.where((s) => s.id == r.id).firstOrNull ?? r;
        final knnFoundations = store.knnFoundationsNear(
          current.location,
          k: 3,
        );
        final me = store.currentUser;
        final canUpdateCaseStatus = me != null &&
            (me.role == UserRole.admin ||
                me.role == UserRole.foundation ||
                me.id == current.reportedByUid);

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  MultiPhotoCarousel(
                    bytesList: current.allImages,
                    imageUrls: current.allImageUrls,
                    height: 205,
                    radius: 16,
                    title: current.title,
                    subtitle:
                        'ห่าง ${formatDistance(store.distanceTo(current.location))} · แจ้งเมื่อ ${timeAgo(current.reportedAt)}',
                    badges: [
                      current.typeLabel,
                      current.status.label,
                      current.caseStatusLabel,
                      if (current.age.isNotEmpty) 'อายุ: ${current.age}',
                      if (current.coatColor.isNotEmpty) 'สี${current.coatColor}',
                      if (current.bodySize.isNotEmpty) 'ขนาด${current.bodySize}',
                    ],
                    description: [
                      if (current.symptoms.isNotEmpty)
                        'อาการเบื้องต้น: ${current.symptoms}',
                      if (current.status.isRedCase &&
                          current.assignedFoundationName.isNotEmpty)
                        'ส่งเคสไปยัง: ${current.assignedFoundationName}',
                    ].join(' · '),
                  ),
                  const SizedBox(height: 14),
                  Text(current.title,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    TagChip(current.typeLabel),
                    TagChip(current.status.label,
                        color: pinColor(current.status).withValues(alpha: 0.25)),
                    TagChip(
                      current.caseStatusLabel,
                      color: current.isHelped
                          ? const Color(0xFFDCF5E3)
                          : (current.isInProgress
                              ? const Color(0xFFFFF3C4)
                              : const Color(0xFFE8F0FE)),
                    ),
                    if (current.careOutcomeLabel.isNotEmpty)
                      TagChip(
                        current.careOutcomeLabel,
                        color: current.isListedForAdoption
                            ? AppColors.pink
                            : (current.isAtFoundation
                                ? const Color(0xFFD6E8ED)
                                : AppColors.beige),
                      ),
                    TagChip(
                        'ห่าง ${formatDistance(store.distanceTo(current.location))}'),
                    if (current.age.isNotEmpty)
                      TagChip('อายุ: ${current.age}', color: AppColors.beige),
                    if (current.coatColor.isNotEmpty)
                      TagChip('สี${current.coatColor}',
                          color: AppColors.yellow),
                    if (current.bodySize.isNotEmpty)
                      TagChip('ขนาด${current.bodySize}',
                          color: const Color(0xFFD6E8ED)),
                    if (current.sex.isNotEmpty && current.sex != 'ไม่ระบุ')
                      TagChip(
                        current.sex == 'ผู้' || current.sex == 'เมีย'
                            ? 'เพศ${current.sex}'
                            : current.sex,
                        color: AppColors.beige,
                      ),
                  ]),
                  if (current.pattern.isNotEmpty ||
                      current.furLength.isNotEmpty ||
                      current.earType.isNotEmpty ||
                      current.tailType.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'ลักษณะเพิ่มเติม: ${[
                        if (current.pattern.isNotEmpty) current.pattern,
                        if (current.furLength.isNotEmpty) current.furLength,
                        if (current.earType.isNotEmpty) current.earType,
                        if (current.tailType.isNotEmpty) current.tailType,
                      ].join(' · ')}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                  if (current.symptoms.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text('อาการเบื้องต้น: ${current.symptoms}'),
                  ],
                  if (current.status.isRedCase &&
                      current.assignedFoundationName.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEAEA),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.send_outlined,
                              size: 15, color: Color(0xFFEA4335)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'ส่งเคสเร่งด่วนไปยัง: ${current.assignedFoundationName} (ใกล้ที่สุด)'
                              '${current.handledByName.isNotEmpty ? ' · รับเคสโดย ${current.handledByName}' : ''}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFB3261E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (current.caseNote.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'บันทึกจากมูลนิธิ: ${current.caseNote}',
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.brown),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    'แจ้งเมื่อ ${timeAgo(current.reportedAt)} · ยืนยันพบแล้ว ${current.confirmCount} ครั้ง'
                    '${current.lastVerifiedAt != null ? ' (อัปเดตล่าสุด ${timeAgo(current.lastVerifiedAt!)})' : ''}',
                    style:
                        const TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),

                  // Crowdsourcing: ยืนยันข้อมูล / อัปเดตสถานะเคสร่วมกัน (สไลด์ 2.1)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          foregroundColor: AppColors.brown,
                          side: const BorderSide(color: AppColors.border),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () async {
                          final err =
                              await store.confirmStrayReport(current.id);
                          if (ctx.mounted) {
                            showSnack(
                              ctx,
                              err ??
                                  'ขอบคุณที่ช่วยยืนยันข้อมูลล่าสุด (ลดข้อมูลล้าสมัย)',
                            );
                          }
                        },
                        icon: const Icon(Icons.verified_outlined, size: 17),
                        label: const Text(
                          'ยืนยันว่ายังพบอยู่ (+1)',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                      if (canUpdateCaseStatus)
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () =>
                              _openCaseAndAnimalStatusDialog(ctx, store, current),
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2EAC7),
                              borderRadius: BorderRadius.circular(20),
                              border:
                                  Border.all(color: const Color(0xFFC5D49B)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.sync,
                                    size: 16, color: AppColors.brown),
                                SizedBox(width: 6),
                                Text(
                                  'อัปเดตสถานะเคส/สัตว์',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.brown,
                                  ),
                                ),
                                SizedBox(width: 2),
                                Icon(Icons.arrow_drop_down,
                                    size: 18, color: AppColors.brown),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _googleBlue,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => MapLauncher.showNavigationSheet(
                      ctx,
                      title: current.title,
                      location: current.location,
                    ),
                    icon: const Icon(Icons.directions),
                    label: const Text('นำทางไปยังจุดที่พบ (Google / Apple Maps)'),
                  ),

                  // KNN Top-3 มูลนิธิใกล้เคียง + พิจารณาความพร้อม/ทรัพยากร (สไลด์ 2.2 & 2.3)
                  if (knnFoundations.isNotEmpty) ...[
                    const Divider(height: 28),
                    const Text(
                      'มูลนิธิที่ใกล้ที่สุด',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    for (final m in knnFoundations)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor: const Color(0xFFE8F0FE),
                                    child: Text(
                                      '#${m.rank}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: _googleBlue,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.foundation.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5),
                                        ),
                                        Text(
                                          'ห่าง ${formatDistance(m.distanceMeters)} · ${m.foundation.readinessLabel}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'แชทประสานงานกับมูลนิธิ',
                                    icon: const Icon(Icons.chat_bubble_outline,
                                        size: 20, color: AppColors.berry),
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      openChatWithFoundation(
                                        context,
                                        m.foundation,
                                        contextTitle:
                                            'ประสานงานเคส: ${current.title}',
                                      );
                                    },
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: m.foundation.phone.isNotEmpty
                                        ? 'โทรหา ${m.foundation.name} (${m.foundation.phone})'
                                        : 'โทรหามูลนิธิ',
                                    icon: const Icon(Icons.call_outlined,
                                        size: 20, color: Color(0xFF1E7E34)),
                                    onPressed: () => PhoneLauncher.call(
                                      ctx,
                                      m.foundation.phone,
                                      contactName: m.foundation.name,
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'นำทางไปมูลนิธิ',
                                    icon: const Icon(Icons.directions_outlined,
                                        size: 20, color: _googleBlue),
                                    onPressed: () =>
                                        MapLauncher.showNavigationSheet(
                                      ctx,
                                      title: m.foundation.name,
                                      location: m.foundation.location,
                                    ),
                                  ),
                                ],
                              ),
                              if (m.foundation.resourceNote.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'ทรัพยากร: ${m.foundation.resourceNote}',
                                  style: const TextStyle(
                                      fontSize: 11, color: AppColors.muted),
                                ),
                              ],
                              // ส่งเคสเฉพาะเคสสีแดง (บาดเจ็บ / ฉุกเฉิน) ที่ยังไม่ปิดเคสไปยังมูลนิธิใกล้สุดอันดับ 1 เท่านั้น
                              if (current.status.isRedCase &&
                                  !current.isHelped &&
                                  m.rank == 1) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(0, 34),
                                          foregroundColor: current
                                                      .assignedFoundationId ==
                                                  m.foundation.id
                                              ? const Color(0xFF1E7E34)
                                              : const Color(0xFFEA4335),
                                          side: BorderSide(
                                            color:
                                                current.assignedFoundationId ==
                                                        m.foundation.id
                                                    ? const Color(0xFF34A853)
                                                    : const Color(0xFFEA4335),
                                          ),
                                          shape: const StadiumBorder(),
                                        ),
                                        onPressed:
                                            current.assignedFoundationId ==
                                                    m.foundation.id
                                                ? null
                                                : () async {
                                                    final err = await store
                                                        .assignStrayToFoundation(
                                                      current.id,
                                                      m.foundation,
                                                    );
                                                    if (ctx.mounted) {
                                                      showSnack(
                                                        ctx,
                                                        err ??
                                                            'ส่งเคสเร่งด่วนไปยัง ${m.foundation.name} (ใกล้ที่สุด) แล้ว',
                                                      );
                                                    }
                                                  },
                                        icon: Icon(
                                          current.assignedFoundationId ==
                                                  m.foundation.id
                                              ? Icons.check_circle_outline
                                              : Icons.send_outlined,
                                          size: 15,
                                        ),
                                        label: Text(
                                          current.assignedFoundationId ==
                                                  m.foundation.id
                                              ? 'ส่งเคสเร่งด่วนให้มูลนิธินี้แล้ว'
                                              : 'ส่งเคสเร่งด่วนให้มูลนิธิใกล้สุดนี้',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// ใช้ในหน้าอื่นเพื่อแปลงระยะทางจากผู้ใช้
String distanceText(LatLng p) =>
    formatDistance(AppStore.instance.distanceTo(p));

Future<void> _openCaseAndAnimalStatusDialog(
  BuildContext context,
  AppStore store,
  StrayReport report,
) async {
  var selectedCaseStatus = report.caseStatus;
  var selectedAnimalStatus = report.status;
  final noteCtrl = TextEditingController(text: report.caseNote);

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: const Text('อัปเดตสถานะเคสและสภาพสัตว์'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'สถานะการช่วยเหลือเคส',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final entry in const [
                    ('open', 'รอการช่วยเหลือ'),
                    ('in_progress', 'กำลังเข้าช่วยเหลือ'),
                    ('helped', 'ช่วยเหลือแล้ว'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                      selected: selectedCaseStatus == entry.$1,
                      selectedColor: const Color(0xFFDDE7C7),
                      onSelected: (_) => setDialogState(() {
                        selectedCaseStatus = entry.$1;
                        if (entry.$1 == 'helped') {
                          selectedAnimalStatus = StrayStatus.normal;
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'สถานะของสัตว์ปัจจุบัน',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in StrayStatus.values)
                    ChoiceChip(
                      avatar: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: pinColor(s),
                          shape: BoxShape.circle,
                        ),
                      ),
                      label: Text(s.shortLabel,
                          style: const TextStyle(fontSize: 12)),
                      selected: selectedAnimalStatus == s,
                      selectedColor: pinColor(s).withValues(alpha: 0.25),
                      onSelected: (_) =>
                          setDialogState(() => selectedAnimalStatus = s),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'บันทึกเพิ่มเติม (ไม่บังคับ)',
                  hintText: 'เช่น ทำแผลและดูแลเรียบร้อยแล้ว',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 42)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('บันทึก'),
          ),
        ],
      ),
    ),
  );

  final noteText = noteCtrl.text.trim();
  noteCtrl.dispose();
  if (confirmed != true || !context.mounted) return;

  final err = await store.updateStrayCaseStatus(
    report.id,
    selectedCaseStatus,
    caseNote: noteText,
    animalStatus: selectedAnimalStatus,
  );
  if (context.mounted) {
    showSnack(
      context,
      err ??
          'อัปเดตสถานะเรียบร้อย · สภาพสัตว์: ${selectedAnimalStatus.label}',
    );
  }
}
