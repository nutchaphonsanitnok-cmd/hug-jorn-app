import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// UC3: เจ้าหน้าที่มูลนิธิสร้างประกาศหาบ้าน
class AdoptionFormScreen extends StatefulWidget {
  const AdoptionFormScreen({super.key});

  @override
  State<AdoptionFormScreen> createState() => _AdoptionFormScreenState();
}

class _AdoptionFormScreenState extends State<AdoptionFormScreen> {
  final _store = AppStore.instance;
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _breed = TextEditingController();
  final _otherTypeCtrl = TextEditingController();
  final _otherSexCtrl = TextEditingController();
  final _age = TextEditingController();
  final _coatColorCtrl = TextEditingController();
  final _health = TextEditingController();
  AnimalType _type = AnimalType.dog;
  String _sexChip = '';
  String _bodySize = 'กลาง';
  bool _ageUnknown = false;
  bool _vaccinated = false;
  bool _sterilized = false;
  List<Uint8List> _images = [];
  String? _foundationId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final approved = _store.approvedFoundations;
    if (approved.isNotEmpty) _foundationId = approved.first.id;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _breed,
      _otherTypeCtrl,
      _otherSexCtrl,
      _age,
      _coatColorCtrl,
      _health,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'กรุณากรอกข้อมูล' : null;

  Future<void> _save() async {
    final valid = _formKey.currentState!.validate();
    final errors = <String>[
      if (_images.isEmpty) 'อัปโหลดรูปภาพอย่างน้อย 1 รูป',
      if (_sexChip.isEmpty) 'เลือกเพศ',
      if (!_ageUnknown && _age.text.trim().isEmpty)
        'ระบุอายุโดยประมาณ หรือกด "ไม่ทราบ"',
      if (_foundationId == null) 'เลือกมูลนิธิ',
    ];
    if (errors.isNotEmpty) {
      showSnack(context, 'กรุณา${errors.join(', ')}');
      return;
    }
    if (!valid) return;

    setState(() => _saving = true);
    final f = _store.foundationById(_foundationId!)!;
    final err = await _store.addAdoption(AdoptionPet(
      id: _store.newId('a'),
      name: _name.text.trim(),
      type: _type,
      otherAnimalType:
          _type == AnimalType.other ? _otherTypeCtrl.text.trim() : '',
      breed: _breed.text.trim(),
      age: AgeInputRow.resolve(_ageUnknown, _age.text, emptyFallback: 'ไม่ทราบ'),
      sex: SexSelector.resolve(_sexChip, _otherSexCtrl.text),
      bodySize: _bodySize,
      coatColor: _coatColorCtrl.text.trim(),
      vaccinated: _vaccinated,
      sterilized: _sterilized,
      health: _health.text.trim(),
      foundationId: f.id,
      location: f.location,
      image: _images.first,
      images: List<Uint8List>.unmodifiable(_images),
    ));
    if (!mounted) return;
    setState(() => _saving = false);

    if (err != null) {
      showSnack(context, err);
      return;
    }
    showSnack(context, 'สร้างประกาศสำเร็จ');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final approved = _store.approvedFoundations;

    return Scaffold(
      appBar: AppBar(title: const Text('เพิ่มประกาศหาบ้าน')),
      body: approved.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'บัญชีมูลนิธิของคุณยังไม่ได้รับการยืนยันตัวตนจากผู้ดูแลระบบ\nจึงยังไม่สามารถสร้างประกาศได้',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  const FieldLabel('ในนามมูลนิธิ'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final f in approved)
                        ChoiceChip(
                          label: Text(f.name),
                          selected: _foundationId == f.id,
                          onSelected: (_) =>
                              setState(() => _foundationId = f.id),
                        ),
                    ],
                  ),
                  const FieldLabel('รูปภาพสัตว์ * (เพิ่มได้สูงสุด 5 รูป)'),
                  MultiImagePickBox(
                    images: _images,
                    label: 'ถ่ายรูป / อัปโหลดรูปภาพสัตว์หาบ้าน (ได้สูงสุด 5 รูป)',
                    onChanged: (list) => setState(() => _images = list),
                  ),
                  const FieldLabel('ชื่อสัตว์ *'),
                  TextFormField(controller: _name, validator: _required),
                  const FieldLabel('ประเภทสัตว์'),
                  AnimalTypeSelector(
                    selected: _type,
                    otherController: _otherTypeCtrl,
                    onChanged: (t) => setState(() {
                      if (t != null) _type = t;
                      if (_type != AnimalType.other) _otherTypeCtrl.clear();
                    }),
                  ),
                  const FieldLabel('สายพันธุ์ *'),
                  TextFormField(controller: _breed, validator: _required),
                  const FieldLabel('อายุ (โดยประมาณ) *'),
                  AgeInputRow(
                    controller: _age,
                    isUnknown: _ageUnknown,
                    onUnknownChanged: (v) => setState(() => _ageUnknown = v),
                  ),
                  const FieldLabel('เพศ *'),
                  SexSelector(
                    selected: _sexChip,
                    otherController: _otherSexCtrl,
                    onChanged: (v) => setState(() {
                      _sexChip = v;
                      if (v != 'อื่น ๆ') _otherSexCtrl.clear();
                    }),
                  ),
                  const FieldLabel('ขนาดลำตัว'),
                  BodySizeSelector(
                    selected: _bodySize,
                    allowDeselect: false,
                    onChanged: (v) => setState(() => _bodySize = v),
                  ),
                  const FieldLabel('สีขน'),
                  TextField(
                    controller: _coatColorCtrl,
                    decoration: const InputDecoration(
                      hintText: 'พิมพ์สีขน เช่น น้ำตาลเข้ม, ขาว-ดำ, ส้มสลิด',
                    ),
                  ),
                  const FieldLabel('ข้อมูลสุขภาพ'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: AppColors.green,
                    title: const Text('ฉีดวัคซีนแล้ว'),
                    value: _vaccinated,
                    onChanged: (v) => setState(() => _vaccinated = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: AppColors.green,
                    title: const Text('ทำหมันแล้ว'),
                    value: _sterilized,
                    onChanged: (v) => setState(() => _sterilized = v),
                  ),
                  TextFormField(
                    controller: _health,
                    maxLines: 3,
                    validator: _required,
                    decoration: const InputDecoration(
                        hintText: 'ประวัติ / นิสัย / โรคประจำตัว'),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          )
                        : const Text('บันทึกประกาศ'),
                  ),
                ],
              ),
            ),
    );
  }
}
