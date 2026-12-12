import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/models.dart';

/// รัศมีเฉลี่ยของโลก (เมตร)
const double earthRadiusMeters = 6371000;

/// คำนวณระยะทางระหว่างพิกัด 2 จุดบนผิวโลกด้วยสูตร Haversine (หน่วย: เมตร)
///
///   a = sin²(Δφ/2) + cos φ1 · cos φ2 · sin²(Δλ/2)
///   c = 2 · atan2(√a, √(1−a))
///   d = R · c
double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  double rad(double deg) => deg * math.pi / 180;

  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final sinLat = math.sin(dLat / 2);
  final sinLon = math.sin(dLon / 2);

  final a = sinLat * sinLat +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * sinLon * sinLon;
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusMeters * c;
}

/// เวอร์ชันที่รับ [LatLng]
double distanceBetween(LatLng a, LatLng b) =>
    haversineMeters(a.latitude, a.longitude, b.latitude, b.longitude);

/// แสดงระยะทางเป็นข้อความ เช่น "350 ม." หรือ "1.2 กม."
String formatDistance(double meters) {
  if (meters < 1000) return '${meters.round()} ม.';
  return '${(meters / 1000).toStringAsFixed(1)} กม.';
}

/// ผลลัพธ์การจัดลำดับมูลนิธิด้วยอัลกอริทึม K-Nearest Neighbors (KNN, บทที่ 2.2)
class KnnFoundationMatch {
  const KnnFoundationMatch({
    required this.foundation,
    required this.distanceMeters,
    required this.rank,
  });

  final Foundation foundation;
  final double distanceMeters;
  final int rank;
}

/// ค้นหามูลนิธิที่ใกล้จุดอ้างอิงที่สุดจำนวน [k] รายการด้วย Haversine + KNN
///
/// หาก [prioritizeReady] เป็น true จะจัดลำดับมูลนิธิที่พร้อมรับเคสขึ้นก่อน
/// เพื่อประกอบการประสานงานตามทรัพยากรและความพร้อมของมูลนิธิ (สไลด์บทที่ 2.2–2.3)
List<KnnFoundationMatch> knnNearestFoundations(
  LatLng origin,
  List<Foundation> foundations, {
  int k = 3,
  bool prioritizeReady = false,
}) {
  if (foundations.isEmpty || k <= 0) return const [];

  final scored = [
    for (final f in foundations)
      (foundation: f, dist: distanceBetween(origin, f.location)),
  ]..sort((a, b) {
      if (prioritizeReady && a.foundation.isReady != b.foundation.isReady) {
        return a.foundation.isReady ? -1 : 1;
      }
      return a.dist.compareTo(b.dist);
    });

  final limit = math.min(k, scored.length);
  return [
    for (var i = 0; i < limit; i++)
      KnnFoundationMatch(
        foundation: scored[i].foundation,
        distanceMeters: scored[i].dist,
        rank: i + 1,
      ),
  ];
}
