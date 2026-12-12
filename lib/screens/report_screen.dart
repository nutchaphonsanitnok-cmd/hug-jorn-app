import 'dart:typed_data';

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
import '../widgets/map_style.dart';
import 'home_shell.dart';
import 'map_screen.dart' show statusColor;

/// หน้าแจ้งข้อมูล: UC1 เพิ่มตำแหน่งสัตว์จรจัด / UC2 ประกาศสัตว์หาย
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, this.onSaved});
  final VoidCallback? onSaved;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  int _mode = 0;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ScreenHeader(
                    title: 'แจ้งข้อมูล',
                    subtitle: 'ช่วยกันแจ้งเพื่อให้น้อง ๆ ได้รับความช่วยเหลือ'),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(
                          value: 0,
                          icon: Icon(Icons.pets),
                          label: Text('พบสัตว์จรจัด')),
                      ButtonSegment(
                          value: 1,
                          icon: Icon(Icons.campaign_outlined),
                          label: Text('สัตว์เลี้ยงหาย')),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) => setState(() => _mode = s.first),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _mode == 0
                ? StrayReportForm(onSaved: widget.onSaved)
                : const LostPetForm(),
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
  bool _mapReady = false;

  late LatLng _pin = _store.userLocation;
  bool _pinConfirmed = false;
  AnimalType _type = AnimalType.dog;
  String _sex = 'ไม่ระบุ';
  String _bodySize = '';
  String _coatColor = '';
  String _pattern = '';
  StrayStatus? _status;
  String? _selectedFoundationId;
  bool _autoSendToFoundation = true;
  Uint8List? _image;
  bool _saving = false;

  @override
  void dispose() {
    _desc.dispose();
    _symptoms.dispose();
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
    setState(() {
      _pin = _store.userLocation;
      _pinConfirmed = false;
      _type = AnimalType.dog;
      _sex = 'ไม่ระบุ';
      _bodySize = '';
      _coatColor = '';
      _pattern = '';
      _status = null;
      _selectedFoundationId = null;
      _autoSendToFoundation = true;
      _image = null;
      _desc.clear();
      _symptoms.clear();
    });
  }

  Future<void> _save() async {
    // ตรวจสอบความครบถ้วนของข้อมูล (Form Validation ตามหัวข้อ 3.4.1)
    final errors = <String>[
      if (!_pinConfirmed) 'ยืนยันตำแหน่งบนแผนที่',
      if (_image == null) 'อัปโหลดรูปภาพ',
      if (_desc.text.trim().isEmpty) 'ระบุลักษณะของสัตว์',
      if (_status == null) 'เลือกสถานะ/ระดับความรุนแรง',
    ];
    if (errors.isNotEmpty) {
      showSnack(context, 'กรุณา${errors.join(', ')}');
      return;
    }

    setState(() => _saving = true);
    Foundation? targetFoundation;
    if (_autoSendToFoundation) {
      if (_selectedFoundationId != null) {
        targetFoundation = _store.foundationById(_selectedFoundationId!);
      } else {
        final knn =
            _store.knnFoundationsNear(_pin, k: 1, prioritizeReady: true);
        if (knn.isNotEmpty) targetFoundation = knn.first.foundation;
      }
    }
    final err = await _store.addStray(StrayReport(
      id: _store.newId('s'),
      type: _type,
      description: _desc.text.trim(),
      symptoms: _symptoms.text.trim(),
      sex: _sex,
      bodySize: _bodySize,
      coatColor: _coatColor,
      pattern: _pattern,
      status: _status!,
      location: _pin,
      reportedAt: DateTime.now(),
      assignedFoundationId: targetFoundation?.id ?? '',
      assignedFoundationName: targetFoundation?.name ?? '',
      image: _image,
    ));
    if (!mounted) return;
    setState(() => _saving = false);

    if (err != null) {
      showSnack(context, err);
      return;
    }
    showSnack(
      context,
      targetFoundation != null
          ? 'บันทึกและส่งเคสไปยัง ${targetFoundation.name} สำเร็จ 🐾'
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
                    onTap: (_, latLng) => setState(() {
                      _pin = latLng;
                      _pinConfirmed = false;
                    }),
                  ),
                  children: [
                    buildAppTileLayer(AppMapStyle.friendly, context: context),
                    MarkerLayer(markers: [
                      Marker(
                        point: _pin,
                        width: 44,
                        height: 44,
                        alignment: Alignment.topCenter,
                        child: const Icon(Icons.location_on,
                            size: 44, color: Color(0xFFEA4335)),
                      ),
                    ]),
                  ],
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
              onPressed: _useCurrentLocation,
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('ตำแหน่งปัจจุบัน'),
            ),
            const Spacer(),
            FilterChip(
              selected: _pinConfirmed,
              selectedColor: AppColors.green,
              avatar: Icon(
                  _pinConfirmed ? Icons.check_circle : Icons.circle_outlined,
                  size: 18),
              label: const Text('ยืนยันตำแหน่ง'),
              onSelected: (v) => setState(() => _pinConfirmed = v),
            ),
          ],
        ),
        Text(
          'พิกัด ${_pin.latitude.toStringAsFixed(5)}, ${_pin.longitude.toStringAsFixed(5)}',
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const FieldLabel('2. รูปภาพสัตว์จรจัด *'),
        ImagePickBox(
          bytes: _image,
          label: 'ถ่ายรูป / อัปโหลดรูปภาพ',
          onPicked: (b) => setState(() => _image = b),
        ),
        const FieldLabel('ประเภท'),
        Wrap(
          spacing: 8,
          children: [
            for (final t in AnimalType.values)
              ChoiceChip(
                label: Text(t.label),
                selected: _type == t,
                onSelected: (_) => setState(() => _type = t),
              ),
          ],
        ),
        const FieldLabel('สีขน / ขนาด / เพศ (ช่วยกรองและจับคู่ข้อมูล)'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final c in AnimalIdentityOptions.coatColors)
              ChoiceChip(
                label: Text(c, style: const TextStyle(fontSize: 12)),
                selected: _coatColor == c,
                onSelected: (v) => setState(() => _coatColor = v ? c : ''),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final sz in AnimalIdentityOptions.bodySizes)
              ChoiceChip(
                label: Text('ขนาด$sz', style: const TextStyle(fontSize: 12)),
                selected: _bodySize == sz,
                onSelected: (v) => setState(() => _bodySize = v ? sz : ''),
              ),
            for (final sx in const ['ผู้', 'เมีย'])
              ChoiceChip(
                label: Text('เพศ$sx', style: const TextStyle(fontSize: 12)),
                selected: _sex == sx,
                onSelected: (v) => setState(() => _sex = v ? sx : 'ไม่ระบุ'),
              ),
          ],
        ),
        const FieldLabel('ลักษณะเด่น *'),
        TextField(
          controller: _desc,
          decoration:
              const InputDecoration(hintText: 'เช่น สีน้ำตาล ปลอกคอสีแดง'),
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
        const SizedBox(height: 16),
        Builder(
          builder: (_) {
            final knn =
                _store.knnFoundationsNear(_pin, k: 3, prioritizeReady: true);
            if (knn.isEmpty) return const SizedBox.shrink();
            final activeId = _selectedFoundationId ?? knn.first.foundation.id;
            return AppCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: AppColors.green,
                    title: const Text(
                      'ส่งเคสให้มูลนิธิใกล้จุดนี้ทันที (KNN)',
                      style:
                          TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'จัดลำดับตามระยะทางและความพร้อมของมูลนิธิ',
                      style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                    ),
                    value: _autoSendToFoundation,
                    onChanged: (v) => setState(() => _autoSendToFoundation = v),
                  ),
                  if (_autoSendToFoundation)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final m in knn)
                          ChoiceChip(
                            label: Text(
                              '#${m.rank} ${m.foundation.name} (${formatDistance(m.distanceMeters)})',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: activeId == m.foundation.id,
                            selectedColor: const Color(0xFFD6E8ED),
                            onSelected: (_) => setState(
                                () => _selectedFoundationId = m.foundation.id),
                          ),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        _FormButtons(onCancel: _reset, onSave: _save, saving: _saving),
      ],
    );
  }
}

// =====================================================================
// UC2: เพิ่มข้อมูลการตามหาสัตว์หาย
// =====================================================================
class LostPetForm extends StatefulWidget {
  const LostPetForm({super.key, this.onSaved});
  final VoidCallback? onSaved;

  @override
  State<LostPetForm> createState() => _LostPetFormState();
}

class _LostPetFormState extends State<LostPetForm> {
  final _store = AppStore.instance;
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _breed = TextEditingController();
  final _age = TextEditingController();
  final _disease = TextEditingController();
  final _place = TextEditingController();
  final _contact = TextEditingController();
  AnimalType _type = AnimalType.dog;
  DateTime _lostAt = DateTime.now();
  Uint8List? _image;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _breed, _age, _disease, _place, _contact]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() {
    _formKey.currentState?.reset();
    for (final c in [_name, _breed, _age, _disease, _place, _contact]) {
      c.clear();
    }
    setState(() {
      _type = AnimalType.dog;
      _lostAt = DateTime.now();
      _image = null;
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _lostAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _lostAt = d);
  }

  Future<void> _save() async {
    final valid = _formKey.currentState!.validate();
    if (_image == null) {
      showSnack(context, 'กรุณาอัปโหลดรูปภาพสัตว์');
      return;
    }
    if (!valid) return;

    setState(() => _saving = true);
    final err = await _store.addLostPet(LostPet(
      id: _store.newId('l'),
      name: _name.text.trim(),
      type: _type,
      breed: _breed.text.trim(),
      age: _age.text.trim().isEmpty ? 'ไม่ระบุ' : _age.text.trim(),
      disease: _disease.text.trim().isEmpty ? 'ไม่มี' : _disease.text.trim(),
      lostAt: _lostAt,
      lastSeenPlace: _place.text.trim(),
      contact: _contact.text.trim(),
      image: _image,
      images: _image != null ? [_image!] : const [],
    ));
    if (!mounted) return;
    setState(() => _saving = false);

    if (err != null) {
      showSnack(context, err);
      return;
    }
    showSnack(context, 'ประกาศตามหาสัตว์หายเรียบร้อยแล้ว');
    _reset();
    widget.onSaved?.call();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'กรุณากรอกข้อมูล' : null;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, kNavBarSpace),
        children: [
          const FieldLabel('รูปภาพสัตว์เลี้ยง *'),
          ImagePickBox(
            bytes: _image,
            onPicked: (b) => setState(() => _image = b),
          ),
          const FieldLabel('ชื่อสัตว์เลี้ยง *'),
          TextFormField(
            controller: _name,
            validator: _required,
            decoration: const InputDecoration(hintText: 'เช่น ข้าวปั้น'),
          ),
          const FieldLabel('ประเภท'),
          Wrap(
            spacing: 8,
            children: [
              for (final t in AnimalType.values)
                ChoiceChip(
                  label: Text(t.label),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                ),
            ],
          ),
          const FieldLabel('สายพันธุ์ *'),
          TextFormField(
            controller: _breed,
            validator: _required,
            decoration: const InputDecoration(hintText: 'เช่น ชิวาวา, ไทย'),
          ),
          const FieldLabel('อายุ'),
          TextFormField(
            controller: _age,
            decoration: const InputDecoration(hintText: 'เช่น 2 ปี, 6 เดือน'),
          ),
          const FieldLabel('โรคประจำตัว'),
          TextFormField(
            controller: _disease,
            decoration:
                const InputDecoration(hintText: 'กรอกโรคประจำตัว (ถ้ามี)'),
          ),
          const FieldLabel('วันที่หาย'),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(thaiDate(_lostAt)),
          ),
          const FieldLabel('สถานที่ที่เห็นล่าสุด *'),
          TextFormField(
            controller: _place,
            validator: _required,
            decoration:
                const InputDecoration(hintText: 'เช่น หน้าเซเว่น ซอย 5'),
          ),
          const FieldLabel('เบอร์ติดต่อ *'),
          TextFormField(
            controller: _contact,
            keyboardType: TextInputType.phone,
            validator: (v) {
              final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
              return digits.length < 9 ? 'เบอร์โทรไม่ถูกต้อง' : null;
            },
            decoration: const InputDecoration(hintText: '08x-xxx-xxxx'),
          ),
          const SizedBox(height: 24),
          _FormButtons(onCancel: _reset, onSave: _save, saving: _saving),
        ],
      ),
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
