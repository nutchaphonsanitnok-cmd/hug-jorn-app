import 'package:flutter_test/flutter_test.dart';
import 'package:stray_animal_app/utils/haversine.dart';

/// Algorithm Validation (หัวข้อ 3.4.2):
/// เทียบผลจากแอปกับค่าที่คำนวณด้วยมือ / ค่าอ้างอิง
void main() {
  test('จุดเดียวกัน ระยะทางต้องเป็น 0', () {
    expect(haversineMeters(13.7563, 100.5018, 13.7563, 100.5018), 0);
  });

  test('ละติจูดต่างกัน 1 องศา ≈ 111.19 กม.', () {
    final d = haversineMeters(13, 100, 14, 100);
    expect(d / 1000, closeTo(111.19, 0.05));
  });

  test('กรุงเทพฯ → เชียงใหม่ ≈ 582 กม. (เส้นตรง)', () {
    final d = haversineMeters(13.7563, 100.5018, 18.7883, 98.9853);
    expect(d / 1000, closeTo(582, 5));
  });

  test('formatDistance', () {
    expect(formatDistance(350), '350 ม.');
    expect(formatDistance(1234), '1.2 กม.');
  });
}
