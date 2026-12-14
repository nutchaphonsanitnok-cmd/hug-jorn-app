import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/geocoding_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../utils/haversine.dart';
import '../widgets/common.dart';
import '../widgets/map_style.dart';
import 'home_shell.dart';
import 'map_screen.dart' show statusColor;

/// หน้าแจ้งพบสัตว์จรจัด (UC1)
/// หมายเหตุ: การแจ้งประกาศสัตว์เลี้ยงหายรวมอยู่ในแท็บ "ตามหา" (LostPetScreen -> AddLostPetScreen)
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, this.onSaved});
  final VoidCallback? onSaved;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 4),
            child: ScreenHeader(
              title: 'แจ้งพบสัตว์จรจัด',
              subtitle: 'ช่วยกันแจ้งพิกัดและอาการเพื่อให้น้อง ๆ ได้รับความช่วยเหลือ',
            ),
          ),
          Expanded(
            child: StrayReportForm(onSaved: onSaved),
          ),
        ],
      ),
    );
  }
}

// =====================================================================
// UC1: เพิ่มตำแหน่งสัตว์จรจัด
// =====================================================================
class StrayReportForm extends StatefulWidget {
  const StrayReportForm({super.key, this.onSaved});
  final VoidCallback? onSaved;

  @override
  State<StrayReportForm> createState() => _StrayReportFormState();
}

class _StrayReportFormState extends State<StrayReportForm> {
  final _store = AppStore.instance;
  final _map = MapController();
  final _desc = TextEditingController();
  final _symptoms = TextEditingController();
  final _otherTypeCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _coatColorCtrl = TextEditingController();
  final _patternCtrl = TextEditingController();
  final _furLengthCtrl = TextEditingController();
  final _earTypeCtrl = TextEditingController();
  final _tailTypeCtrl = TextEditingController();
  bool _mapReady = false;

  late LatLng _pin = _store.userLocation;
  bool _pinConfirmed = false;
  bool _draggingMap = false;
  bool _locating = false;
  bool _loadingAddress = false;
  PlaceSuggestion? _pinPlace;
  Timer? _geocodeDebounce;
  AnimalType _type = AnimalType.dog;
  String _sexChip = '';
  String _bodySize = '';
  bool _ageUnknown = false;
  StrayStatus? _status;
  List<Uint8List> _images = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  Future<void> _initLocation() async {
    if (_store.hasRealLocation) {
      _pin = _store.userLocation;
      _scheduleReverseGeocode(_pin);
      return;
    }
    setState(() => _locating = true);
    final loc = await LocationService.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (loc != null) {
      _store.setUserLocation(loc);
      if (!_pinConfirmed) {
        setState(() => _pin = loc);
        if (_mapReady) _map.move(loc, 16.5);
      }
      _scheduleReverseGeocode(_pin);
    } else {
      _scheduleReverseGeocode(_pin);
    }
  }

  void _scheduleReverseGeocode(LatLng target) {
    _geocodeDebounce?.cancel();
    setState(() => _loadingAddress = true);
    _geocodeDebounce = Timer(const Duration(milliseconds: 550), () async {
      final res = await GeocodingService.reverseGeocode(target);
      if (!mounted) return;
      setState(() {
        _loadingAddress = false;
        _pinPlace = res;
      });
    });
  }

  @override
  void dispose() {
    _geocodeDebounce?.cancel();
    for (final c in [
      _desc,
      _symptoms,
      _otherTypeCtrl,
      _ageCtrl,
      _coatColorCtrl,
      _patternCtrl,
      _furLengthCtrl,
      _earTypeCtrl,
      _tailTypeCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    final loc = await LocationService.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (loc == null) {
      showSnack(context, 'ไม่สามารถระบุพิกัด GPS ได้ กรุณาลากแผนที่เพื่อเลือกตำแหน่งแทน');
      return;
    }
    _store.setUserLocation(loc);
    setState(() {
      _pin = loc;
      _pinConfirmed = false;
    });
    if (_mapReady) _map.move(loc, 17);
    _scheduleReverseGeocode(loc);
  }

  Future<void> _openFullScreenPicker() async {
    final result = await Navigator.of(context).push<({LatLng pin, PlaceSuggestion? place})>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => FullScreenLocationPickerPage(
          initialPin: _pin,
          initialPlace: _pinPlace,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _pin = result.pin;
      _pinPlace = result.place ?? _pinPlace;
      _pinConfirmed = true;
    });
    if (_mapReady) _map.move(result.pin, 17);
    if (result.place == null) {
      _scheduleReverseGeocode(result.pin);
    }
  }

  void _reset() {
    for (final c in [
      _desc,
      _symptoms,
      _otherTypeCtrl,
      _ageCtrl,
      _coatColorCtrl,
      _patternCtrl,
      _furLengthCtrl,
      _earTypeCtrl,
      _tailTypeCtrl,
    ]) {
      c.clear();
    }
    setState(() {
      _pin = _store.userLocation;
      _pinConfirmed = false;
      _type = AnimalType.dog;
      _sexChip = '';
      _bodySize = '';
      _ageUnknown = false;
      _status = null;
      _images = [];
    });
  }

  Future<void> _save() async {
    // ตรวจสอบความครบถ้วนของข้อมูล (Form Validation ตามหัวข้อ 3.4.1)
    final errors = <String>[
      if (!_pinConfirmed) 'ยืนยันตำแหน่งบนแผนที่',
      if (_images.isEmpty) 'อัปโหลดรูปภาพอย่างน้อย 1 รูป',
      if (_desc.text.trim().isEmpty) 'ระบุลักษณะของสัตว์',
      if (_status == null) 'เลือกสถานะ/ระดับความรุนแรง',
    ];
    if (errors.isNotEmpty) {
      showSnack(context, 'กรุณา${errors.join(', ')}');
      return;
    }

    setState(() => _saving = true);
    // เฉพาะเคสสีแดง (บาดเจ็บ / ฉุกเฉิน) ให้ส่งไปยังมูลนิธิที่ใกล้ที่สุด 1 แห่งอัตโนมัติ
    Foundation? nearestFoundation;
    if (_status!.isRedCase) {
      final nearest = _store.knnFoundationsNear(_pin, k: 1);
      if (nearest.isNotEmpty) {
        nearestFoundation = nearest.first.foundation;
      }
    }
    final err = await _store.addStray(StrayReport(
      id: _store.newId('s'),
      type: _type,
      otherAnimalType:
          _type == AnimalType.other ? _otherTypeCtrl.text.trim() : '',
      description: _desc.text.trim(),
      symptoms: _symptoms.text.trim(),
      age: AgeInputRow.resolve(_ageUnknown, _ageCtrl.text),
      sex: SexSelector.resolve(_sexChip, emptyFallback: 'ไม่ทราบ'),
      bodySize: _bodySize,
      coatColor: _coatColorCtrl.text.trim(),
      pattern: _patternCtrl.text.trim(),
      furLength: _furLengthCtrl.text.trim(),
      earType: _earTypeCtrl.text.trim(),
      tailType: _tailTypeCtrl.text.trim(),
      status: _status!,
      location: _pin,
      reportedAt: DateTime.now(),
      assignedFoundationId: nearestFoundation?.id ?? '',
      assignedFoundationName: nearestFoundation?.name ?? '',
      image: _images.first,
      images: List<Uint8List>.unmodifiable(_images),
    ));
    if (!mounted) return;
    setState(() => _saving = false);

    if (err != null) {
      showSnack(context, err);
      return;
    }
    showSnack(
      context,
      nearestFoundation != null
          ? 'บันทึกเคสเร่งด่วนและส่งไปยัง ${nearestFoundation.name} (ใกล้ที่สุด) แล้ว 🐾'
          : 'บันทึกตำแหน่งสัตว์จรจัดลงฐานข้อมูลสำเร็จ 🐾',
    );
    _reset();
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final distKm = distanceBetween(_store.userLocation, _pin) / 1000.0;
    final distText = distKm < 0.05
        ? '0.0 กม. (ตำแหน่งปัจจุบัน)'
        : '${distKm.toStringAsFixed(1)} กม. จากตำแหน่งปัจจุบัน';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, kNavBarSpace),
      children: [
        const FieldLabel('1. ระบุตำแหน่งที่พบ (ลากเลื่อนแผนที่ หรือขยายเต็มจอ)'),
        SizedBox(
          height: 265,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: _pin,
                    initialZoom: 16.5,
                    minZoom: 5,
                    maxZoom: 19,
                    backgroundColor: AppMapStyle.friendly.backgroundColor,
                    interactionOptions: InteractionOptions(
                      flags: _pinConfirmed
                          ? InteractiveFlag.none
                          : InteractiveFlag.all,
                    ),
                    onMapReady: () => _mapReady = true,
                    onTap: (_, latLng) {
                      if (_pinConfirmed) return;
                      _map.move(latLng, _map.camera.zoom);
                      setState(() => _pin = latLng);
                      _scheduleReverseGeocode(latLng);
                    },
                    onPositionChanged: (camera, hasGesture) {
                      if (_pinConfirmed || !hasGesture) return;
                      setState(() {
                        _pin = camera.center;
                        _draggingMap = true;
                      });
                    },
                    onMapEvent: (event) {
                      if (event is MapEventMoveEnd && !_pinConfirmed) {
                        if (_draggingMap) {
                          setState(() => _draggingMap = false);
                        }
                        _scheduleReverseGeocode(_pin);
                      }
                    },
                  ),
                  children: [
                    buildAppTileLayer(AppMapStyle.friendly, context: context),
                    // จุดสีฟ้า + วงรัศมีแสดงตำแหน่ง GPS ปัจจุบันของผู้ใช้ (สไตล์ GrabMaps)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _store.userLocation,
                          width: 96,
                          height: 96,
                          child: const _CurrentLocationBlueMarker(),
                        ),
                      ],
                    ),
                  ],
                ),

                // หมุดสีแดงตรึงกลางแผนที่ — ลากเลื่อนแผนที่ใต้หมุดได้เหมือน GrabMaps
                IgnorePointer(
                  child: Center(
                    child: _CenterDropPin(
                      confirmed: _pinConfirmed,
                      lifting: _draggingMap,
                    ),
                  ),
                ),

                // แท็กสถานะมุมซ้ายบน
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _pinConfirmed
                          ? const Color(0xFF1E7E34).withValues(alpha: 0.92)
                          : Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black12,
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _pinConfirmed
                              ? Icons.lock_outline
                              : Icons.open_with_rounded,
                          size: 14,
                          color: _pinConfirmed ? Colors.white : AppColors.brown,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _pinConfirmed
                              ? 'ล็อกตำแหน่งแล้ว'
                              : 'เลื่อนแผนที่เพื่อปักหมุด',
                          style: TextStyle(
                            color:
                                _pinConfirmed ? Colors.white : AppColors.brown,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ปุ่มขยายเต็มจอ (เปิด GrabMaps-style Fullscreen Picker)
                Positioned(
                  top: 10,
                  right: 10,
                  child: Material(
                    color: Colors.white,
                    elevation: 3,
                    shadowColor: Colors.black26,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _openFullScreenPicker,
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.fullscreen_rounded,
                                size: 16, color: Color(0xFF1A73E8)),
                            SizedBox(width: 4),
                            Text(
                              'ขยายเต็มจอ',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1A73E8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // ปุ่ม GPS ตำแหน่งปัจจุบัน + ซูม +/- มุมขวาล่าง
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: Colors.white,
                        elevation: 2,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _useCurrentLocation,
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: _locating
                                ? const Padding(
                                    padding: EdgeInsets.all(9),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF1A73E8),
                                    ),
                                  )
                                : Icon(
                                    Icons.my_location,
                                    size: 18,
                                    color: _store.hasRealLocation
                                        ? const Color(0xFF1A73E8)
                                        : AppColors.brown,
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(18)),
                              onTap: () {
                                if (!_mapReady) return;
                                _map.move(_map.camera.center,
                                    (_map.camera.zoom + 1).clamp(5.0, 19.0));
                              },
                              child: const SizedBox(
                                width: 34,
                                height: 30,
                                child: Icon(Icons.add, size: 18),
                              ),
                            ),
                            const SizedBox(
                              width: 20,
                              child:
                                  Divider(height: 1, color: Color(0xFFE8EAED)),
                            ),
                            InkWell(
                              borderRadius: const BorderRadius.vertical(
                                  bottom: Radius.circular(18)),
                              onTap: () {
                                if (!_mapReady) return;
                                _map.move(_map.camera.center,
                                    (_map.camera.zoom - 1).clamp(5.0, 19.0));
                              },
                              child: const SizedBox(
                                width: 34,
                                height: 30,
                                child: Icon(Icons.remove, size: 18),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        // การ์ดแสดงชื่อสถานที่และตำแหน่งปัจจุบันใต้แผนที่ (สไตล์ GrabMaps)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _pinConfirmed
                  ? const Color(0xFF1E7E34).withValues(alpha: 0.45)
                  : AppColors.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: _pinConfirmed
                          ? const Color(0xFFDCF5E3)
                          : const Color(0xFFFFEBEE),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.location_on,
                      size: 20,
                      color: _pinConfirmed
                          ? const Color(0xFF1E7E34)
                          : const Color(0xFFEA4335),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _loadingAddress
                              ? 'กำลังระบุชื่อสถานที่...'
                              : (_pinPlace?.title ?? 'ตำแหน่งที่ปักหมุด'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.brown,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _pinPlace != null && _pinPlace!.subtitle.isNotEmpty
                              ? '$distText · ${_pinPlace!.subtitle}'
                              : '$distText · พิกัด ${_pin.latitude.toStringAsFixed(5)}, ${_pin.longitude.toStringAsFixed(5)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(40),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        foregroundColor: AppColors.brown,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _openFullScreenPicker,
                      icon: const Icon(Icons.map_outlined, size: 17),
                      label: const Text(
                        'เลือกบนแผนที่เต็มจอ',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(40),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        backgroundColor: _pinConfirmed
                            ? const Color(0xFF1E7E34)
                            : const Color(0xFF00B14F),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () =>
                          setState(() => _pinConfirmed = !_pinConfirmed),
                      icon: Icon(
                        _pinConfirmed
                            ? Icons.check_circle_outline
                            : Icons.pin_drop_outlined,
                        size: 17,
                      ),
                      label: Text(
                        _pinConfirmed ? 'ยืนยันแล้ว (แก้)' : 'ยืนยันตำแหน่งนี้',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const FieldLabel('2. รูปภาพสัตว์จรจัด * (เพิ่มได้สูงสุด 5 รูป)'),
        MultiImagePickBox(
          images: _images,
          label: 'ถ่ายรูป / อัปโหลดรูปภาพสัตว์ (ได้สูงสุด 5 รูป)',
          onChanged: (list) => setState(() => _images = list),
        ),
        const FieldLabel('ประเภทสัตว์'),
        AnimalTypeSelector(
          selected: _type,
          otherController: _otherTypeCtrl,
          onChanged: (t) => setState(() {
            if (t != null) _type = t;
            if (_type != AnimalType.other) _otherTypeCtrl.clear();
          }),
        ),
        const FieldLabel('เพศ'),
        SexSelector(
          selected: _sexChip,
          allowDeselect: true,
          onChanged: (v) => setState(() => _sexChip = v),
        ),
        const FieldLabel('ขนาดลำตัว'),
        BodySizeSelector(
          selected: _bodySize,
          allowDeselect: true,
          onChanged: (v) => setState(() => _bodySize = v),
        ),
        const FieldLabel('อายุ (โดยประมาณ)'),
        AgeInputRow(
          controller: _ageCtrl,
          isUnknown: _ageUnknown,
          onUnknownChanged: (v) => setState(() => _ageUnknown = v),
        ),
        const FieldLabel('สีขน'),
        TextField(
          controller: _coatColorCtrl,
          decoration: const InputDecoration(
            hintText: 'พิมพ์สีขน เช่น น้ำตาลเข้ม, ขาว-ดำ, ส้มสลิด',
          ),
        ),
        const SizedBox(height: 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text(
            'ลักษณะเพิ่มเติม (ลวดลาย / ขน / หู / หาง)',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('ลวดลาย',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _patternCtrl,
              decoration: const InputDecoration(
                hintText: 'เช่น สีล้วน, ลายจุด, ลายเสือ, ถุงเท้าขาว',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('ความยาวขน',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _furLengthCtrl,
              decoration: const InputDecoration(
                hintText: 'เช่น ขนสั้น, ขนยาวฟู, ขนหยิก',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('ลักษณะหู',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _earTypeCtrl,
              decoration: const InputDecoration(
                hintText: 'เช่น หูตั้ง, หูพับ, หูตก, หูแหว่ง',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('ลักษณะหาง',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _tailTypeCtrl,
              decoration: const InputDecoration(
                hintText: 'เช่น หางยาวตรง, หางม้วน, หางกุด',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
        const FieldLabel('ลักษณะเด่น *'),
        TextField(
          controller: _desc,
          decoration: const InputDecoration(
            hintText: 'เช่น ปลอกคอสีแดง, หูแหว่งข้างซ้าย, กระดิ่งที่คอ',
          ),
        ),
        const FieldLabel('อาการของสัตว์'),
        TextField(
          controller: _symptoms,
          maxLines: 2,
          decoration: const InputDecoration(
              hintText: 'เช่น บาดเจ็บ ขาเจ็บ ผอม ขนร่วง อ่อนแรง (ถ้ามี)'),
        ),
        const FieldLabel('ประเมินสภาพสัตว์ / ระดับความเร่งด่วน *'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final s in StrayStatus.values)
              ChoiceChip(
                avatar: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: statusColor(s),
                    shape: BoxShape.circle,
                  ),
                ),
                label: Text(s.label),
                selected: _status == s,
                selectedColor: statusColor(s).withValues(alpha: 0.28),
                onSelected: (_) => setState(() => _status = s),
              ),
          ],
        ),
        const SizedBox(height: 24),
        _FormButtons(onCancel: _reset, onSave: _save, saving: _saving),
      ],
    );
  }
}

class _FormButtons extends StatelessWidget {
  const _FormButtons({
    required this.onCancel,
    required this.onSave,
    this.saving = false,
  });
  final VoidCallback onCancel;
  final VoidCallback onSave;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              foregroundColor: AppColors.brown,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: saving ? null : onCancel,
            child: const Text('ยกเลิก'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: FilledButton(
            onPressed: saving ? null : onSave,
            child: saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : const Text('บันทึก'),
          ),
        ),
      ],
    );
  }
}


/// จุดสีฟ้าพร้อมวงรัศมีแสดงตำแหน่ง GPS ปัจจุบัน (สไตล์ GrabMaps / Google Maps)
class _CurrentLocationBlueMarker extends StatelessWidget {
  const _CurrentLocationBlueMarker();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 92,
          height: 92,
          decoration: BoxDecoration(
            color: const Color(0xFF1A73E8).withValues(alpha: 0.14),
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xFF1A73E8).withValues(alpha: 0.22),
              width: 1,
            ),
          ),
        ),
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: const Color(0xFF1A73E8),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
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
    );
  }
}

/// หมุดปักตำแหน่งกลางจอที่ยกตัวเล็กน้อยขณะลากเลื่อนแผนที่ (สไตล์ GrabMaps)
class _CenterDropPin extends StatelessWidget {
  const _CenterDropPin({
    required this.confirmed,
    required this.lifting,
  });

  final bool confirmed;
  final bool lifting;

  @override
  Widget build(BuildContext context) {
    final pinColor =
        confirmed ? const Color(0xFF1E7E34) : const Color(0xFFEA4335);
    return Transform.translate(
      offset: const Offset(0, -20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            transform: Matrix4.translationValues(0, lifting ? -8 : 0, 0),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.location_on,
                  size: 46,
                  color: pinColor,
                  shadows: const [
                    Shadow(
                      color: Colors.black26,
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                Positioned(
                  top: 11,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: lifting ? 12 : 8,
            height: lifting ? 5 : 4,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: lifting ? 0.18 : 0.30),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ],
      ),
    );
  }
}

/// หน้าเลือกตำแหน่งเต็มจอสไตล์ GrabMaps: ลากเลื่อนแผนที่ใต้หมุด + แสดงตำแหน่งปัจจุบัน + ค้นหาสถานที่ + แสดงชื่อถนน/แขวง/เขต
class FullScreenLocationPickerPage extends StatefulWidget {
  const FullScreenLocationPickerPage({
    super.key,
    required this.initialPin,
    this.initialPlace,
  });

  final LatLng initialPin;
  final PlaceSuggestion? initialPlace;

  @override
  State<FullScreenLocationPickerPage> createState() =>
      _FullScreenLocationPickerPageState();
}

class _FullScreenLocationPickerPageState
    extends State<FullScreenLocationPickerPage> {
  final _store = AppStore.instance;
  final _map = MapController();
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  late LatLng _pin = widget.initialPin;
  PlaceSuggestion? _place;
  PlaceSuggestion? _currentLocPlace;
  List<PlaceSuggestion> _nearbyPlaces = const [];
  List<PlaceSuggestion> _suggestions = const [];

  bool _mapReady = false;
  bool _dragging = false;
  bool _locating = false;
  bool _loadingAddress = false;
  bool _searchingPlaces = false;
  Timer? _geocodeTimer;
  Timer? _searchTimer;

  @override
  void initState() {
    super.initState();
    _place = widget.initialPlace;
    _fetchCurrentLocationAndAddress();
    if (_place == null) {
      _scheduleReverseGeocode(_pin);
    }
  }

  @override
  void dispose() {
    _geocodeTimer?.cancel();
    _searchTimer?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _fetchCurrentLocationAndAddress() async {
    final loc = await LocationService.current();
    if (!mounted) return;
    if (loc != null) {
      _store.setUserLocation(loc);
    }
    final cur = await GeocodingService.reverseGeocode(_store.userLocation);
    if (!mounted) return;
    setState(() => _currentLocPlace = cur);
  }

  void _scheduleReverseGeocode(LatLng target) {
    _geocodeTimer?.cancel();
    setState(() => _loadingAddress = true);
    _geocodeTimer = Timer(const Duration(milliseconds: 450), () async {
      final list = await GeocodingService.nearbyPlaces(target, limit: 3);
      if (!mounted) return;
      setState(() {
        _loadingAddress = false;
        _nearbyPlaces = list;
        _place = list.isNotEmpty
            ? PlaceSuggestion(
                title: list.first.title,
                subtitle: list.first.subtitle,
                location: target,
              )
            : null;
      });
    });
  }

  void _onSearchChanged(String val) {
    _searchTimer?.cancel();
    final clean = val.trim();
    if (clean.isEmpty) {
      setState(() {
        _suggestions = const [];
        _searchingPlaces = false;
      });
      return;
    }
    setState(() => _searchingPlaces = true);
    _searchTimer = Timer(const Duration(milliseconds: 450), () async {
      final list = await GeocodingService.searchPlaces(
        clean,
        bias: _store.userLocation,
      );
      if (!mounted) return;
      setState(() {
        _searchingPlaces = false;
        _suggestions = list;
      });
    });
  }

  Future<void> _goToCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    final loc = await LocationService.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (loc == null) {
      showSnack(context, 'ไม่สามารถระบุพิกัด GPS ปัจจุบันได้');
      return;
    }
    _store.setUserLocation(loc);
    setState(() => _pin = loc);
    if (_mapReady) _map.move(loc, 17);
    _scheduleReverseGeocode(loc);
  }

  void _pickSuggestion(PlaceSuggestion s) {
    _searchFocus.unfocus();
    setState(() {
      _pin = s.location;
      _place = s;
      _suggestions = const [];
      _searchCtrl.text = s.title;
    });
    if (_mapReady) _map.move(s.location, 17);
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final distKm = distanceBetween(_store.userLocation, _pin) / 1000.0;
    final distPrefix = '${distKm.toStringAsFixed(1)} กม.';
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // แผนที่เต็มจอ
          Positioned.fill(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _pin,
                initialZoom: 17,
                minZoom: 5,
                maxZoom: 19,
                backgroundColor: AppMapStyle.friendly.backgroundColor,
                onMapReady: () => _mapReady = true,
                onTap: (_, latLng) {
                  _searchFocus.unfocus();
                  _map.move(latLng, _map.camera.zoom);
                  setState(() => _pin = latLng);
                  _scheduleReverseGeocode(latLng);
                },
                onPositionChanged: (camera, hasGesture) {
                  if (!hasGesture) return;
                  setState(() {
                    _pin = camera.center;
                    _dragging = true;
                  });
                },
                onMapEvent: (event) {
                  if (event is MapEventMoveEnd) {
                    if (_dragging) {
                      setState(() => _dragging = false);
                    }
                    _scheduleReverseGeocode(_pin);
                  }
                },
              ),
              children: [
                buildAppTileLayer(AppMapStyle.friendly, context: context),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _store.userLocation,
                      width: 96,
                      height: 96,
                      child: const _CurrentLocationBlueMarker(),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // หมุดแดงกลางจอ
          IgnorePointer(
            child: Center(
              child: _CenterDropPin(
                confirmed: false,
                lifting: _dragging,
              ),
            ),
          ),

          // แถบด้านบน: ปุ่มย้อนกลับ + ช่องค้นหาสถานที่
          Positioned(
            top: topPad + 10,
            left: 14,
            right: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Material(
                      color: Colors.white,
                      elevation: 4,
                      shadowColor: Colors.black26,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(context),
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(Icons.arrow_back,
                              color: AppColors.brown, size: 22),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.14),
                              blurRadius: 12,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: 14),
                            const Icon(Icons.search,
                                size: 20, color: Color(0xFF5F6368)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _searchCtrl,
                                focusNode: _searchFocus,
                                onChanged: _onSearchChanged,
                                style: const TextStyle(
                                    fontSize: 14, color: AppColors.brown),
                                decoration: const InputDecoration(
                                  hintText: 'ค้นหาชื่อถนน ซอย หรือสถานที่...',
                                  hintStyle: TextStyle(
                                      fontSize: 13.5, color: Color(0xFF70757A)),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: false,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                            if (_searchingPlaces)
                              const Padding(
                                padding: EdgeInsets.only(right: 12),
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            else if (_searchCtrl.text.isNotEmpty)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _suggestions = const []);
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (_suggestions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 240),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: _suggestions.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: AppColors.border),
                      itemBuilder: (_, i) {
                        final s = _suggestions[i];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.location_on_outlined,
                              color: Color(0xFF00B14F), size: 20),
                          title: Text(
                            s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            s.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5, color: AppColors.muted),
                          ),
                          onTap: () => _pickSuggestion(s),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),

          // แผงด้านล่างสไตล์ GrabMaps + ปุ่มตำแหน่งฉัน (ซ่อนขณะเปิดแป้นพิมพ์ค้นหา)
          if (!keyboardOpen)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 14, bottom: 12),
                    child: Material(
                      color: Colors.white,
                      elevation: 4,
                      shadowColor: Colors.black26,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _goToCurrentLocation,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: _locating
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Color(0xFF1A73E8),
                                  ),
                                )
                              : const Icon(
                                  Icons.my_location,
                                  color: AppColors.brown,
                                  size: 22,
                                ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 18,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 38,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDADCE0),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            // ตำแหน่งที่กำลังปักหมุดอยู่
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.location_on,
                                    color: Color(0xFF00695C),
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _loadingAddress
                                            ? 'กำลังระบุตำแหน่ง...'
                                            : (_place?.title ??
                                                'ตำแหน่งที่เลือกบนแผนที่'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.brown,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        _place != null &&
                                                _place!.subtitle.isNotEmpty
                                            ? '$distPrefix · ${_place!.subtitle}'
                                            : '$distPrefix · ${_pin.latitude.toStringAsFixed(5)}, ${_pin.longitude.toStringAsFixed(5)}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (_nearbyPlaces.length > 1) ...[
                              const SizedBox(height: 8),
                              const Divider(height: 1, color: AppColors.border),
                              for (final alt in _nearbyPlaces.skip(1).take(2))
                                InkWell(
                                  onTap: () => _pickSuggestion(alt),
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.location_on_outlined,
                                          color: AppColors.muted,
                                          size: 19,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                alt.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: AppColors.brown,
                                                ),
                                              ),
                                              if (alt.subtitle.isNotEmpty)
                                                Text(
                                                  '${(distanceBetween(_store.userLocation, alt.location) / 1000.0).toStringAsFixed(1)} กม. · ${alt.subtitle}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    color: AppColors.muted,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                            if (_currentLocPlace != null && distKm >= 0.05) ...[
                              const SizedBox(height: 10),
                              const Divider(height: 1, color: AppColors.border),
                              InkWell(
                                onTap: _goToCurrentLocation,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.my_location,
                                        color: Color(0xFF1A73E8),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'ใช้ตำแหน่งปัจจุบันของฉัน',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.brown,
                                              ),
                                            ),
                                            Text(
                                              _currentLocPlace!.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(50),
                                backgroundColor: const Color(0xFF00B14F),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(26),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(
                                  context,
                                  (pin: _pin, place: _place),
                                );
                              },
                              child: const Text(
                                'เลือกตำแหน่งนี้',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
