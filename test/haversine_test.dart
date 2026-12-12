import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:stray_animal_app/models/models.dart';
import 'package:stray_animal_app/utils/haversine.dart';

/// Algorithm Validation (หัวข้อ 3.4.2 และสไลด์ 2.2):
/// เทียบผล Haversine และ K-Nearest Neighbors (KNN)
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

  test('KNN จัดลำดับมูลนิธิใกล้ที่สุดตามค่า K และรองรับความพร้อม', () {
    const origin = LatLng(13.7554, 100.6174);
    final list = [
      Foundation(
        id: 'far',
        name: 'ไกล',
        address: '-',
        licenseNo: '1',
        email: 'a@b.com',
        location: const LatLng(13.8000, 100.6174),
        approved: true,
        acceptingCases: true,
      ),
      Foundation(
        id: 'near-full',
        name: 'ใกล้แต่เต็ม',
        address: '-',
        licenseNo: '2',
        email: 'b@b.com',
        location: const LatLng(13.7560, 100.6174),
        approved: true,
        maxCapacity: 20,
        currentAnimals: 20,
        acceptingCases: true,
      ),
      Foundation(
        id: 'mid-ready',
        name: 'กลางและพร้อม',
        address: '-',
        licenseNo: '3',
        email: 'c@b.com',
        location: const LatLng(13.7600, 100.6174),
        approved: true,
        maxCapacity: 50,
        currentAnimals: 10,
        acceptingCases: true,
      ),
    ];

    final top2Dist = knnNearestFoundations(origin, list, k: 2);
    expect(top2Dist.length, 2);
    expect(top2Dist.first.foundation.id, 'near-full');
    expect(top2Dist[1].foundation.id, 'mid-ready');

    final top2Ready =
        knnNearestFoundations(origin, list, k: 2, prioritizeReady: true);
    expect(top2Ready.first.foundation.id, 'mid-ready');
  });
}
