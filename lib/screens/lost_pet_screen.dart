import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/attribute_matching_service.dart';
import '../services/gemini_search_service.dart';
import '../services/similarity_service.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'add_lost_pet_screen.dart';
import 'home_shell.dart';
import 'lost_pet_detail_screen.dart';

/// หน้าตามหาสัตว์หาย (สไลด์บทที่ 2.5 หน้า 9–10 และ Mockup หน้า 14):
/// - โหมด 1: ค้นหาจากคุณลักษณะด้วย Faceted Search (AND / OR / NOT) + Overlap Measure (1/0)
/// - โหมด 2: ค้นหาจากภาพ (Image Similarity)
class LostPetScreen extends StatefulWidget {
  const LostPetScreen({super.key});

  @override
  State<LostPetScreen> createState() => _LostPetScreenState();
}

class _Match {
  _Match(this.pet, this.score, {this.detail = ''});
  final LostPet pet;
  final double score;
  final String detail;
}

class _LostPetScreenState extends State<LostPetScreen> {
  final _store = AppStore.instance;
  final _signatureCache = <String, ImageSignature?>{};

  int _searchMode = 0; // 0 = ค้นหาจากลักษณะ, 1 = ค้นหาจากภาพ
  bool _isGrid = false; // false = List, true = Grid (รูปใหญ่)
  Uint8List? _queryImage;
  bool _searching = false;
  List<_Match>? _results;

  // เงื่อนไขค้นหาจากลักษณะของสัตว์
  AnimalType? _qType;
  String _qSexChip = '';
  String _qBodySize = '';
  bool _qAgeUnknown = false;

  final _otherTypeCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _coatColorCtrl = TextEditingController();
  final _patternCtrl = TextEditingController();
  final _furLengthCtrl = TextEditingController();
  final _earTypeCtrl = TextEditingController();
  final _tailTypeCtrl = TextEditingController();

  @override
  void dispose() {
    for (final c in [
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

  Future<ImageSignature?> _signatureOf(LostPet p) async {
    if (_signatureCache.containsKey(p.id)) return _signatureCache[p.id];
    final fromFirestore = ImageSignature.fromMap(p.signatureData);
    if (fromFirestore != null) {
      return _signatureCache[p.id] = fromFirestore;
    }
    final img = p.primaryImage ?? decodeDataUri(p.primaryImageUrl);
    final sig = img != null
        ? await compute(SimilarityService.fromBytes, img)
        : SimilarityService.fromColor(p.seedColor);
    return _signatureCache[p.id] = sig;
  }

  Future<void> _searchByImage() async {
    final q = _queryImage;
    if (q == null) return;
    setState(() => _searching = true);

    final pets = [..._store.lostPets];
    if (pets.isEmpty) {
      if (!mounted) return;
      setState(() {
        _results = const [];
        _searching = false;
      });
      return;
    }

    // 1. ค้นหาความคล้ายคลึงด้วยภาพผ่าน API ก่อนเพื่อความแม่นยำสูง (ชนิดสัตว์/สายพันธุ์/สีขน/ลักษณะ)
    final apiMatches = await GeminiSearchService.matchLostPetsByImage(
      queryImage: q,
      lostPets: pets,
    );

    if (apiMatches != null) {
      final byId = {for (final p in pets) p.id: p};
      final matches = <_Match>[];
      for (final item in apiMatches) {
        final pet = byId[item.petId];
        if (pet != null) {
          matches.add(_Match(pet, item.score, detail: item.detail));
        }
      }
      // กรองรายการที่ไม่ตรงเลยออกหากไม่มีตัวไหนใกล้เคียง หรือแสดงเรียงลำดับตามความคล้ายเหมือนเดิม
      matches.sort((a, b) => b.score.compareTo(a.score));
      final filtered = matches.where((m) => m.score >= 0.18).toList();
      if (!mounted) return;
      setState(() {
        _results = filtered;
        _searching = false;
      });
      return;
    }

    // 2. กรณีออฟไลน์/เชื่อมต่อ API ไม่ได้ ใช้การเปรียบเทียบในเครื่องเป็นตัวสำรองอัตโนมัติ
    final qSig = await compute(SimilarityService.fromBytes, q);
    if (qSig == null) {
      if (mounted) {
        setState(() => _searching = false);
        showSnack(context, 'ไม่สามารถอ่านไฟล์รูปภาพได้');
      }
      return;
    }

    final matches = <_Match>[];
    for (final p in pets) {
      final s = await _signatureOf(p);
      if (s != null) {
        matches.add(_Match(p, SimilarityService.compare(qSig, s),
            detail: 'เทียบจากสีขนและโครงสร้างภาพ'));
      }
    }
    matches.sort((a, b) => b.score.compareTo(a.score));

    if (!mounted) return;
    setState(() {
      _results = matches;
      _searching = false;
    });
  }

  void _searchByAttributes() {
    final otherType =
        _qType == AnimalType.other ? _otherTypeCtrl.text.trim() : '';
    final resolvedSex = SexSelector.resolve(_qSexChip);
    final resolvedAge = AgeInputRow.resolve(_qAgeUnknown, _ageCtrl.text);
    final coatColor = _coatColorCtrl.text.trim();
    final pattern = _patternCtrl.text.trim();
    final furLength = _furLengthCtrl.text.trim();
    final earType = _earTypeCtrl.text.trim();
    final tailType = _tailTypeCtrl.text.trim();

    final queryAttrs = AnimalAttributes(
      type: _qType,
      otherAnimalType: otherType,
      age: resolvedAge,
      sex: resolvedSex,
      bodySize: _qBodySize,
      coatColor: coatColor,
      pattern: pattern,
      furLength: furLength,
      earType: earType,
      tailType: tailType,
    );

    final filter = AttributeFilter(
      types: _qType != null ? {_qType!} : const {},
      sex: resolvedSex,
      bodySize: _qBodySize,
      coatColors: coatColor.isNotEmpty ? {coatColor} : const {},
      pattern: pattern,
      allowIncompleteData: true,
    );

    if (!queryAttrs.hasAnyAttribute) {
      showSnack(context, 'กรุณาเลือกลักษณะอย่างน้อย 1 ข้อเพื่อค้นหา');
      return;
    }

    final matches = <_Match>[];
    for (final p in _store.lostPets) {
      final candidate = AnimalAttributes.fromLostPet(p);
      if (!filter.matches(candidate)) continue;

      final overlap =
          AttributeMatchingService.compareOverlap(queryAttrs, candidate);
      final detail = overlap.comparedCount > 0
          ? 'ตรง ${overlap.matchedCount}/${overlap.comparedCount} ลักษณะ'
              '${overlap.matchedLabels.isNotEmpty ? ' (${overlap.matchedLabels.take(3).join(', ')})' : ''}'
          : 'ข้อมูลลักษณะยังไม่ครบถ้วน';
      matches.add(_Match(p, overlap.score, detail: detail));
    }

    matches.sort((a, b) => b.score.compareTo(a.score));
    setState(() => _results = matches);
  }

  void _resetAttributeSearch() {
    for (final c in [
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
      _qType = null;
      _qSexChip = '';
      _qBodySize = '';
      _qAgeUnknown = false;
      _results = null;
    });
  }

  void _openLostPetForm() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const AddLostPetScreen(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final allLost = _store.lostPets;
          final showingResults = _results != null;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, kNavBarSpace),
            children: [
              const ScreenHeader(
                title: 'ตามหาสัตว์หาย',
                subtitle: 'ค้นหาจากลักษณะเด่นของน้อง หรือค้นหาด้วยรูปภาพ',
              ),
              const SizedBox(height: 12),

              // ปุ่ม + แจ้งสัตว์หาย (สีเขียวมะกอกตาม Mockup หน้า 14)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFBED37F),
                  foregroundColor: AppColors.brown,
                ),
                onPressed: _openLostPetForm,
                icon: const Icon(Icons.add),
                label: const Text('แจ้งสัตว์หาย / สร้างประกาศ'),
              ),
              const SizedBox(height: 12),

              // สลับโหมดการค้นหา: คุณลักษณะ (สไลด์ 9–10) vs รูปภาพ (สไลด์ 14)
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      icon: Icon(Icons.tune, size: 18),
                      label: Text('ค้นหาจากลักษณะ'),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: Icon(Icons.image_search, size: 18),
                      label: Text('ค้นหาจากภาพ'),
                    ),
                  ],
                  selected: {_searchMode},
                  onSelectionChanged: (s) => setState(() {
                    _searchMode = s.first;
                    _results = null;
                  }),
                ),
              ),
              const SizedBox(height: 12),

              if (_searchMode == 0)
                _buildAttributeSearchCard()
              else
                _buildImageSearchCard(),

              // ส่วนที่ 1: ผลการค้นหาพร้อม % ความคล้ายคลึง (Mockup หน้า 14)
              if (showingResults) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ผลการค้นหา (${_results!.length} รายการ)',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _results = null),
                      child: const Text('ล้างผลค้นหา',
                          style: TextStyle(fontSize: 12)),
                    ),
                    ViewModeTogglePill(
                      isGrid: _isGrid,
                      onChanged: (v) => setState(() => _isGrid = v),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F1E7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline,
                          size: 16, color: AppColors.muted),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'คะแนนความคล้ายเป็นเพียงข้อมูลช่วยจัดอันดับ ไม่ได้ยืนยันว่าเป็นสัตว์ตัวเดียวกัน',
                          style:
                              TextStyle(fontSize: 11, color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_results!.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search_off_rounded,
                              size: 36, color: AppColors.muted),
                          SizedBox(height: 6),
                          Text(
                            'ค้นหาไม่พบ',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.brown,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_isGrid)
                  _buildLostPetGrid(_results!)
                else
                  for (final m in _results!)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _LostPetTile(match: m),
                    ),
              ],

              // ส่วนที่ 2: น้อง ๆ ที่หายไป (แสดงเสมอตาม Mockup หน้า 14)
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'น้อง ๆ ที่หายไป (${allLost.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                  ViewModeTogglePill(
                    isGrid: _isGrid,
                    onChanged: (v) => setState(() => _isGrid = v),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (allLost.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('ยังไม่มีประกาศสัตว์หาย')),
                )
              else if (_isGrid)
                _buildLostPetGrid([for (final p in allLost) _Match(p, -1)])
              else
                for (final p in allLost)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LostPetTile(match: _Match(p, -1)),
                  ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAttributeSearchCard() {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'เลือกลักษณะของน้องที่ตามหา',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              TextButton(
                onPressed: _resetAttributeSearch,
                child: const Text('ล้างค่า', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const Text('ประเภทสัตว์',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          AnimalTypeSelector(
            selected: _qType,
            allowDeselect: true,
            otherController: _otherTypeCtrl,
            onChanged: (v) => setState(() {
              _qType = v;
              if (v != AnimalType.other) _otherTypeCtrl.clear();
            }),
          ),
          const SizedBox(height: 12),
          const Text('เพศ',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          SexSelector(
            selected: _qSexChip,
            allowDeselect: true,
            onChanged: (v) => setState(() => _qSexChip = v),
          ),
          const SizedBox(height: 12),
          const Text('ขนาดลำตัว',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          BodySizeSelector(
            selected: _qBodySize,
            allowDeselect: true,
            onChanged: (v) => setState(() => _qBodySize = v),
          ),
          const SizedBox(height: 12),
          const Text('อายุ (โดยประมาณ)',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          AgeInputRow(
            controller: _ageCtrl,
            isUnknown: _qAgeUnknown,
            onUnknownChanged: (v) => setState(() => _qAgeUnknown = v),
          ),
          const SizedBox(height: 12),
          const Text('สีขน',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          TextField(
            controller: _coatColorCtrl,
            decoration: const InputDecoration(
              hintText: 'พิมพ์สีขน เช่น น้ำตาลเข้ม, ขาว-ดำ, ส้มสลิด',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text(
              'ลักษณะเพิ่มเติม (ลวดลาย / ขน / หู / หาง)',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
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
                  hintText: 'เช่น หูตั้ง, หูพับ, หูตก, หูแหว่งข้างซ้าย',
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
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _searchByAttributes,
            icon: const Icon(Icons.search),
            label: const Text('ค้นหาสัตว์ที่คล้ายกัน'),
          ),
        ],
      ),
    );
  }

  Widget _buildLostPetGrid(List<_Match> items) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (_, i) => _LostPetGridCard(match: items[i]),
    );
  }

  Widget _buildImageSearchCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ImagePickBox(
          bytes: _queryImage,
          height: 115,
          onPicked: (b) => setState(() {
            _queryImage = b;
            _results = null;
          }),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _queryImage == null || _searching ? null : _searchByImage,
          child: _searching
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5))
              : const Text('ค้นหาจากภาพ'),
        ),
      ],
    );
  }
}

void _openLostPetGallery(BuildContext context, LostPet p) {
  showFullScreenGallery(
    context,
    bytesList: p.allImages,
    imageUrls: p.allImageUrls,
    title: p.name,
    subtitle: '${p.typeLabel} · ${p.breed} · หายเมื่อ ${thaiDate(p.lostAt)}',
    badges: [
      p.statusLabel,
      if (p.coatColor.isNotEmpty) 'สี${p.coatColor}',
      if (p.bodySize.isNotEmpty) 'ขนาด${p.bodySize}',
      if (p.animalId.isNotEmpty) 'ID: ${p.animalId}',
    ],
    description:
        'พบล่าสุด: ${p.lastSeenPlace} · ติดต่อ: ${p.contact}${p.distinctiveMark.isNotEmpty ? ' · ตำหนิ: ${p.distinctiveMark}' : ''}',
  );
}

class _LostPetTile extends StatelessWidget {
  const _LostPetTile({required this.match});
  final _Match match;

  Color _badgeColor(int pct) {
    if (pct >= 80) return AppColors.green;
    if (pct >= 60) return AppColors.yellow;
    return AppColors.pink;
  }

  @override
  Widget build(BuildContext context) {
    final p = match.pet;
    final pct = (match.score * 100).round();
    final photoCount =
        p.allImages.isNotEmpty ? p.allImages.length : p.allImageUrls.length;
    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LostPetDetailScreen(pet: p)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: photoCount > 0 ? () => _openLostPetGallery(context, p) : null,
            child: Stack(
              children: [
                PhotoBox(
                    bytes: p.primaryImage,
                    imageUrl: p.primaryImageUrl,
                    width: 58,
                    height: 58),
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
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (p.isFound)
                      const TagChip('พบแล้ว', color: Color(0xFFDCF5E3)),
                  ],
                ),
                Text(
                  'พบที่ ${p.lastSeenPlace} · ${thaiDate(p.lostAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                if (match.detail.isNotEmpty)
                  Text(
                    match.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.berry,
                        fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          if (match.score >= 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _badgeColor(pct),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('$pct%',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ],
        ],
      ),
    );
  }
}

class _LostPetGridCard extends StatelessWidget {
  const _LostPetGridCard({required this.match});
  final _Match match;

  Color _badgeColor(int pct) {
    if (pct >= 80) return AppColors.green;
    if (pct >= 60) return AppColors.yellow;
    return AppColors.pink;
  }

  @override
  Widget build(BuildContext context) {
    final p = match.pet;
    final pct = (match.score * 100).round();
    final photoCount =
        p.allImages.isNotEmpty ? p.allImages.length : p.allImageUrls.length;

    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LostPetDetailScreen(pet: p)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    onTap: photoCount > 0
                        ? () => _openLostPetGallery(context, p)
                        : null,
                    child: PhotoBox(
                      bytes: p.primaryImage,
                      imageUrl: p.primaryImageUrl,
                      width: double.infinity,
                      height: double.infinity,
                      radius: 0,
                    ),
                  ),
                  if (match.score >= 0)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: _badgeColor(pct),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$pct%',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 11.5),
                        ),
                      ),
                    ),
                  if (photoCount > 0)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: GestureDetector(
                        onTap: () => _openLostPetGallery(context, p),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.fullscreen,
                                  color: Colors.white, size: 13),
                              if (photoCount > 1) ...[
                                const SizedBox(width: 3),
                                Text(
                                  '$photoCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (p.isFound)
                        const Icon(Icons.check_circle,
                            size: 14, color: Color(0xFF34A853)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    p.lastSeenPlace,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                  Text(
                    thaiDate(p.lostAt),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 10.5, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
