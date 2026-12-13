import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'lost_pet_detail_screen.dart';

/// หน้า "เพิ่มข้อมูลสัตว์หาย" (รองรับดึงข้อมูลจากสัตว์เลี้ยงที่ลงทะเบียน + คุณลักษณะอัตลักษณ์ + อัปโหลดสูงสุด 5 รูป)
class AddLostPetScreen extends StatefulWidget {
  const AddLostPetScreen({super.key, this.fromUserPet});
  final UserPet? fromUserPet;

  @override
  State<AddLostPetScreen> createState() => _AddLostPetScreenState();
}

class _AddLostPetScreenState extends State<AddLostPetScreen> {
  static const int _maxImages = 5;

  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _breedCtrl = TextEditingController();
  final _otherTypeCtrl = TextEditingController();
  final _otherSexCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _coatColorCtrl = TextEditingController();
  final _patternCtrl = TextEditingController();
  final _furLengthCtrl = TextEditingController();
  final _earTypeCtrl = TextEditingController();
  final _tailTypeCtrl = TextEditingController();
  final _diseaseCtrl = TextEditingController();
  final _markCtrl = TextEditingController();
  final _placeCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  AnimalType _type = AnimalType.dog;
  String _sexChip = 'ผู้';
  String _bodySize = '';
  bool _ageUnknown = false;
  String _animalId = '';
  List<String> _preloadedImageUrls = [];
  DateTime _lostAt = DateTime.now();
  List<Uint8List> _images = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.fromUserPet;
    final me = AppStore.instance.currentUser;
    if (me != null && me.phone.isNotEmpty) {
      _phoneCtrl.text = me.phone;
    }
    if (p != null) {
      _animalId = p.petCode;
      _nameCtrl.text = p.name;
      _breedCtrl.text = p.breed;
      if (p.age == 'ไม่ทราบ' || p.age == 'ไม่ระบุ') {
        _ageUnknown = true;
      } else {
        _ageCtrl.text = p.age;
      }
      _markCtrl.text = p.distinctiveMark.isNotEmpty
          ? p.distinctiveMark
          : p.physicalFeatures;
      _type = p.type;
      _otherTypeCtrl.text = p.otherAnimalType;
      final splitSex = SexSelector.split(p.sex);
      _sexChip = splitSex.chip;
      _otherSexCtrl.text = splitSex.otherText;
      _bodySize = p.bodySize;
      _coatColorCtrl.text = p.coatColor;
      _patternCtrl.text = p.pattern;
      _furLengthCtrl.text = p.furLength;
      _earTypeCtrl.text = p.earType;
      _tailTypeCtrl.text = p.tailType;
      _preloadedImageUrls = [...p.allImageUrls];
      _images = [...p.allImages];
    }
  }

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
      _diseaseCtrl,
      _markCtrl,
      _placeCtrl,
      _phoneCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickLostDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _lostAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _lostAt = d);
  }

  Future<void> _saveData() async {
    if (!_formKey.currentState!.validate()) {
      showSnack(context, 'กรุณากรอกข้อมูลที่จำเป็นให้ครบถ้วนและถูกต้อง');
      return;
    }

    setState(() => _saving = true);

    final store = AppStore.instance;
    final newPet = LostPet(
      id: store.newId('lp'),
      animalId: _animalId,
      name: _nameCtrl.text.trim(),
      type: _type,
      otherAnimalType:
          _type == AnimalType.other ? _otherTypeCtrl.text.trim() : '',
      breed: _breedCtrl.text.trim(),
      sex: SexSelector.resolve(_sexChip, _otherSexCtrl.text,
          emptyFallback: 'ไม่ระบุ'),
      bodySize: _bodySize,
      coatColor: _coatColorCtrl.text.trim(),
      pattern: _patternCtrl.text.trim(),
      furLength: _furLengthCtrl.text.trim(),
      earType: _earTypeCtrl.text.trim(),
      tailType: _tailTypeCtrl.text.trim(),
      distinctiveMark: _markCtrl.text.trim(),
      lostAt: _lostAt,
      lastSeenPlace: _placeCtrl.text.trim(),
      contact: _phoneCtrl.text.trim(),
      age: AgeInputRow.resolve(_ageUnknown, _ageCtrl.text,
          emptyFallback: 'ไม่ทราบ'),
      disease:
          _diseaseCtrl.text.trim().isEmpty ? 'ไม่มี' : _diseaseCtrl.text.trim(),
      image: _images.isNotEmpty ? _images.first : null,
      images: List<Uint8List>.unmodifiable(_images),
      imageUrl: _preloadedImageUrls.isNotEmpty
          ? _preloadedImageUrls.first
          : null,
      imageUrls: List<String>.unmodifiable(_preloadedImageUrls),
      seedColor: 0x8B5A2B,
    );

    final err = await store.addLostPet(newPet);
    if (!mounted) return;
    if (err != null) {
      setState(() => _saving = false);
      showSnack(context, err);
      return;
    }

    showSnack(context, 'สร้างประกาศตามหาสัตว์หายเรียบร้อยแล้ว');

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => LostPetDetailScreen(pet: newPet),
      ),
    );
  }

  static const _navItems = [
    NavItem(Icons.map_outlined, 'แผนที่', AppColors.green),
    NavItem(Icons.search, 'ตามหา', AppColors.yellow),
    NavItem(Icons.add_box_outlined, 'แจ้งพบสัตว์', AppColors.green),
    NavItem(Icons.favorite_border, 'หาบ้าน', AppColors.pink),
    NavItem(Icons.account_circle_outlined, 'โปรไฟล์', Color(0xFF8DC9D9)),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F2),
      extendBody: true,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: PillNavBar(
          items: _navItems,
          index: 1,
          onTap: (i) {
            Navigator.of(context).maybePop();
            AppStore.instance.setTab(i);
          },
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, kNavBarSpace + 20),
          child: Column(
            children: [
              // Header Row
              Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back,
                            color: Color(0xFF5D4037)),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                  Image.asset(
                    'assets/images/logo.png',
                    height: 52,
                    fit: BoxFit.contain,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              const Text(
                'เพิ่มข้อมูลสัตว์หาย',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF4A3428),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'กรอกรายละเอียดเพื่อสร้างประกาศตามหาสัตว์หาย',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF8D7B68),
                ),
              ),
              const SizedBox(height: 20),

              // Main Form Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFEFE8DE)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Section: รูปภาพสัตว์ (สูงสุด 5 รูป)
                      Row(
                        children: [
                          const Text(
                            'รูปภาพสัตว์',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF4A3428),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${_preloadedImageUrls.length + _images.length}/$_maxImages รูป',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF8D7B68),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      MultiImagePickBox(
                        images: _images,
                        existingUrls: _preloadedImageUrls,
                        maxImages: _maxImages,
                        label: 'ถ่ายรูป / เลือกรูปภาพสัตว์ (เพิ่มได้สูงสุด 5 รูป)',
                        onChanged: (list) => setState(() => _images = list),
                        onRemoveExistingUrl: (idx) => setState(() {
                          final next = [..._preloadedImageUrls]..removeAt(idx);
                          _preloadedImageUrls = next;
                        }),
                      ),
                      const SizedBox(height: 20),

                      // Field: ประเภทสัตว์
                      _buildFieldLabel('ประเภทสัตว์ *'),
                      AnimalTypeSelector(
                        selected: _type,
                        selectedColor: const Color(0xFFD3E099),
                        otherController: _otherTypeCtrl,
                        onChanged: (t) => setState(() {
                          if (t != null) _type = t;
                          if (_type != AnimalType.other) {
                            _otherTypeCtrl.clear();
                          }
                        }),
                      ),
                      const SizedBox(height: 16),

                      // Field: ชื่อสัตว์
                      _buildFieldLabel('ชื่อสัตว์ *'),
                      _buildTextField(
                        controller: _nameCtrl,
                        hintText: 'กรอกชื่อสัตว์',
                        icon: Icons.pets_outlined,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'กรุณากรอกชื่อสัตว์'
                            : null,
                      ),
                      const SizedBox(height: 16),

                      // Field: พันธุ์
                      _buildFieldLabel('พันธุ์ *'),
                      _buildTextField(
                        controller: _breedCtrl,
                        hintText: 'เช่น ไทยหลังอาน, เปอร์เซีย, พันธุ์ผสม',
                        icon: Icons.sell_outlined,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'กรุณากรอกพันธุ์'
                            : null,
                      ),
                      const SizedBox(height: 16),

                      if (_animalId.isNotEmpty) ...[
                        TagChip('อ้างอิง Animal ID: $_animalId',
                            color: const Color(0xFFD6E8ED)),
                        const SizedBox(height: 14),
                      ],

                      // ข้อมูลอัตลักษณ์ทางกายภาพ (บทที่ 2.4–2.5)
                      _buildFieldLabel('เพศ'),
                      SexSelector(
                        selected: _sexChip,
                        selectedColor: const Color(0xFFD3E099),
                        otherController: _otherSexCtrl,
                        onChanged: (v) => setState(() {
                          _sexChip = v;
                          if (v != 'อื่น ๆ') _otherSexCtrl.clear();
                        }),
                      ),
                      const SizedBox(height: 14),

                      _buildFieldLabel('ขนาดลำตัว'),
                      BodySizeSelector(
                        selected: _bodySize,
                        selectedColor: const Color(0xFFD3E099),
                        onChanged: (v) => setState(() => _bodySize = v),
                      ),
                      const SizedBox(height: 14),

                      // Field: อายุ (โดยประมาณ)
                      _buildFieldLabel('อายุ (โดยประมาณ)'),
                      AgeInputRow(
                        controller: _ageCtrl,
                        isUnknown: _ageUnknown,
                        onUnknownChanged: (v) =>
                            setState(() => _ageUnknown = v),
                      ),
                      const SizedBox(height: 14),

                      _buildFieldLabel('สีขน'),
                      _buildTextField(
                        controller: _coatColorCtrl,
                        hintText: 'พิมพ์สีขน เช่น น้ำตาลเข้ม, ขาว-ดำ, ส้มสลิด',
                        icon: Icons.palette_outlined,
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('ลวดลาย (เพิ่มเติม)'),
                      _buildTextField(
                        controller: _patternCtrl,
                        hintText: 'เช่น สีล้วน, ลายจุด, ลายเสือ, ถุงเท้าขาว',
                        icon: Icons.texture_outlined,
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('ความยาวขน (เพิ่มเติม)'),
                      _buildTextField(
                        controller: _furLengthCtrl,
                        hintText: 'เช่น ขนสั้น, ขนยาวฟู, ขนหยิก',
                        icon: Icons.waves_outlined,
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('ลักษณะหู (เพิ่มเติม)'),
                      _buildTextField(
                        controller: _earTypeCtrl,
                        hintText: 'เช่น หูตั้ง, หูพับ, หูตก, หูแหว่ง',
                        icon: Icons.hearing_outlined,
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('ลักษณะหาง (เพิ่มเติม)'),
                      _buildTextField(
                        controller: _tailTypeCtrl,
                        hintText: 'เช่น หางยาวตรง, หางม้วน, หางกุด',
                        icon: Icons.auto_awesome_outlined,
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('ตำหนิ / รอยแผลเฉพาะตัว'),
                      _buildTextField(
                        controller: _markCtrl,
                        hintText: 'เช่น ปานขาวหน้าอก ปลอกคอสีแดง',
                        icon: Icons.fingerprint_outlined,
                      ),
                      const SizedBox(height: 16),

                      // Field: โรคประจำตัว
                      _buildFieldLabel('โรคประจำตัว'),
                      _buildTextField(
                        controller: _diseaseCtrl,
                        hintText: 'กรอกโรคประจำตัว (ถ้ามี)',
                        icon: Icons.favorite_border,
                      ),
                      const SizedBox(height: 16),

                      // Field: วันที่หาย
                      _buildFieldLabel('วันที่หาย'),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 14),
                            foregroundColor: const Color(0xFF4A3428),
                            side: const BorderSide(color: Color(0xFFE5DDD0)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: _pickLostDate,
                          icon: const Icon(Icons.event_outlined,
                              size: 20, color: Color(0xFF8D7B68)),
                          label: Text(thaiDate(_lostAt)),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Field: สถานที่พบล่าสุด
                      _buildFieldLabel('สถานที่พบล่าสุด *'),
                      _buildTextField(
                        controller: _placeCtrl,
                        hintText: 'กรอกสถานที่พบล่าสุด',
                        icon: Icons.location_on_outlined,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'กรุณากรอกสถานที่พบล่าสุด'
                            : null,
                      ),
                      const SizedBox(height: 16),

                      // Field: เบอร์โทร
                      _buildFieldLabel('เบอร์โทร *'),
                      _buildTextField(
                        controller: _phoneCtrl,
                        hintText: '08x-xxx-xxxx',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        validator: (v) {
                          final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                          if (digits.isEmpty) return 'กรุณากรอกเบอร์โทรศัพท์';
                          if (digits.length < 9) {
                            return 'กรุณากรอกเบอร์โทรศัพท์อย่างน้อย 9 หลัก';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 6),
                      const Row(
                        children: [
                          Icon(Icons.info_outline,
                              size: 14, color: Color(0xFFA5978B)),
                          SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'ใช้สำหรับการติดต่อกลับเกี่ยวกับการพบสัตว์เท่านั้น',
                              style: TextStyle(
                                  fontSize: 11, color: Color(0xFFA5978B)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Action Buttons
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  Navigator.of(context).maybePop(),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: const Color(0xFFFBF9F6),
                                foregroundColor: const Color(0xFF5D4037),
                                side:
                                    const BorderSide(color: Color(0xFFE5DDD0)),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              child: const Text(
                                'ยกเลิก',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _saving ? null : _saveData,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFDCA1B3),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              child: _saving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'บันทึกข้อมูล',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Color(0xFF4A3428),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      style: const TextStyle(fontSize: 14, color: Color(0xFF4A3428)),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(fontSize: 14, color: Color(0xFFBAAFA6)),
        prefixIcon: Icon(icon, color: const Color(0xFF8D7B68), size: 20),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE5DDD0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE5DDD0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFDCA1B3), width: 1.5),
        ),
      ),
    );
  }
}
