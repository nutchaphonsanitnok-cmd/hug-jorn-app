import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// ลายเซ็นของภาพ (ใช้เปรียบเทียบความคล้ายคลึง)
class ImageSignature {
  const ImageSignature(this.histogram, this.hashBits);

  /// ฮิสโตแกรมสี RGB แบบ 4x4x4 = 64 ช่อง (normalize แล้ว)
  final List<double> histogram;

  /// Average Hash 8x8 = 64 บิต (null ถ้าเป็นข้อมูลจำลองที่ไม่มีรูปจริง)
  final List<bool>? hashBits;

  Map<String, dynamic> toMap() => {
        'histogram': histogram,
        if (hashBits != null)
          'hashBits': [for (final b in hashBits!) b ? 1 : 0],
      };

  static ImageSignature? fromMap(Map<String, dynamic>? map) {
    if (map == null) return null;
    final rawHist = map['histogram'];
    if (rawHist is! List || rawHist.isEmpty) return null;
    final hist = [for (final v in rawHist) (v as num).toDouble()];
    final rawBits = map['hashBits'];
    List<bool>? bits;
    if (rawBits is List && rawBits.isNotEmpty) {
      bits = [
        for (final v in rawBits)
          v is bool ? v : (v is num ? v != 0 : false),
      ];
    }
    return ImageSignature(hist, bits);
  }
}

/// ระบบวิเคราะห์ความคล้ายคลึงของอัตลักษณ์สัตว์ (เวอร์ชันต้นแบบ)
///
/// ใช้ 2 ตัวชี้วัด:
///  1. Color Histogram Intersection — เทียบการกระจายของสีขน
///  2. Average Hash (aHash) — เทียบรูปร่าง/โครงสร้างภาพแบบหยาบ
///
/// หมายเหตุ: เวอร์ชันนี้เป็นอัลกอริทึมพื้นฐาน ทำงานบนเครื่องได้โดยไม่ต้องใช้เซิร์ฟเวอร์
/// หากต้องการความแม่นยำสูงขึ้น ควรเปลี่ยนเป็น Image Embedding จากโมเดล ML
/// (เช่น MobileNet ผ่าน TensorFlow Lite) แล้วเทียบด้วย Cosine Similarity
class SimilarityService {
  static const int _bins = 4;

  /// สร้างลายเซ็นจากไฟล์รูป (เรียกผ่าน compute() เพื่อไม่ให้ UI ค้าง)
  static ImageSignature? fromBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    final hist = _histogram(img.copyResize(decoded, width: 32, height: 32));

    final tiny = img.copyResize(decoded, width: 8, height: 8);
    final lum = <double>[];
    for (final p in tiny) {
      lum.add(0.299 * p.rNormalized + 0.587 * p.gNormalized +
          0.114 * p.bNormalized);
    }
    final mean = lum.reduce((a, b) => a + b) / lum.length;
    final bits = [for (final v in lum) v >= mean];

    return ImageSignature(hist, bits);
  }

  /// สร้างลายเซ็นจากสีหลัก (สำหรับข้อมูลตัวอย่างที่ยังไม่มีรูปจริง)
  static ImageSignature fromColor(int rgb) {
    final r0 = (rgb >> 16) & 0xff, g0 = (rgb >> 8) & 0xff, b0 = rgb & 0xff;
    final im = img.Image(width: 16, height: 16);
    for (var y = 0; y < 16; y++) {
      for (var x = 0; x < 16; x++) {
        // ใส่ความแปรผันเล็กน้อยให้ใกล้เคียงขนสัตว์จริง
        final d = ((x * 37 + y * 17) % 70) - 35;
        im.setPixelRgb(x, y, (r0 + d).clamp(0, 255), (g0 + d).clamp(0, 255),
            (b0 + d).clamp(0, 255));
      }
    }
    return ImageSignature(_histogram(im), null);
  }

  static List<double> _histogram(img.Image im) {
    final h = List<double>.filled(_bins * _bins * _bins, 0);
    var n = 0;
    int bin(num v) => (v * _bins).floor().clamp(0, _bins - 1).toInt();
    for (final p in im) {
      final i = bin(p.rNormalized) * _bins * _bins +
          bin(p.gNormalized) * _bins +
          bin(p.bNormalized);
      h[i] += 1;
      n++;
    }
    return [for (final v in h) n == 0 ? 0.0 : v / n];
  }

  /// คะแนนความคล้าย 0.0 – 1.0
  static double compare(ImageSignature a, ImageSignature b) {
    var intersection = 0.0;
    for (var i = 0; i < a.histogram.length; i++) {
      intersection += math.min(a.histogram[i], b.histogram[i]);
    }

    final ha = a.hashBits, hb = b.hashBits;
    if (ha == null || hb == null) return intersection;

    var same = 0;
    for (var i = 0; i < ha.length; i++) {
      if (ha[i] == hb[i]) same++;
    }
    final hashSim = same / ha.length;
    return 0.6 * intersection + 0.4 * hashSim;
  }
}
