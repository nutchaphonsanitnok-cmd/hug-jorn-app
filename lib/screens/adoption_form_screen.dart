import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// UC3: เจ้าหน้าที่มูลนิธิสร้างประกาศหาบ้าน (รองรับดึงข้อมูลจากเคสสัตว์จรจัดที่ช่วยเหลือแล้ว)
class AdoptionFormScreen extends StatefulWidget {
  const AdoptionFormScreen({super.key, this.fromStrayReport});
  final StrayReport? fromStrayReport;

  @override
  State<AdoptionFormScreen> createState() => _AdoptionFormScreenState();
}

class _AdoptionFormScreenState extends State<AdoptionFormScreen> {
  final _store = AppStore.instance;
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _breed = TextEditingController();
  final _otherTypeCtrl = TextEditingController();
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
  List<String> _existingImageUrls = [];
  String? _foundationId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final isAdmin = _store.role == UserRole.admin;
    final myFoundation = _store.currentUserFoundation;
    final approved = _store.approvedFoundations;

    if (!isAdmin) {
      // บัญชีมูลนิธิ: ดึงข้อมูลมูลนิธิจากบัญชีของตนเองโดยตรง (ห้ามเลือกมูลนิธิอื่น)
      _foundationId =
          (myFoundation != null && myFoundation.approved) ? myFoundation.id : null;
    } else if (approved.isNotEmpty) {
      _foundationId = approved.first.id;
    }

    final s = widget.fromStrayReport;
    if (s != null) {
      _type = s.type;
      _otherTypeCtrl.text = s.otherAnimalType;
      _sexChip = SexSelector.normalize(s.sex, defaultEmpty: false);
      if (s.bodySize.isNotEmpty) _bodySize = s.bodySize;
      _coatColorCtrl.text = s.coatColor;
      if (s.age == 'ไม่ทราบ' || s.age.isEmpty) {
        _ageUnknown = true;
      } else {
        _age.text = s.age;
      }
      final notes = [
        if (s.description.isNotEmpty) 'ลักษณะ: ${s.description}',
        if (s.symptoms.isNotEmpty) 'ประวัติเบื้องต้น: ${s.symptoms}',
        if (s.caseNote.isNotEmpty) 'การดูแลจากมูลนิธิ: ${s.caseNote}',
      ];
      _health.text = notes.join(' · ');
      _images = [...s.allImages];
      _existingImageUrls = [...s.allImageUrls];
      if (isAdmin &&
          s.assignedFoundationId.isNotEmpty &&
          approved.any((f) => f.id == s.assignedFoundationId)) {
        _foundationId = s.assignedFoundationId;
      }
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _breed,
      _otherTypeCtrl,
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
      if (_images.isEmpty && _existingImageUrls.isEmpty)
        'อัปโหลดรูปภาพอย่างน้อย 1 รูป',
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
    final newId = _store.newId('a');
    final err = await _store.addAdoption(AdoptionPet(
      id: newId,
      name: _name.text.trim(),
      type: _type,
      otherAnimalType:
          _type == AnimalType.other ? _otherTypeCtrl.text.trim() : '',
      breed: _breed.text.trim(),
      age: AgeInputRow.resolve(_ageUnknown, _age.text, emptyFallback: 'ไม่ทราบ'),
      sex: SexSelector.resolve(_sexChip, emptyFallback: 'ไม่ทราบ'),
      bodySize: _bodySize,
      coatColor: _coatColorCtrl.text.trim(),
      vaccinated: _vaccinated,
      sterilized: _sterilized,
      health: _health.text.trim(),
      foundationId: f.id,
      location: f.location,
      image: _images.isNotEmpty ? _images.first : null,
      images: List<Uint8List>.unmodifiable(_images),
      imageUrl: _existingImageUrls.isNotEmpty ? _existingImageUrls.first : null,
      imageUrls: List<String>.unmodifiable(_existingImageUrls),
    ));
    if (err == null && widget.fromStrayReport != null) {
      await _store.updateStrayCareOutcome(
        widget.fromStrayReport!.id,
        careOutcome: 'listed_for_adoption',
        adoptionId: newId,
      );
    }
    if (!mounted) return;
    setState(() => _saving = false);

    if (err != null) {
      showSnack(context, err);
      return;
    }
    showSnack(
      context,
      widget.fromStrayReport != null
          ? 'เพิ่มน้องเข้าหน้าประกาศหาบ้านเรียบร้อยแล้ว 🐾'
          : 'สร้างประกาศสำเร็จ',
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = _store.role == UserRole.admin;
    final myFoundation = _store.currentUserFoundation;
    final approved = _store.approvedFoundations;
    final canPost = isAdmin
        ? approved.isNotEmpty
        : (myFoundation != null && myFoundation.approved);

    if (!isAdmin && myFoundation != null && myFoundation.approved) {
      _foundationId = myFoundation.id;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('เพิ่มประกาศหาบ้าน')),
      body: !canPost
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_user_outlined,
                        size: 56, color: AppColors.muted),
                    const SizedBox(height: 12),
                    const Text(
                      'บัญชีมูลนิธิของคุณอยู่ระหว่างรอการตรวจสอบ',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brown,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      myFoundation == null
                          ? 'กรุณาให้ผู้ดูแลระบบ (Admin) ตรวจสอบตัวตนและผูกข้อมูลมูลนิธิพร้อมใบอนุญาตให้กับบัญชี (${_store.currentUser?.email ?? ''}) ก่อนจึงจะสามารถสร้างประกาศหาบ้านได้'
                          : 'มูลนิธิ "${myFoundation.name}" ยังรอการอนุมัติใบอนุญาตจากผู้ดูแลระบบ (Admin) จึงยังไม่สามารถสร้างประกาศหาบ้านได้',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  if (widget.fromStrayReport != null)
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCF5E3),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.pets,
                              size: 18, color: Color(0xFF1E7E34)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ดึงข้อมูลจากเคสที่ช่วยเหลือแล้ว: ${widget.fromStrayReport!.title}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E7E34),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const FieldLabel('ในนามมูลนิธิ'),
                  if (!isAdmin && myFoundation != null)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFBED37F)),
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 20,
                            backgroundColor: Color(0xFFDCF5E3),
                            child: Icon(Icons.verified,
                                color: Color(0xFF1E7E34), size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  myFoundation.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: AppColors.brown,
                                  ),
                                ),
                                Text(
                                  'ใบอนุญาต: ${myFoundation.licenseNo} · ผ่านการตรวจสอบแล้ว',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF1E7E34),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (myFoundation.address.isNotEmpty)
                                  Text(
                                    myFoundation.address,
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
                    )
                  else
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
                    existingUrls: _existingImageUrls,
                    label: 'ถ่ายรูป / อัปโหลดรูปภาพสัตว์หาบ้าน (ได้สูงสุด 5 รูป)',
                    onChanged: (list) => setState(() => _images = list),
                    onRemoveExistingUrl: (idx) => setState(() {
                      final next = [..._existingImageUrls]..removeAt(idx);
                      _existingImageUrls = next;
                    }),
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
                    onChanged: (v) => setState(() => _sexChip = v),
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
