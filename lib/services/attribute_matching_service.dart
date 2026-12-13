import '../models/models.dart';

/// โหมดตรรกะสำหรับ Rule-Based Filtering (บทที่ 2.5 สไลด์หน้า 9)
enum FilterLogicMode {
  /// AND: ต้องตรงทุกเงื่อนไขที่ผู้ใช้ระบุ
  and,

  /// OR: ตรงอย่างน้อยหนึ่งเงื่อนไขที่ผู้ใช้ระบุ
  or,
}

extension FilterLogicModeLabel on FilterLogicMode {
  String get label => switch (this) {
        FilterLogicMode.and => 'AND (ตรงทุกเงื่อนไข)',
        FilterLogicMode.or => 'OR (ตรงอย่างน้อย 1 ข้อ)',
      };
}

/// ชุดคุณลักษณะเชิงหมวดหมู่ของสัตว์ (บทที่ 2.4–2.5)
class AnimalAttributes {
  const AnimalAttributes({
    this.type,
    this.otherAnimalType = '',
    this.age = '',
    this.sex = '',
    this.bodySize = '',
    this.coatColor = '',
    this.pattern = '',
    this.furLength = '',
    this.earType = '',
    this.tailType = '',
  });

  final AnimalType? type;
  final String otherAnimalType;
  final String age;
  final String sex;
  final String bodySize;
  final String coatColor;
  final String pattern;
  final String furLength;
  final String earType;
  final String tailType;

  factory AnimalAttributes.fromLostPet(LostPet p) => AnimalAttributes(
        type: p.type,
        otherAnimalType: p.otherAnimalType,
        age: p.age,
        sex: p.sex,
        bodySize: p.bodySize,
        coatColor: p.coatColor.isNotEmpty
            ? p.coatColor
            : _inferColorFromText('${p.name} ${p.breed} ${p.distinctiveMark}'),
        pattern: p.pattern,
        furLength: p.furLength,
        earType: p.earType,
        tailType: p.tailType,
      );

  factory AnimalAttributes.fromAdoptionPet(AdoptionPet p) => AnimalAttributes(
        type: p.type,
        otherAnimalType: p.otherAnimalType,
        age: p.age,
        sex: p.sex,
        bodySize: p.bodySize,
        coatColor: p.coatColor.isNotEmpty
            ? p.coatColor
            : _inferColorFromText('${p.name} ${p.breed} ${p.health}'),
        pattern: p.pattern,
        furLength: p.furLength,
        earType: p.earType,
        tailType: p.tailType,
      );

  factory AnimalAttributes.fromStrayReport(StrayReport r) => AnimalAttributes(
        type: r.type,
        otherAnimalType: r.otherAnimalType,
        age: r.age,
        sex: r.sex,
        bodySize: r.bodySize,
        coatColor: r.coatColor.isNotEmpty
            ? r.coatColor
            : _inferColorFromText(r.description),
        pattern: r.pattern,
        furLength: r.furLength,
        earType: r.earType,
        tailType: r.tailType,
      );

  static String _inferColorFromText(String text) {
    final t = text.trim();
    if (t.isEmpty) return '';
    for (final color in AnimalIdentityOptions.coatColors) {
      if (t.contains(color)) return color;
    }
    return '';
  }

  bool get hasAnyAttribute =>
      type != null ||
      _isKnown(otherAnimalType) ||
      _isKnown(age) ||
      _isKnown(sex) ||
      _isKnown(bodySize) ||
      _isKnown(coatColor) ||
      _isKnown(pattern) ||
      _isKnown(furLength) ||
      _isKnown(earType) ||
      _isKnown(tailType);
}

/// เกณฑ์การกรองแบบ Attribute-Based / Faceted Search + Rule-Based (AND / OR / NOT)
class AttributeFilter {
  const AttributeFilter({
    this.types = const {},
    this.sex = '',
    this.bodySize = '',
    this.coatColors = const {},
    this.pattern = '',
    this.excludedTypes = const {},
    this.excludedColors = const {},
    this.vaccinatedOnly = false,
    this.sterilizedOnly = false,
    this.logicMode = FilterLogicMode.and,
    this.allowIncompleteData = true,
  });

  final Set<AnimalType> types;
  final String sex;
  final String bodySize;
  final Set<String> coatColors;
  final String pattern;

  /// เงื่อนไข NOT: ตัดประเภทหรือสีที่ไม่ต้องการออก
  final Set<AnimalType> excludedTypes;
  final Set<String> excludedColors;

  final bool vaccinatedOnly;
  final bool sterilizedOnly;
  final FilterLogicMode logicMode;

  /// สไลด์หน้า 9: ควรหลีกเลี่ยงเงื่อนไขเข้มงวดเกินไปเมื่อข้อมูลไม่ครบ
  final bool allowIncompleteData;

  bool get isEmpty =>
      types.isEmpty &&
      !_isKnown(sex) &&
      !_isKnown(bodySize) &&
      coatColors.isEmpty &&
      !_isKnown(pattern) &&
      excludedTypes.isEmpty &&
      excludedColors.isEmpty &&
      !vaccinatedOnly &&
      !sterilizedOnly;

  int get activeFilterCount =>
      (types.isNotEmpty ? 1 : 0) +
      (_isKnown(sex) ? 1 : 0) +
      (_isKnown(bodySize) ? 1 : 0) +
      (coatColors.isNotEmpty ? 1 : 0) +
      (_isKnown(pattern) ? 1 : 0) +
      (excludedTypes.isNotEmpty ? 1 : 0) +
      (excludedColors.isNotEmpty ? 1 : 0) +
      (vaccinatedOnly ? 1 : 0) +
      (sterilizedOnly ? 1 : 0);

  bool matches(
    AnimalAttributes item, {
    bool? vaccinated,
    bool? sterilized,
  }) {
    // 1. เงื่อนไข NOT (ตัดข้อมูลที่ไม่ต้องการออกก่อนเสมอ)
    if (item.type != null && excludedTypes.contains(item.type)) {
      return false;
    }
    if (_isKnown(item.coatColor) && excludedColors.contains(item.coatColor)) {
      return false;
    }

    // 2. รวบรวมผลการตรวจสอบแต่ละมิติ (Facet)
    final checks = <bool>[];

    if (types.isNotEmpty) {
      checks.add(item.type != null && types.contains(item.type));
    }
    if (_isKnown(sex)) {
      if (!_isKnown(item.sex)) {
        checks.add(allowIncompleteData);
      } else {
        checks.add(_textMatches(sex, item.sex));
      }
    }
    if (_isKnown(bodySize)) {
      if (!_isKnown(item.bodySize)) {
        checks.add(allowIncompleteData);
      } else {
        checks.add(item.bodySize == bodySize);
      }
    }
    if (coatColors.isNotEmpty) {
      if (!_isKnown(item.coatColor)) {
        checks.add(allowIncompleteData);
      } else {
        checks.add(coatColors.any((c) => _textMatches(c, item.coatColor)));
      }
    }
    if (_isKnown(pattern)) {
      if (!_isKnown(item.pattern)) {
        checks.add(allowIncompleteData);
      } else {
        checks.add(_textMatches(pattern, item.pattern));
      }
    }
    if (vaccinatedOnly) {
      checks.add(vaccinated == true);
    }
    if (sterilizedOnly) {
      checks.add(sterilized == true);
    }

    if (checks.isEmpty) return true;

    return switch (logicMode) {
      FilterLogicMode.and => checks.every((c) => c),
      FilterLogicMode.or => checks.any((c) => c),
    };
  }
}

/// ผลลัพธ์การวัดความคล้ายคลึงเชิงหมวดหมู่ (Overlap Measure + Weighted Scoring, บทที่ 2.5 หน้า 10)
class OverlapSimilarityResult {
  const OverlapSimilarityResult({
    required this.score,
    required this.matchedCount,
    required this.comparedCount,
    required this.matchedLabels,
  });

  /// คะแนนความคล้ายคลึงแบบถ่วงน้ำหนัก 0.0 – 1.0
  final double score;

  /// จำนวนคุณลักษณะที่ตรงกัน (ค่า 1)
  final int matchedCount;

  /// จำนวนคุณลักษณะที่มีข้อมูลเพียงพอสำหรับการเปรียบเทียบทั้งสองฝั่ง
  final int comparedCount;

  /// ชื่อคุณลักษณะที่ตรงกัน เช่น ["ประเภท: สุนัข", "สีขน: น้ำตาล"]
  final List<String> matchedLabels;

  int get percent => (score * 100).round();
}

/// บริการคำนวณความคล้ายคลึงแบบ Data Similarity / Overlap Measure และ Weighted Scoring
/// (อ้างอิง Boriah et al., 2008; Tunkelang, 2009 — สไลด์บทที่ 2.5 หน้า 10)
class AttributeMatchingService {
  /// เปรียบเทียบคุณลักษณะทีละรายการ:
  /// - ตรงกันให้ค่า 1, ไม่ตรงกันให้ค่า 0
  /// - พิจารณาเฉพาะคุณลักษณะที่มีข้อมูลเพียงพอทั้งสองฝั่ง
  /// - รวมคะแนนแบบถ่วงน้ำหนักตามความสำคัญของแต่ละคุณลักษณะ
  static OverlapSimilarityResult compareOverlap(
    AnimalAttributes query,
    AnimalAttributes candidate,
  ) {
    var weightedMatches = 0.0;
    var totalWeight = 0.0;
    var matchedCount = 0;
    var comparedCount = 0;
    final matchedLabels = <String>[];

    void eval({
      required String label,
      required String? qVal,
      required String? cVal,
      required double weight,
      String? displayValue,
    }) {
      if (!_isKnown(qVal) || !_isKnown(cVal)) return;
      comparedCount++;
      totalWeight += weight;
      final isMatch = _textMatches(qVal!, cVal!);
      if (isMatch) {
        weightedMatches += weight; // ตรงกันให้ค่า 1 * weight
        matchedCount++;
        matchedLabels.add('$label: ${displayValue ?? qVal}');
      }
    }

    eval(
      label: 'ประเภท',
      qVal: query.type?.name,
      cVal: candidate.type?.name,
      weight: 0.25,
      displayValue: query.type == AnimalType.other &&
              _isKnown(query.otherAnimalType)
          ? query.otherAnimalType
          : query.type?.label,
    );
    eval(
      label: 'ชนิดสัตว์',
      qVal: query.otherAnimalType,
      cVal: candidate.otherAnimalType,
      weight: 0.15,
    );
    eval(
      label: 'สีขน',
      qVal: query.coatColor,
      cVal: candidate.coatColor,
      weight: 0.25,
    );
    eval(
      label: 'ขนาด',
      qVal: query.bodySize,
      cVal: candidate.bodySize,
      weight: 0.15,
    );
    eval(
      label: 'เพศ',
      qVal: query.sex,
      cVal: candidate.sex,
      weight: 0.10,
    );
    eval(
      label: 'อายุ',
      qVal: query.age,
      cVal: candidate.age,
      weight: 0.08,
    );
    eval(
      label: 'ลวดลาย',
      qVal: query.pattern,
      cVal: candidate.pattern,
      weight: 0.10,
    );
    eval(
      label: 'ความยาวขน',
      qVal: query.furLength,
      cVal: candidate.furLength,
      weight: 0.05,
    );
    eval(
      label: 'หู',
      qVal: query.earType,
      cVal: candidate.earType,
      weight: 0.05,
    );
    eval(
      label: 'หาง',
      qVal: query.tailType,
      cVal: candidate.tailType,
      weight: 0.05,
    );

    final score = totalWeight > 0 ? (weightedMatches / totalWeight) : 0.0;
    return OverlapSimilarityResult(
      score: score,
      matchedCount: matchedCount,
      comparedCount: comparedCount,
      matchedLabels: matchedLabels,
    );
  }
}

bool _isKnown(String? value) {
  if (value == null) return false;
  final v = value.trim();
  return v.isNotEmpty && v != 'ไม่ระบุ' && v != 'ไม่ทราบ';
}

bool _textMatches(String query, String candidate) {
  final q = query.trim().toLowerCase();
  final c = candidate.trim().toLowerCase();
  if (q.isEmpty || c.isEmpty) return false;
  if (q == c) return true;
  return c.contains(q) || q.contains(c);
}
