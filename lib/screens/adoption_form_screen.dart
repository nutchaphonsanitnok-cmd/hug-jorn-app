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
  final _age = TextEditingController();
  final _health = TextEditingController();
  AnimalType _type = AnimalType.dog;
  String? _sex;
  String _bodySize = 'กลาง';
  String _coatColor = '';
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
    for (final c in [_name, _breed, _age, _health]) {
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
      if (_sex == null) 'เลือกเพศ',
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
      breed: _breed.text.trim(),
      age: _age.text.trim(),
      sex: _sex!,
      bodySize: _bodySize,
      coatColor: _coatColor,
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
                  TextFormField(controller: _breed, validator: _required),
                  const FieldLabel('อายุ *'),
                  TextFormField(
                    controller: _age,
                    validator: _required,
                    decoration:
                        const InputDecoration(hintText: 'เช่น 1 ปี, 6 เดือน'),
                  ),
                  const FieldLabel('เพศ *'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final s in ['ผู้', 'เมีย'])
                        ChoiceChip(
                          label: Text(s),
                          selected: _sex == s,
                          onSelected: (_) => setState(() => _sex = s),
                        ),
                    ],
                  ),
                  const FieldLabel('ขนาดลำตัวและสีขน (ช่วยกรองหาบ้าน)'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final sz in AnimalIdentityOptions.bodySizes)
                        ChoiceChip(
                          label: Text('ขนาด$sz'),
                          selected: _bodySize == sz,
                          onSelected: (_) => setState(() => _bodySize = sz),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final c in AnimalIdentityOptions.coatColors)
                        ChoiceChip(
                          label: Text(c, style: const TextStyle(fontSize: 12)),
                          selected: _coatColor == c,
                          onSelected: (v) =>
                              setState(() => _coatColor = v ? c : ''),
                        ),
                    ],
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
