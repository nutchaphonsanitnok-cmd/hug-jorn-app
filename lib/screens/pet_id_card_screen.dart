import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'add_lost_pet_screen.dart';

/// หน้าบัตรประจำตัวสัตว์เลี้ยง (Pet ID Card — สไลด์บทที่ 2.4 หน้า 7–8 และ Mockup หน้า 15)
/// รองรับการแก้ไขคุณลักษณะทางกายภาพโดยคงรหัส Animal ID เดิม และส่งต่อสร้างประกาศสัตว์หายได้ทันที
class PetIdCardScreen extends StatelessWidget {
  const PetIdCardScreen({super.key, required this.petId});
  final String petId;

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final pet = store.userPets.where((p) => p.id == petId).firstOrNull;
        if (pet == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('บัตรประจำตัวสัตว์เลี้ยง')),
            body: const Center(child: Text('ไม่พบข้อมูลสัตว์เลี้ยง')),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('บัตรประจำตัวสัตว์เลี้ยง'),
            actions: [
              IconButton(
                tooltip: 'แก้ไขคุณลักษณะ (คงรหัสเดิม)',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => openRegisterOrEditPetSheet(
                  context,
                  store: store,
                  existing: pet,
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              // การ์ดบัตรประจำตัวสัตว์เลี้ยง HUG JORN
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.border, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // แถบหัวบัตร
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF8DC9D9), Color(0xFFBED37F)],
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.badge_outlined,
                              color: AppColors.brown, size: 24),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'HUG JORN PET IDENTITY CARD',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    color: AppColors.brown,
                                  ),
                                ),
                                Text(
                                  'ระเบียนอัตลักษณ์สัตว์เลี้ยง',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.brown,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Animal ID: ${pet.petCode}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // เนื้อหาในบัตร
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MultiPhotoCarousel(
                            bytesList: pet.allImages,
                            imageUrls: pet.allImageUrls,
                            height: 200,
                            radius: 16,
                            title: pet.name,
                            subtitle:
                                'Animal ID: ${pet.petCode} · ${pet.typeLabel} (${pet.breed})',
                            badges: [
                              if (pet.sex.isNotEmpty) 'เพศ${pet.sex}',
                              if (pet.bodySize.isNotEmpty) 'ขนาด${pet.bodySize}',
                              if (pet.coatColor.isNotEmpty) 'สี${pet.coatColor}',
                            ],
                            description: [
                              if (pet.distinctiveMark.isNotEmpty)
                                'ตำหนิ: ${pet.distinctiveMark}',
                              'ไมโครชิป: ${pet.microchipNo}',
                              if (pet.physicalFeatures.isNotEmpty)
                                pet.physicalFeatures,
                            ].join(' · '),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            pet.name,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.brown,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              TagChip(pet.typeLabel),
                              if (pet.sex.isNotEmpty)
                                TagChip(
                                    pet.sex == 'ผู้' || pet.sex == 'เมีย'
                                        ? 'เพศ${pet.sex}'
                                        : pet.sex,
                                    color: AppColors.yellow),
                              if (pet.bodySize.isNotEmpty)
                                TagChip('ขนาด${pet.bodySize}',
                                    color: const Color(0xFFD6E8ED)),
                            ],
                          ),
                          const Divider(height: 26, color: AppColors.border),
                          const Text(
                            'คุณลักษณะทางกายภาพและอัตลักษณ์เฉพาะตัว',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          const SizedBox(height: 10),
                          _row('รหัสประจำตัวสัตว์ (คงเดิม)', pet.petCode),
                          _row('สายพันธุ์', pet.breed),
                          _row('อายุ', pet.age),
                          _row('สีขน',
                              pet.coatColor.isEmpty ? 'ไม่ระบุ' : pet.coatColor),
                          _row('ลวดลาย',
                              pet.pattern.isEmpty ? 'ไม่ระบุ' : pet.pattern),
                          _row('ความยาวขน',
                              pet.furLength.isEmpty ? 'ไม่ระบุ' : pet.furLength),
                          _row('ลักษณะหู',
                              pet.earType.isEmpty ? 'ไม่ระบุ' : pet.earType),
                          _row('ลักษณะหาง',
                              pet.tailType.isEmpty ? 'ไม่ระบุ' : pet.tailType),
                          _row(
                              'ตำหนิ / รอยแผล',
                              pet.distinctiveMark.isEmpty
                                  ? 'ไม่มี / ไม่ระบุ'
                                  : pet.distinctiveMark),
                          _row('เลขไมโครชิป', pet.microchipNo),
                          if (pet.physicalFeatures.isNotEmpty)
                            _row('รายละเอียดเพิ่มเติม', pet.physicalFeatures),
                          const Divider(height: 26, color: AppColors.border),
                          _row(
                              'เจ้าของ / ผู้ดูแล',
                              pet.ownerName.isNotEmpty
                                  ? pet.ownerName
                                  : (store.currentUser?.name ?? '-')),
                          _row('วันที่ลงทะเบียน', thaiDate(pet.createdAt)),
                          _row('วันที่ปรับปรุงล่าสุด', thaiDate(pet.updatedAt)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F1E7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 18, color: AppColors.muted),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'รหัสประจำตัวสัตว์ (Animal ID) ใช้อ้างอิงระเบียนและรักษาความต่อเนื่องของข้อมูล สามารถแก้ไขคุณลักษณะตามการเปลี่ยนแปลงของสัตว์โดยคงรหัสเดิมได้ (ไม่ใช่หลักฐานยืนยันตัวสัตว์โดยลำพัง)',
                        style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF8DC9D9),
                  foregroundColor: AppColors.brown,
                ),
                onPressed: () => openRegisterOrEditPetSheet(
                  context,
                  store: store,
                  existing: pet,
                ),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('แก้ไขคุณลักษณะ (คงรหัสเดิม)'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: AppColors.berry,
                  side: const BorderSide(color: AppColors.pink),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AddLostPetScreen(fromUserPet: pet),
                  ),
                ),
                icon: const Icon(Icons.campaign_outlined),
                label: const Text('สร้างประกาศตามหาสัตว์เลี้ยงนี้ทันที'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.brown,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// เปิด Bottom Sheet สำหรับลงทะเบียนสัตว์เลี้ยงใหม่ หรือแก้ไขข้อมูลเดิมโดยคง Animal ID
void openRegisterOrEditPetSheet(
  BuildContext context, {
  required AppStore store,
  UserPet? existing,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cream,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _RegisterOrEditPetSheet(
      store: store,
      parentContext: context,
      existing: existing,
    ),
  );
}

class _RegisterOrEditPetSheet extends StatefulWidget {
  const _RegisterOrEditPetSheet({
    required this.store,
    required this.parentContext,
    this.existing,
  });

  final AppStore store;
  final BuildContext parentContext;
  final UserPet? existing;

  @override
  State<_RegisterOrEditPetSheet> createState() =>
      _RegisterOrEditPetSheetState();
}

class _RegisterOrEditPetSheetState extends State<_RegisterOrEditPetSheet> {
  late final _nameCtrl = TextEditingController(text: widget.existing?.name);
  late final _breedCtrl = TextEditingController(text: widget.existing?.breed);
  late final _otherTypeCtrl =
      TextEditingController(text: widget.existing?.otherAnimalType);
  late final _initialSexSplit =
      SexSelector.split(widget.existing?.sex ?? 'ผู้');
  late final _otherSexCtrl =
      TextEditingController(text: _initialSexSplit.otherText);
  late final _ageCtrl = TextEditingController(
    text: (widget.existing?.age == 'ไม่ระบุ' ||
            widget.existing?.age == 'ไม่ทราบ')
        ? ''
        : widget.existing?.age,
  );
  late final _coatColorCtrl =
      TextEditingController(text: widget.existing?.coatColor);
  late final _patternCtrl =
      TextEditingController(text: widget.existing?.pattern);
  late final _furLengthCtrl =
      TextEditingController(text: widget.existing?.furLength);
  late final _earTypeCtrl =
      TextEditingController(text: widget.existing?.earType);
  late final _tailTypeCtrl =
      TextEditingController(text: widget.existing?.tailType);
  late final _markCtrl =
      TextEditingController(text: widget.existing?.distinctiveMark);
  late final _chipCtrl = TextEditingController(
    text: widget.existing?.microchipNo == 'ไม่มี'
        ? ''
        : widget.existing?.microchipNo,
  );
  late final _featureCtrl =
      TextEditingController(text: widget.existing?.physicalFeatures);

  late AnimalType _type = widget.existing?.type ?? AnimalType.dog;
  late String _sexChip = _initialSexSplit.chip;
  late String _bodySize = widget.existing?.bodySize ?? 'กลาง';
  late bool _ageUnknown = widget.existing?.age == 'ไม่ทราบ';
  List<Uint8List> _newImages = [];
  late List<String> _existingUrls = [
    ...?widget.existing?.allImageUrls,
  ];
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _breedCtrl,
      _otherTypeCtrl,
      _otherSexCtrl,
      _ageCtrl,
      _coatColorCtrl,
      _patternCtrl,
      _furLengthCtrl,
      _earTypeCtrl,
      _tailTypeCtrl,
      _markCtrl,
      _chipCtrl,
      _featureCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty || _breedCtrl.text.trim().isEmpty) {
      showSnack(widget.parentContext, 'กรุณากรอกชื่อสัตว์เลี้ยงและสายพันธุ์');
      return;
    }
    if (_coatColorCtrl.text.trim().isEmpty) {
      showSnack(widget.parentContext, 'กรุณากรอกสีขน');
      return;
    }

    setState(() => _saving = true);
    String? err;
    String code;

    final resolvedOtherType =
        _type == AnimalType.other ? _otherTypeCtrl.text.trim() : '';
    final resolvedSex = SexSelector.resolve(_sexChip, _otherSexCtrl.text,
        emptyFallback: 'ไม่ระบุ');
    final resolvedAge = AgeInputRow.resolve(_ageUnknown, _ageCtrl.text,
        emptyFallback: 'ไม่ทราบ');

    if (_isEdit) {
      final orig = widget.existing!;
      code = orig.petCode;
      err = await widget.store.updateUserPet(
        orig.copyWith(
          name: _nameCtrl.text.trim(),
          type: _type,
          otherAnimalType: resolvedOtherType,
          breed: _breedCtrl.text.trim(),
          sex: resolvedSex,
          age: resolvedAge,
          bodySize: _bodySize,
          coatColor: _coatColorCtrl.text.trim(),
          pattern: _patternCtrl.text.trim(),
          furLength: _furLengthCtrl.text.trim(),
          earType: _earTypeCtrl.text.trim(),
          tailType: _tailTypeCtrl.text.trim(),
          distinctiveMark: _markCtrl.text.trim(),
          microchipNo:
              _chipCtrl.text.trim().isEmpty ? 'ไม่มี' : _chipCtrl.text.trim(),
          physicalFeatures: _featureCtrl.text.trim(),
          image: _newImages.isNotEmpty ? _newImages.first : null,
          images: List<Uint8List>.unmodifiable(_newImages),
          imageUrl: _existingUrls.isNotEmpty ? _existingUrls.first : '',
          imageUrls: List<String>.unmodifiable(_existingUrls),
        ),
      );
    } else {
      code = widget.store.generateAnimalId();
      err = await widget.store.addUserPet(
        UserPet(
          id: widget.store.newId('up'),
          petCode: code,
          name: _nameCtrl.text.trim(),
          type: _type,
          otherAnimalType: resolvedOtherType,
          breed: _breedCtrl.text.trim(),
          sex: resolvedSex,
          age: resolvedAge,
          bodySize: _bodySize,
          coatColor: _coatColorCtrl.text.trim(),
          pattern: _patternCtrl.text.trim(),
          furLength: _furLengthCtrl.text.trim(),
          earType: _earTypeCtrl.text.trim(),
          tailType: _tailTypeCtrl.text.trim(),
          distinctiveMark: _markCtrl.text.trim(),
          microchipNo:
              _chipCtrl.text.trim().isEmpty ? 'ไม่มี' : _chipCtrl.text.trim(),
          physicalFeatures: _featureCtrl.text.trim(),
          image: _newImages.isNotEmpty ? _newImages.first : null,
          images: List<Uint8List>.unmodifiable(_newImages),
        ),
      );
    }

    if (!mounted) return;
    setState(() => _saving = false);

    if (err != null) {
      if (widget.parentContext.mounted) showSnack(widget.parentContext, err);
      return;
    }
    Navigator.pop(context);
    if (widget.parentContext.mounted) {
      showSnack(
        widget.parentContext,
        _isEdit
            ? 'อัปเดตคุณลักษณะสำเร็จ (คงรหัสเดิม: $code)'
            : 'ลงทะเบียนสัตว์เลี้ยงสำเร็จ (Animal ID: $code)',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.88,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 16),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEdit
                          ? 'แก้ไขข้อมูลอัตลักษณ์ (${widget.existing!.petCode})'
                          : 'ลงทะเบียนสัตว์เลี้ยง (ข้อมูลอัตลักษณ์)',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  children: [
                    const FieldLabel('รูปภาพสัตว์เลี้ยง (เพิ่มได้สูงสุด 5 รูป)'),
                    MultiImagePickBox(
                      images: _newImages,
                      existingUrls: _existingUrls,
                      onChanged: (list) => setState(() => _newImages = list),
                      onRemoveExistingUrl: (idx) => setState(() {
                        final copy = [..._existingUrls]..removeAt(idx);
                        _existingUrls = copy;
                      }),
                      label: _isEdit
                          ? 'เพิ่มหรือเปลี่ยนรูปภาพสัตว์เลี้ยง (สูงสุด 5 รูป)'
                          : 'ถ่ายรูป / อัปโหลดรูปสัตว์เลี้ยง (ได้สูงสุด 5 รูป)',
                    ),
                    const FieldLabel('ประเภทสัตว์ *'),
                    AnimalTypeSelector(
                      selected: _type,
                      otherController: _otherTypeCtrl,
                      onChanged: (t) => setState(() {
                        if (t != null) _type = t;
                        if (_type != AnimalType.other) _otherTypeCtrl.clear();
                      }),
                    ),
                    const FieldLabel('ชื่อสัตว์เลี้ยง *'),
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                          hintText: 'เช่น มอมแมม, ข้าวตัง'),
                    ),
                    const FieldLabel('สายพันธุ์ *'),
                    TextField(
                      controller: _breedCtrl,
                      decoration: const InputDecoration(
                          hintText: 'เช่น ไทย, เปอร์เซีย, พันธุ์ผสม'),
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
                    const FieldLabel('ขนาดลำตัว *'),
                    BodySizeSelector(
                      selected: _bodySize,
                      allowDeselect: false,
                      onChanged: (v) => setState(() => _bodySize = v),
                    ),
                    const FieldLabel('อายุ (โดยประมาณ)'),
                    AgeInputRow(
                      controller: _ageCtrl,
                      isUnknown: _ageUnknown,
                      onUnknownChanged: (v) => setState(() => _ageUnknown = v),
                    ),
                    const FieldLabel('สีขน *'),
                    TextField(
                      controller: _coatColorCtrl,
                      decoration: const InputDecoration(
                        hintText: 'พิมพ์สีขน เช่น น้ำตาลเข้ม, ขาว-ดำ, ส้มสลิด',
                      ),
                    ),
                    const FieldLabel('ลวดลาย (เพิ่มเติม)'),
                    TextField(
                      controller: _patternCtrl,
                      decoration: const InputDecoration(
                        hintText: 'เช่น สีล้วน, ลายจุด, ลายเสือ, ถุงเท้าขาว',
                      ),
                    ),
                    const FieldLabel('ความยาวขน (เพิ่มเติม)'),
                    TextField(
                      controller: _furLengthCtrl,
                      decoration: const InputDecoration(
                        hintText: 'เช่น ขนสั้น, ขนยาวฟู, ขนหยิก',
                      ),
                    ),
                    const FieldLabel('ลักษณะหู (เพิ่มเติม)'),
                    TextField(
                      controller: _earTypeCtrl,
                      decoration: const InputDecoration(
                        hintText: 'เช่น หูตั้ง, หูพับ, หูตก, หูแหว่ง',
                      ),
                    ),
                    const FieldLabel('ลักษณะหาง (เพิ่มเติม)'),
                    TextField(
                      controller: _tailTypeCtrl,
                      decoration: const InputDecoration(
                        hintText: 'เช่น หางยาวตรง, หางม้วน, หางกุด',
                      ),
                    ),
                    const FieldLabel('ตำหนิ / รอยแผลเป็นเฉพาะตัว'),
                    TextField(
                      controller: _markCtrl,
                      decoration: const InputDecoration(
                          hintText: 'เช่น ปานขาวหน้าอก หูแหว่งข้างซ้าย'),
                    ),
                    const FieldLabel('เลขไมโครชิป (ถ้ามี)'),
                    TextField(
                      controller: _chipCtrl,
                      decoration: const InputDecoration(
                          hintText: 'เช่น 900115xxxxxxxxx'),
                    ),
                    const FieldLabel('หมายเหตุอัตลักษณ์เพิ่มเติม'),
                    TextField(
                      controller: _featureCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          hintText: 'ข้อมูลอื่น ๆ ที่ช่วยระบุตัวสัตว์'),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.4),
                            )
                          : Text(_isEdit
                              ? 'บันทึกการแก้ไข (คงรหัสเดิม)'
                              : 'บันทึกการลงทะเบียน'),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
