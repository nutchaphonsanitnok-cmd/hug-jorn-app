import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../utils/haversine.dart';
import '../widgets/common.dart' show decodeDataUri;

/// คะแนนความคล้ายจากการเปรียบเทียบรูปภาพสัตว์หาย
class ImageMatchItem {
  const ImageMatchItem({
    required this.petId,
    required this.score,
    required this.detail,
  });

  final String petId;
  final double score;
  final String detail;
}

/// ผลลัพธ์การค้นหาอัจฉริยะด้วย Gemini AI
class GeminiSearchResult {
  const GeminiSearchResult({
    required this.query,
    required this.summary,
    required this.strayIds,
    required this.foundationIds,
    required this.usedAi,
    this.errorMessage,
  });

  final String query;
  final String summary;
  final List<String> strayIds;
  final List<String> foundationIds;
  final bool usedAi;
  final String? errorMessage;

  bool get isEmpty => strayIds.isEmpty && foundationIds.isEmpty;
}

/// บริการค้นหาสัตว์จรจัด อาการ และมูลนิธิด้วย Gemini API (gemini-3.5-flash-lite)
///
/// ความปลอดภัย (ไม่เก็บ API Key ลง Git):
/// - ฝั่ง Android/iOS: ส่งคีย์ตอน build ด้วย `--dart-define=GEMINI_API_KEY=...`
/// - ฝั่ง Web (Vercel): เรียกผ่าน Serverless Proxy `/api/gemini-search` ที่อ่าน `GEMINI_API_KEY` จาก Vercel Env
class GeminiSearchService {
  static const String _apiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
    defaultValue: '',
  );

  static const String _model = 'gemini-3.5-flash-lite';

  static Future<GeminiSearchResult> search({
    required String query,
    required List<StrayReport> strays,
    required LatLng userLocation,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) {
      return const GeminiSearchResult(
        query: '',
        summary: '',
        strayIds: [],
        foundationIds: [],
        usedAi: false,
      );
    }

    // สร้างข้อมูลสรุปเฉพาะเคสสัตว์จรจัดส่งให้ระบบวิเคราะห์ความหมายภาษาธรรมชาติ
    final strayCatalog = strays.take(80).map((s) {
      final km = distanceBetween(userLocation, s.location) / 1000.0;
      return {
        'id': s.id,
        'type': s.type.name,
        'typeLabel': s.typeLabel,
        'title': s.title,
        'desc': s.description,
        'symptoms': s.symptoms,
        'status': s.status.label,
        'caseStatus': s.caseStatus,
        'color': s.coatColor,
        'pattern': s.pattern,
        'size': s.bodySize,
        'km': double.parse(km.toStringAsFixed(1)),
      };
    }).toList();

    final prompt = '''
คุณคือระบบค้นหาสัตว์จรจัดในแอป HUG JORN (ประเทศไทย)
คำค้นหาของผู้ใช้: "$cleanQuery"

รายการเคสสัตว์จรจัด (strays):
${jsonEncode(strayCatalog)}

กติกา:
1. วิเคราะห์ความหมายและคำพ้องภาษาไทย/อังกฤษ เช่น "หมา"="สุนัข", "เหมียว"="แมว", "โดนรถชน/เลือดออก/ขาเจ็บ"="บาดเจ็บ/ฉุกเฉิน", "ผอม/หิว"="ขาดอาหาร", "ใกล้ฉัน"=เรียงตาม km น้อยไปมาก, ชื่อสถานที่/สีขน/ลาย/ขนาด/อาการ
2. คัดเลือกเฉพาะ id ของสัตว์ที่มีอยู่จริงในรายการด้านบน เรียงลำดับจากตรงกับคำค้นหามากที่สุดก่อน
3. ตอบเป็น JSON เท่านั้นตามโครงสร้างนี้:
{
  "summary": "สรุปผลสั้นๆ เป็นภาษาไทย 1 ประโยค",
  "strayIds": ["id1", "id2"]
}
''';

    try {
      http.Response? resp;
      if (_apiKey.isNotEmpty) {
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent?key=$_apiKey',
        );
        resp = await http
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'contents': [
                  {
                    'parts': [
                      {'text': prompt}
                    ]
                  }
                ],
                'generationConfig': {
                  'temperature': 0.1,
                  'responseMimeType': 'application/json',
                },
              }),
            )
            .timeout(const Duration(seconds: 12));
      } else if (kIsWeb) {
        final proxyUri = Uri.base.resolve('/api/gemini-search');
        resp = await http
            .post(
              proxyUri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({'prompt': prompt}),
            )
            .timeout(const Duration(seconds: 12));
      }

      if (resp != null && resp.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        final candidates = decoded['candidates'] as List?;
        final parts = candidates != null && candidates.isNotEmpty
            ? (candidates.first['content']?['parts'] as List?)
            : null;
        final rawText = parts != null && parts.isNotEmpty
            ? (parts.first['text'] as String? ?? '')
            : '';

        final parsed = _parseJsonPayload(rawText);
        if (parsed != null) {
          final validStrayIds = {for (final s in strays) s.id};

          final matchedStrays = <String>[];
          for (final item in (parsed['strayIds'] as List? ?? const [])) {
            final id = item.toString();
            if (validStrayIds.contains(id) && !matchedStrays.contains(id)) {
              matchedStrays.add(id);
            }
          }

          final summary = (parsed['summary'] as String?)?.trim() ?? '';
          return GeminiSearchResult(
            query: cleanQuery,
            summary: summary.isNotEmpty
                ? summary
                : 'พบ ${matchedStrays.length} รายการ',
            strayIds: matchedStrays,
            foundationIds: const [],
            usedAi: true,
          );
        }
      } else if (resp != null) {
        debugPrint('Search API HTTP ${resp.statusCode}: ${resp.body}');
      }
    } catch (e) {
      debugPrint('Search API error (using local fallback): $e');
    }

    // Fallback ค้นหาแบบข้อความในเครื่องกรณีออฟไลน์หรือ API ตอบช้า
    return _localFallbackSearch(
      query: cleanQuery,
      strays: strays,
      userLocation: userLocation,
    );
  }

  static Map<String, dynamic>? _parseJsonPayload(String raw) {
    final cleaned = raw
        .trim()
        .replaceFirst(RegExp(r'^```json\s*'), '')
        .replaceFirst(RegExp(r'^```\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '')
        .trim();
    if (cleaned.isEmpty) return null;
    try {
      final obj = jsonDecode(cleaned);
      if (obj is Map<String, dynamic>) return obj;
    } catch (_) {
      final start = cleaned.indexOf('{');
      final end = cleaned.lastIndexOf('}');
      if (start >= 0 && end > start) {
        try {
          final obj = jsonDecode(cleaned.substring(start, end + 1));
          if (obj is Map<String, dynamic>) return obj;
        } catch (_) {}
      }
    }
    return null;
  }

  static GeminiSearchResult _localFallbackSearch({
    required String query,
    required List<StrayReport> strays,
    required LatLng userLocation,
  }) {
    final tokens = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    bool matchesText(String haystack) {
      final h = haystack.toLowerCase();
      for (final t in tokens) {
        if (h.contains(t)) continue;
        if ((t == 'หมา' || t == 'dog') && h.contains('สุนัข')) continue;
        if ((t == 'เหมียว' || t == 'cat') && h.contains('แมว')) continue;
        if (t == 'เจ็บ' && (h.contains('บาดเจ็บ') || h.contains('ฉุกเฉิน'))) {
          continue;
        }
        if ((t == 'ผอม' || t == 'หิว') && h.contains('ขาดอาหาร')) continue;
        return false;
      }
      return true;
    }

    final sortedStrays = [...strays]..sort(
        (a, b) => distanceBetween(userLocation, a.location)
            .compareTo(distanceBetween(userLocation, b.location)),
      );
    final matchedStrays = sortedStrays
        .where((s) => matchesText(
            '${s.title} ${s.description} ${s.symptoms} ${s.status.label} ${s.typeLabel} ${s.coatColor} ${s.pattern} ${s.bodySize}'))
        .map((s) => s.id)
        .toList();

    return GeminiSearchResult(
      query: query,
      summary: 'พบ ${matchedStrays.length} รายการ',
      strayIds: matchedStrays,
      foundationIds: const [],
      usedAi: false,
    );
  }

  /// ค้นหาสัตว์หายที่ใกล้เคียงจากรูปภาพด้วย Multimodal Vision API (แม่นยำทั้งชนิดสัตว์ สายพันธุ์ สีขน ลาย และโครงสร้าง)
  /// คืนค่า null หากออฟไลน์หรือเชื่อมต่อไม่สำเร็จ เพื่อให้หน้า UI ใช้การเปรียบเทียบในเครื่องเป็นตัวสำรองอัตโนมัติ
  static Future<List<ImageMatchItem>?> matchLostPetsByImage({
    required Uint8List queryImage,
    required List<LostPet> lostPets,
  }) async {
    if (lostPets.isEmpty) return const [];
    if (_apiKey.isEmpty && !kIsWeb) return null;

    try {
      final queryJpeg = await compute(
        _compressForVision,
        (bytes: queryImage, maxDim: 480, quality: 72),
      );
      if (queryJpeg == null || queryJpeg.isEmpty) return null;

      final parts = <Map<String, dynamic>>[
        {
          'text': '''
คุณคือระบบเปรียบเทียบความคล้ายคลึงของรูปภาพสัตว์เลี้ยงหายในแอป HUG JORN
ภาพแรกด้านล่างคือ "ภาพสัตว์ที่ผู้ใช้ต้องการค้นหา" (QUERY IMAGE)
จากนั้นจะมีรายละเอียด (และภาพตัวอย่างหากมี) ของสัตว์เลี้ยงที่หายไปแต่ละตัวในระบบ

กติกาการให้คะแนนความคล้าย (score ตั้งแต่ 0.00 ถึง 1.00):
1. ตรวจชนิดสัตว์ก่อนเป็นอันดับแรก (สุนัข vs แมว vs สัตว์อื่น): หากคนละชนิดกัน (เช่น รูปที่ค้นหาเป็นสุนัข แต่รายการเป็นแมว) ต้องให้คะแนนต่ำมาก (0.02 - 0.12)
2. หากเป็นสัตว์ชนิดเดียวกัน ให้พิจารณาความใกล้เคียงของ:
   - สีขนและลวดลาย (เช่น ขาวล้วน, น้ำตาลด่างขาว, ส้มลายเสือ, สามสี, ดำ)
   - สายพันธุ์ / โครงหน้า / รูปทรงหูและหาง / ความยาวขน / ขนาดลำตัว
   - ตำหนิหรือจุดเด่นเฉพาะตัว (เช่น ปลอกคอ, รอยด่างบนหน้า/เท้า)
3. สัตว์ที่คล้ายมาก (ชนิด+สี+สายพันธุ์/ลักษณะใกล้เคียงมาก) ให้ 0.78 - 0.97, คล้ายปานกลาง 0.45 - 0.77, ต่างกันมาก 0.05 - 0.44
4. เขียน "detail" สั้นๆ เป็นภาษาไทย อธิบายจุดที่คล้ายกัน (เช่น "สุนัขขนสีขาวฟู ลักษณะสายพันธุ์และสีขนใกล้เคียง") ห้ามพูดถึงคำว่า AI หรือ Gemini
5. ตอบกลับเป็น JSON เท่านั้นตามรูปแบบนี้ โดยใส่ครบทุกรายการและเรียงจาก score สูงไปต่ำ:
{
  "matches": [
    {"id": "pet_id", "score": 0.91, "detail": "คำอธิบายสั้นๆ ภาษาไทย"}
  ]
}
'''
        },
        {'text': '=== QUERY IMAGE (ภาพที่ต้องการค้นหา) ==='},
        {
          'inlineData': {
            'mimeType': 'image/jpeg',
            'data': base64Encode(queryJpeg),
          }
        },
      ];

      // ส่งรายละเอียดครบทุกตัว พร้อมแนบภาพขนาดย่อของประกาศที่มีรูป (สูงสุด 12 ภาพเพื่อความเร็วและไม่เกินขนาด payload)
      var attachedImages = 0;
      final catalogSummary = <Map<String, dynamic>>[];

      for (final p in lostPets) {
        catalogSummary.add({
          'id': p.id,
          'name': p.name,
          'type': p.typeLabel,
          'breed': p.breed,
          'coatColor': p.coatColor,
          'pattern': p.pattern,
          'furLength': p.furLength,
          'earType': p.earType,
          'tailType': p.tailType,
          'bodySize': p.bodySize,
          'distinctiveMark': p.distinctiveMark,
          'age': p.age,
          'sex': p.sex,
        });

        if (attachedImages < 12) {
          final rawBytes = p.primaryImage ?? decodeDataUri(p.primaryImageUrl);
          if (rawBytes != null && rawBytes.isNotEmpty) {
            final thumb = await compute(
              _compressForVision,
              (bytes: rawBytes, maxDim: 192, quality: 58),
            );
            if (thumb != null && thumb.isNotEmpty) {
              attachedImages++;
              parts.add({
                'text':
                    'CANDIDATE id="${p.id}" (${p.typeLabel}, พันธุ์: ${p.breed}, สีขน: ${p.coatColor}, ลาย: ${p.pattern}, จุดเด่น: ${p.distinctiveMark})'
              });
              parts.add({
                'inlineData': {
                  'mimeType': 'image/jpeg',
                  'data': base64Encode(thumb),
                }
              });
            }
          }
        }
      }

      parts.add({
        'text': '=== รายการสัตว์หายทั้งหมดในระบบ ===\n${jsonEncode(catalogSummary)}'
      });

      http.Response? resp;
      if (_apiKey.isNotEmpty) {
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent?key=$_apiKey',
        );
        resp = await http
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'contents': [
                  {'parts': parts}
                ],
                'generationConfig': {
                  'temperature': 0.1,
                  'responseMimeType': 'application/json',
                },
              }),
            )
            .timeout(const Duration(seconds: 18));
      } else if (kIsWeb) {
        final proxyUri = Uri.base.resolve('/api/gemini-search');
        resp = await http
            .post(
              proxyUri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({'parts': parts}),
            )
            .timeout(const Duration(seconds: 18));
      }

      if (resp == null || resp.statusCode != 200) {
        debugPrint('Image search HTTP ${resp?.statusCode}: ${resp?.body}');
        return null;
      }

      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      final candidates = decoded['candidates'] as List?;
      final respParts = candidates != null && candidates.isNotEmpty
          ? (candidates.first['content']?['parts'] as List?)
          : null;
      final rawText = respParts != null && respParts.isNotEmpty
          ? (respParts.first['text'] as String? ?? '')
          : '';

      final parsed = _parseJsonPayload(rawText);
      if (parsed == null) return null;

      final validIds = {for (final p in lostPets) p.id};
      final rawMatches = parsed['matches'] as List? ?? const [];
      final results = <ImageMatchItem>[];
      final seen = <String>{};

      for (final item in rawMatches) {
        if (item is! Map) continue;
        final id = (item['id'] ?? '').toString();
        if (!validIds.contains(id) || seen.contains(id)) continue;
        final rawScore = item['score'];
        final double score = rawScore is num
            ? rawScore.toDouble().clamp(0.0, 1.0)
            : (double.tryParse('$rawScore') ?? 0.0).clamp(0.0, 1.0);
        final detail = (item['detail'] as String?)?.trim() ?? '';
        seen.add(id);
        results.add(ImageMatchItem(
          petId: id,
          score: score,
          detail: detail.isNotEmpty
              ? detail
              : 'เทียบจากลักษณะ สีขน และโครงสร้างภาพ',
        ));
      }

      results.sort((a, b) => b.score.compareTo(a.score));
      return results;
    } catch (e) {
      debugPrint('Image search fallback error: $e');
      return null;
    }
  }

  static Uint8List? _compressForVision(
    ({Uint8List bytes, int maxDim, int quality}) args,
  ) {
    final decoded = img.decodeImage(args.bytes);
    if (decoded == null) return null;
    final resized = decoded.width > args.maxDim || decoded.height > args.maxDim
        ? img.copyResize(
            decoded,
            width: decoded.width >= decoded.height ? args.maxDim : null,
            height: decoded.height > decoded.width ? args.maxDim : null,
          )
        : decoded;
    return Uint8List.fromList(img.encodeJpg(resized, quality: args.quality));
  }
}
