import 'package:flutter_test/flutter_test.dart';
import 'package:stray_animal_app/models/models.dart';
import 'package:stray_animal_app/services/attribute_matching_service.dart';

/// Algorithm Validation สำหรับบทที่ 2.5 (สไลด์หน้า 9–10):
/// - Attribute-Based / Faceted Filtering + Rule-Based (AND / OR / NOT)
/// - Categorical Data Similarity (Overlap Measure 1/0) + Weighted Scoring
void main() {
  const dogBrownMedium = AnimalAttributes(
    type: AnimalType.dog,
    sex: 'ผู้',
    bodySize: 'กลาง',
    coatColor: 'น้ำตาล',
    pattern: 'สีล้วน',
    earType: 'หูตก',
    tailType: 'หางม้วน',
  );

  const catOrangeSmall = AnimalAttributes(
    type: AnimalType.cat,
    sex: 'เมีย',
    bodySize: 'เล็ก',
    coatColor: 'ส้ม',
    pattern: 'ลายเสือ',
    earType: 'หูตั้ง',
    tailType: 'หางยาวตรง',
  );

  test('Rule-Based AND ต้องตรงทุกเงื่อนไข', () {
    const filter = AttributeFilter(
      types: {AnimalType.dog},
      coatColors: {'น้ำตาล'},
      bodySize: 'กลาง',
      logicMode: FilterLogicMode.and,
    );
    expect(filter.matches(dogBrownMedium), isTrue);
    expect(filter.matches(catOrangeSmall), isFalse);
  });

  test('Rule-Based OR ตรงอย่างน้อยหนึ่งเงื่อนไข', () {
    const filter = AttributeFilter(
      types: {AnimalType.cat},
      coatColors: {'น้ำตาล'},
      logicMode: FilterLogicMode.or,
    );
    expect(filter.matches(dogBrownMedium), isTrue);
    expect(filter.matches(catOrangeSmall), isTrue);
  });

  test('Rule-Based NOT ตัดข้อมูลที่ไม่ต้องการออก', () {
    const filter = AttributeFilter(
      excludedTypes: {AnimalType.cat},
    );
    expect(filter.matches(dogBrownMedium), isTrue);
    expect(filter.matches(catOrangeSmall), isFalse);
  });

  test('Overlap Measure: คุณลักษณะตรงกันทั้งหมดต้องได้ 1.0 (100%)', () {
    final res = AttributeMatchingService.compareOverlap(
      dogBrownMedium,
      dogBrownMedium,
    );
    expect(res.score, closeTo(1.0, 1e-6));
    expect(res.matchedCount, res.comparedCount);
    expect(res.percent, 100);
  });

  test('Overlap Measure: ไม่ตรงกันเลยต้องได้ 0.0 (0%)', () {
    final res = AttributeMatchingService.compareOverlap(
      dogBrownMedium,
      catOrangeSmall,
    );
    expect(res.score, 0.0);
    expect(res.matchedCount, 0);
  });

  test('Overlap Measure: พิจารณาเฉพาะคุณลักษณะที่มีข้อมูลเพียงพอทั้งสองฝั่ง', () {
    const partialQuery = AnimalAttributes(
      type: AnimalType.dog,
      coatColor: 'น้ำตาล',
    );
    const partialCandidate = AnimalAttributes(
      type: AnimalType.dog,
      coatColor: 'ดำ',
    );
    final res = AttributeMatchingService.compareOverlap(
      partialQuery,
      partialCandidate,
    );
    // ประเภทตรง (0.25) สีไม่ตรง (0.25) => 0.25 / 0.50 = 0.50
    expect(res.comparedCount, 2);
    expect(res.matchedCount, 1);
    expect(res.score, closeTo(0.5, 1e-6));
  });
}
