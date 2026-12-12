import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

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
  final _ageCtrl = TextEditingController();
  final _diseaseCtrl = TextEditingController();
  final _markCtrl = TextEditingController();
  final _placeCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  AnimalType _type = AnimalType.dog;
  String _sex = 'ไม่ระบุ';
  String _bodySize = '';
  String _coatColor = '';
  String _pattern = '';
  String _furLength = '';
  String _earType = '';
  String _tailType = '';
  String _animalId = '';
  String? _preloadedImageUrl;
  DateTime _lostAt = DateTime.now();
  final List<Uint8List> _images = [];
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
      _ageCtrl.text = p.age == 'ไม่ระบุ' ? '' : p.age;
      _markCtrl.text = p.distinctiveMark.isNotEmpty
          ? p.distinctiveMark
          : p.physicalFeatures;
      _type = p.type;
      _sex = p.sex;
      _bodySize = p.bodySize;
      _coatColor = p.coatColor;
      _pattern = p.pattern;
      _furLength = p.furLength;
      _earType = p.earType;
      _tailType = p.tailType;
      _preloadedImageUrl = p.imageUrl;
      if (p.image != null) _images.add(p.image!);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _breedCtrl.dispose();
    _ageCtrl.dispose();
    _diseaseCtrl.dispose();
    _markCtrl.dispose();
    _placeCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_images.length >= _maxImages) {
      showSnack(context, 'อัปโหลดได้สูงสุด $_maxImages รูป');
      return;
    }

    final picker = ImagePicker();
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('ถ่ายภาพด้วยกล้อง'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('เลือกจากคลังภาพ'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );

      if (source == null) return;
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 85,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        if (!mounted) return;
        setState(() => _images.add(bytes));
      }
    } catch (_) {
      if (mounted) {
        showSnack(context, 'ไม่สามารถเลือกรูปภาพได้');
      }
    }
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
      breed: _breedCtrl.text.trim(),
      sex: _sex,
      bodySize: _bodySize,
      coatColor: _coatColor,
      pattern: _pattern,
      furLength: _furLength,
      earType: _earType,
      tailType: _tailType,
      distinctiveMark: _markCtrl.text.trim(),
      lostAt: _lostAt,
      lastSeenPlace: _placeCtrl.text.trim(),
      contact: _phoneCtrl.text.trim(),
      age: _ageCtrl.text.trim().isEmpty ? 'ไม่ระบุ' : _ageCtrl.text.trim(),
      disease:
          _diseaseCtrl.text.trim().isEmpty ? 'ไม่มี' : _diseaseCtrl.text.trim(),
      image: _images.isNotEmpty ? _images.first : null,
      images: List<Uint8List>.unmodifiable(_images),
      imageUrl: _images.isEmpty ? _preloadedImageUrl : null,
      imageUrls: _images.isEmpty &&
              _preloadedImageUrl != null &&
              _preloadedImageUrl!.isNotEmpty
          ? [_preloadedImageUrl!]
          : const [],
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
                            '${_images.length}/$_maxImages รูป',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF8D7B68),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      GestureDetector(
                        onTap: _images.isEmpty ? _pickImage : null,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              vertical: 18, horizontal: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFBF9F6),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFFD6CBC0),
                              width: 1.2,
                            ),
                          ),
                          child: _images.isNotEmpty
                              ? Column(
                                  children: [
                                    SizedBox(
                                      height: 120,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: _images.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(width: 10),
                                        itemBuilder: (ctx, idx) => Stack(
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              child: Image.memory(
                                                _images[idx],
                                                width: 120,
                                                height: 120,
                                                fit: BoxFit.cover,
                                              ),
                                            ),
                                            Positioned(
                                              top: 4,
                                              right: 4,
                                              child: GestureDetector(
                                                onTap: () => setState(() =>
                                                    _images.removeAt(idx)),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.all(4),
                                                  decoration:
                                                      const BoxDecoration(
                                                    color: Colors.black54,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(
                                                    Icons.close,
                                                    size: 14,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (_images.length < _maxImages) ...[
                                      const SizedBox(height: 12),
                                      ElevatedButton.icon(
                                        onPressed: _pickImage,
                                        icon: const Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 18),
                                        label: const Text('เพิ่มรูปภาพ'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFFD3E099),
                                          foregroundColor:
                                              const Color(0xFF3B4E1B),
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                )
                              : Column(
                                  children: [
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Icon(
                                          Icons.photo_outlined,
                                          size: 52,
                                          color: const Color(0xFF9E8E7F)
                                              .withValues(alpha: 0.7),
                                        ),
                                        Positioned(
                                          right: -4,
                                          bottom: -2,
                                          child: Container(
                                            padding: const EdgeInsets.all(2),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFE28B9F),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.add,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'อัปโหลดรูปภาพ',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF5D4037),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    ElevatedButton.icon(
                                      onPressed: _pickImage,
                                      icon: const Icon(Icons.image_outlined,
                                          size: 18),
                                      label: const Text(
                                        'เลือกรูปภาพ',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFFD3E099),
                                        foregroundColor:
                                            const Color(0xFF3B4E1B),
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 22, vertical: 10),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      '* สามารถอัปโหลดได้สูงสุด 5 รูป (ขนาดไม่เกิน 10 MB ต่อรูป)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFFA5978B),
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Field: ประเภทสัตว์
                      _buildFieldLabel('ประเภทสัตว์ *'),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final t in AnimalType.values)
                            ChoiceChip(
                              label: Text(t.label),
                              selected: _type == t,
                              selectedColor: const Color(0xFFD3E099),
                              onSelected: (_) => setState(() => _type = t),
                            ),
                        ],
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
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final s in AnimalIdentityOptions.sexes)
                            ChoiceChip(
                              label: Text(s),
                              selected: _sex == s,
                              selectedColor: const Color(0xFFD3E099),
                              onSelected: (_) => setState(() => _sex = s),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('ขนาดลำตัว'),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final sz in AnimalIdentityOptions.bodySizes)
                            ChoiceChip(
                              label: Text('ขนาด$sz'),
                              selected: _bodySize == sz,
                              selectedColor: const Color(0xFFD3E099),
                              onSelected: (v) =>
                                  setState(() => _bodySize = v ? sz : ''),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('สีขน'),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final c in AnimalIdentityOptions.coatColors)
                            ChoiceChip(
                              label:
                                  Text(c, style: const TextStyle(fontSize: 12)),
                              selected: _coatColor == c,
                              selectedColor: const Color(0xFFD3E099),
                              onSelected: (v) =>
                                  setState(() => _coatColor = v ? c : ''),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('ลวดลาย / ความยาวขน / หู / หาง (เพิ่มเติม)'),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final p in AnimalIdentityOptions.patterns)
                            ChoiceChip(
                              label:
                                  Text(p, style: const TextStyle(fontSize: 11.5)),
                              selected: _pattern == p,
                              onSelected: (v) =>
                                  setState(() => _pattern = v ? p : ''),
                            ),
                          for (final fl in AnimalIdentityOptions.furLengths)
                            ChoiceChip(
                              label: Text(fl,
                                  style: const TextStyle(fontSize: 11.5)),
                              selected: _furLength == fl,
                              onSelected: (v) =>
                                  setState(() => _furLength = v ? fl : ''),
                            ),
                          for (final e in AnimalIdentityOptions.earTypes)
                            ChoiceChip(
                              label:
                                  Text(e, style: const TextStyle(fontSize: 11.5)),
                              selected: _earType == e,
                              onSelected: (v) =>
                                  setState(() => _earType = v ? e : ''),
                            ),
                          for (final t in AnimalIdentityOptions.tailTypes)
                            ChoiceChip(
                              label:
                                  Text(t, style: const TextStyle(fontSize: 11.5)),
                              selected: _tailType == t,
                              onSelected: (v) =>
                                  setState(() => _tailType = v ? t : ''),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      _buildFieldLabel('ตำหนิ / รอยแผลเฉพาะตัว'),
                      _buildTextField(
                        controller: _markCtrl,
                        hintText: 'เช่น ปานขาวหน้าอก ปลอกคอสีแดง',
                        icon: Icons.fingerprint_outlined,
                      ),
                      const SizedBox(height: 16),

                      // Field: อายุ
                      _buildFieldLabel('อายุ'),
                      _buildTextField(
                        controller: _ageCtrl,
                        hintText: 'เช่น 2 ปี, 6 เดือน',
                        icon: Icons.calendar_today_outlined,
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
