import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/attribute_matching_service.dart';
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

  int _searchMode = 0; // 0 = คุณลักษณะ (Overlap + AND/OR/NOT), 1 = จากภาพ
  Uint8List? _queryImage;
  bool _searching = false;
  List<_Match>? _results;

  // Faceted / Rule-Based Filter + Overlap Query State (สไลด์หน้า 9–10)
  AnimalType? _qType;
  String _qSex = '';
  String _qBodySize = '';
  String _qCoatColor = '';
  String _qPattern = '';
  String _qEarType = '';
  String _qTailType = '';
  FilterLogicMode _logicMode = FilterLogicMode.and;
  final Set<AnimalType> _notTypes = {};
  final Set<String> _notColors = {};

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

    final qSig = await compute(SimilarityService.fromBytes, q);
    if (qSig == null) {
      if (mounted) {
        setState(() => _searching = false);
        showSnack(context, 'ไม่สามารถอ่านไฟล์รูปภาพได้');
      }
      return;
    }

    final matches = <_Match>[];
    for (final p in _store.lostPets) {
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
    final queryAttrs = AnimalAttributes(
      type: _qType,
      sex: _qSex,
      bodySize: _qBodySize,
      coatColor: _qCoatColor,
      pattern: _qPattern,
      earType: _qEarType,
      tailType: _qTailType,
    );

    final filter = AttributeFilter(
      types: _qType != null ? {_qType!} : const {},
      sex: _qSex,
      bodySize: _qBodySize,
      coatColors: _qCoatColor.isNotEmpty ? {_qCoatColor} : const {},
      pattern: _qPattern,
      excludedTypes: _notTypes,
      excludedColors: _notColors,
      logicMode: _logicMode,
      allowIncompleteData: true,
    );

    if (!queryAttrs.hasAnyAttribute && filter.isEmpty) {
      showSnack(context, 'กรุณาเลือกคุณลักษณะอย่างน้อย 1 ข้อเพื่อค้นหาและจัดอันดับ');
      return;
    }

    final matches = <_Match>[];
    for (final p in _store.lostPets) {
      final candidate = AnimalAttributes.fromLostPet(p);
      if (!filter.matches(candidate)) continue;

      if (queryAttrs.hasAnyAttribute) {
        final overlap =
            AttributeMatchingService.compareOverlap(queryAttrs, candidate);
        final detail = overlap.comparedCount > 0
            ? 'ตรง ${overlap.matchedCount}/${overlap.comparedCount} คุณลักษณะ'
                '${overlap.matchedLabels.isNotEmpty ? ' (${overlap.matchedLabels.take(3).join(', ')})' : ''}'
            : 'ข้อมูลคุณลักษณะไม่ครบถ้วน (แสดงตามเงื่อนไขผ่อนปรน)';
        matches.add(_Match(p, overlap.score, detail: detail));
      } else {
        matches.add(_Match(p, 1.0, detail: 'ผ่านเงื่อนไขกรอง NOT'));
      }
    }

    matches.sort((a, b) => b.score.compareTo(a.score));
    setState(() => _results = matches);
  }

  void _resetAttributeSearch() {
    setState(() {
      _qType = null;
      _qSex = '';
      _qBodySize = '';
      _qCoatColor = '';
      _qPattern = '';
      _qEarType = '';
      _qTailType = '';
      _logicMode = FilterLogicMode.and;
      _notTypes.clear();
      _notColors.clear();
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
                subtitle: 'ค้นหาด้วยคุณลักษณะ (Overlap / AND-OR-NOT) หรือจากภาพ',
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
                      label: Text('คุณลักษณะ (Overlap)'),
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
                    Text(
                      'ผลการค้นหา (${_results!.length} รายการ)',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setState(() => _results = null),
                      child: const Text('ล้างผลค้นหา',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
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
                        child: Text('ไม่พบประกาศที่ตรงกับเงื่อนไขการกรอง')),
                  ),
                for (final m in _results!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LostPetTile(match: m),
                  ),
              ],

              // ส่วนที่ 2: น้อง ๆ ที่หายไป (แสดงเสมอตาม Mockup หน้า 14)
              const SizedBox(height: 18),
              const Text(
                'น้อง ๆ ที่หายไป',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 10),
              if (allLost.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('ยังไม่มีประกาศสัตว์หาย')),
                ),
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
                  'กรองหลายมิติ & วัดความคล้าย (Overlap 1/0)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              TextButton(
                onPressed: _resetAttributeSearch,
                child: const Text('รีเซ็ต', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const Text('ประเภทสัตว์',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final t in AnimalType.values)
                ChoiceChip(
                  label: Text(t.label, style: const TextStyle(fontSize: 12)),
                  selected: _qType == t,
                  onSelected: (v) => setState(() {
                    _qType = v ? t : null;
                    if (v) _notTypes.remove(t);
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('เพศและขนาดลำตัว',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final sx in const ['ผู้', 'เมีย'])
                ChoiceChip(
                  label: Text('เพศ$sx', style: const TextStyle(fontSize: 12)),
                  selected: _qSex == sx,
                  onSelected: (v) => setState(() => _qSex = v ? sx : ''),
                ),
              for (final sz in AnimalIdentityOptions.bodySizes)
                ChoiceChip(
                  label: Text('ขนาด$sz', style: const TextStyle(fontSize: 12)),
                  selected: _qBodySize == sz,
                  onSelected: (v) => setState(() => _qBodySize = v ? sz : ''),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('สีขน',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in AnimalIdentityOptions.coatColors)
                ChoiceChip(
                  label: Text(c, style: const TextStyle(fontSize: 11.5)),
                  selected: _qCoatColor == c,
                  onSelected: (v) => setState(() {
                    _qCoatColor = v ? c : '';
                    if (v) _notColors.remove(c);
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text(
              'ตัวเลือกขั้นสูง: ลวดลาย / หู / หาง & กฎ AND / OR / NOT',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in AnimalIdentityOptions.patterns)
                      ChoiceChip(
                        label: Text(p, style: const TextStyle(fontSize: 11.5)),
                        selected: _qPattern == p,
                        onSelected: (v) =>
                            setState(() => _qPattern = v ? p : ''),
                      ),
                    for (final e in AnimalIdentityOptions.earTypes)
                      ChoiceChip(
                        label: Text(e, style: const TextStyle(fontSize: 11.5)),
                        selected: _qEarType == e,
                        onSelected: (v) =>
                            setState(() => _qEarType = v ? e : ''),
                      ),
                    for (final t in AnimalIdentityOptions.tailTypes)
                      ChoiceChip(
                        label: Text(t, style: const TextStyle(fontSize: 11.5)),
                        selected: _qTailType == t,
                        onSelected: (v) =>
                            setState(() => _qTailType = v ? t : ''),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('ตรรกะการกรอง (Rule-Based: AND / OR)',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final mode in FilterLogicMode.values)
                      ChoiceChip(
                        label: Text(mode.label,
                            style: const TextStyle(fontSize: 11.5)),
                        selected: _logicMode == mode,
                        selectedColor: AppColors.yellow,
                        onSelected: (_) => setState(() => _logicMode = mode),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('เงื่อนไข NOT (ตัดข้อมูลที่ไม่ต้องการออก)',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in AnimalType.values)
                      FilterChip(
                        label: Text('ไม่ใช่${t.label}',
                            style: const TextStyle(fontSize: 11.5)),
                        selected: _notTypes.contains(t),
                        selectedColor: const Color(0xFFFFDAD6),
                        onSelected: (v) => setState(() {
                          if (v) {
                            _notTypes.add(t);
                            if (_qType == t) _qType = null;
                          } else {
                            _notTypes.remove(t);
                          }
                        }),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _searchByAttributes,
            icon: const Icon(Icons.search),
            label: const Text('ค้นหาและจัดอันดับความคล้ายคลึง'),
          ),
        ],
      ),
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
    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LostPetDetailScreen(pet: p)),
      ),
      child: Row(
        children: [
          PhotoBox(
              bytes: p.primaryImage,
              imageUrl: p.primaryImageUrl,
              width: 54,
              height: 54),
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
