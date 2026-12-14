import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../utils/haversine.dart';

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
    required List<Foundation> foundations,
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

    // สร้างข้อมูลสรุปแบบกระชับส่งให้ Gemini วิเคราะห์ความหมายภาษาธรรมชาติ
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

    final foundationCatalog = foundations.where((f) => f.approved).map((f) {
      final km = distanceBetween(userLocation, f.location) / 1000.0;
      return {
        'id': f.id,
        'name': f.name,
        'address': f.address,
        'accepting': f.acceptingCases,
        'freeSlots': f.availableSlots,
        'km': double.parse(km.toStringAsFixed(1)),
      };
    }).toList();

    final prompt = '''
คุณคือผู้ช่วยค้นหาอัจฉริยะของแอป HUG JORN (ช่วยเหลือสัตว์จรจัดในประเทศไทย)
คำค้นหาของผู้ใช้: "$cleanQuery"

รายการเคสสัตว์จรจัด (strays):
${jsonEncode(strayCatalog)}

รายการมูลนิธิ (foundations):
${jsonEncode(foundationCatalog)}

กติกา:
1. วิเคราะห์ความหมายและคำพ้องภาษาไทย/อังกฤษ เช่น "หมา"="สุนัข", "เหมียว"="แมว", "โดนรถชน/เลือดออก/ขาเจ็บ"="บาดเจ็บ/ฉุกเฉิน", "ผอม/หิว"="ขาดอาหาร", "ใกล้ฉัน"=เรียงตาม km น้อยไปมาก, ชื่อสถานที่/สีขน/อาการ/มูลนิธิ
2. คัดเลือกเฉพาะ id ที่มีอยู่จริงในรายการด้านบน เรียงลำดับจากตรงกับคำค้นหามากที่สุดก่อน
3. ตอบเป็น JSON เท่านั้นตามโครงสร้างนี้:
{
  "summary": "สรุปผลสั้นๆ เป็นภาษาไทย 1 ประโยค",
  "strayIds": ["id1", "id2"],
  "foundationIds": ["fid1"]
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
          final validFoundationIds = {for (final f in foundations) f.id};

          final matchedStrays = <String>[];
          for (final item in (parsed['strayIds'] as List? ?? const [])) {
            final id = item.toString();
            if (validStrayIds.contains(id) && !matchedStrays.contains(id)) {
              matchedStrays.add(id);
            }
          }
          final matchedFoundations = <String>[];
          for (final item in (parsed['foundationIds'] as List? ?? const [])) {
            final id = item.toString();
            if (validFoundationIds.contains(id) &&
                !matchedFoundations.contains(id)) {
              matchedFoundations.add(id);
            }
          }

          final summary = (parsed['summary'] as String?)?.trim() ?? '';
          return GeminiSearchResult(
            query: cleanQuery,
            summary: summary.isNotEmpty
                ? summary
                : 'Gemini พบ ${matchedStrays.length} เคส และ ${matchedFoundations.length} มูลนิธิ',
            strayIds: matchedStrays,
            foundationIds: matchedFoundations,
            usedAi: true,
          );
        }
      } else if (resp != null) {
        debugPrint('Gemini API HTTP ${resp.statusCode}: ${resp.body}');
      }
    } catch (e) {
      debugPrint('Gemini search error (using local fallback): $e');
    }

    // Fallback ค้นหาแบบข้อความในเครื่องกรณีออฟไลน์หรือ API ตอบช้า
    return _localFallbackSearch(
      query: cleanQuery,
      strays: strays,
      foundations: foundations,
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
    required List<Foundation> foundations,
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

    final matchedFoundations = foundations
        .where((f) => f.approved && matchesText('${f.name} ${f.address}'))
        .map((f) => f.id)
        .toList();

    return GeminiSearchResult(
      query: query,
      summary:
          'พบ ${matchedStrays.length} เคส และ ${matchedFoundations.length} มูลนิธิที่ตรงกับ "$query"',
      strayIds: matchedStrays,
      foundationIds: matchedFoundations,
      usedAi: false,
    );
  }
}
