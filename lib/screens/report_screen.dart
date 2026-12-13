import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/location_service.dart';
import '../theme.dart';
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
  AnimalType _type = AnimalType.dog;
  String _sexChip = '';
  String _bodySize = '';
  bool _ageUnknown = false;
  StrayStatus? _status;
  List<Uint8List> _images = [];
  bool _saving = false;

  @override
  void dispose() {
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
    final loc = await LocationService.current();
    if (!mounted) return;
    if (loc == null) {
      showSnack(context, 'ไม่สามารถระบุพิกัด GPS ได้ กรุณาแตะบนแผนที่แทน');
      return;
    }
    _store.setUserLocation(loc);
    setState(() => _pin = loc);
    if (_mapReady) _map.move(loc, 17);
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, kNavBarSpace),
      children: [
        const FieldLabel('1. ระบุตำแหน่งที่พบ (แตะบนแผนที่เพื่อย้ายหมุด)'),
        SizedBox(
          height: 240,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: _pin,
                    initialZoom: 16,
                    backgroundColor: AppMapStyle.friendly.backgroundColor,
                    onMapReady: () => _mapReady = true,
                    onTap: (_, latLng) {
                      if (_pinConfirmed) return;
                      setState(() => _pin = latLng);
                    },
                  ),
                  children: [
                    buildAppTileLayer(AppMapStyle.friendly, context: context),
                    MarkerLayer(markers: [
                      Marker(
                        point: _pin,
                        width: 44,
                        height: 44,
                        alignment: Alignment.topCenter,
                        child: Icon(
                          Icons.location_on,
                          size: 44,
                          color: _pinConfirmed
                              ? const Color(0xFF1E7E34)
                              : const Color(0xFFEA4335),
                        ),
                      ),
                    ]),
                  ],
                ),
                if (_pinConfirmed)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E7E34).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.lock_outline,
                              size: 14, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            'ล็อกหมุดตำแหน่งแล้ว',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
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
                                (_map.camera.zoom + 1).clamp(5.0, 18.5));
                          },
                          child: const SizedBox(
                            width: 34,
                            height: 32,
                            child: Icon(Icons.add, size: 18),
                          ),
                        ),
                        const SizedBox(
                          width: 20,
                          child: Divider(height: 1, color: Color(0xFFE8EAED)),
                        ),
                        InkWell(
                          borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(18)),
                          onTap: () {
                            if (!_mapReady) return;
                            _map.move(_map.camera.center,
                                (_map.camera.zoom - 1).clamp(5.0, 18.5));
                          },
                          child: const SizedBox(
                            width: 34,
                            height: 32,
                            child: Icon(Icons.remove, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton.icon(
              onPressed: _pinConfirmed ? null : _useCurrentLocation,
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('ตำแหน่งปัจจุบัน'),
            ),
            const Spacer(),
            FilterChip(
              selected: _pinConfirmed,
              selectedColor: AppColors.green,
              avatar: Icon(
                  _pinConfirmed ? Icons.lock : Icons.circle_outlined,
                  size: 17),
              label: Text(
                  _pinConfirmed ? 'ยืนยันแล้ว (แตะเพื่อแก้)' : 'ยืนยันตำแหน่ง'),
              onSelected: (v) => setState(() => _pinConfirmed = v),
            ),
          ],
        ),
        Text(
          'พิกัด ${_pin.latitude.toStringAsFixed(5)}, ${_pin.longitude.toStringAsFixed(5)}',
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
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
