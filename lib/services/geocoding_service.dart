import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// ผลลัพธ์ชื่อสถานที่จากการแปลงพิกัด (Reverse Geocoding) หรือค้นหาสถานที่
class PlaceSuggestion {
  const PlaceSuggestion({
    required this.title,
    required this.subtitle,
    required this.location,
  });

  final String title;
  final String subtitle;
  final LatLng location;
}

/// บริการแปลงพิกัดเป็นชื่อสถานที่ภาษาไทยและค้นหาสถานที่ผ่าน OpenStreetMap Nominatim
class GeocodingService {
  static const Map<String, String> _headers = {
    'Accept': 'application/json',
    'Accept-Language': 'th,en;q=0.8',
    'User-Agent': 'HugJornApp/2.0 (com.example.stray_animal_app)',
  };

  /// แปลงพิกัด LatLng เป็นชื่อสถานที่ภาษาไทยที่อ่านง่าย (สำหรับหน้าปักหมุดแจ้งพบสัตว์)
  static Future<PlaceSuggestion?> reverseGeocode(LatLng point) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': point.latitude.toStringAsFixed(6),
        'lon': point.longitude.toStringAsFixed(6),
        'zoom': '18',
        'addressdetails': '1',
        'accept-language': 'th',
      });
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return null;

      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      if (data is! Map<String, dynamic>) return null;

      final address = (data['address'] as Map?)?.cast<String, dynamic>() ?? {};
      final name = (data['name'] as String?)?.trim() ?? '';
      final road = (address['road'] as String?)?.trim() ?? '';
      final suburb = ((address['suburb'] ??
              address['quarter'] ??
              address['neighbourhood'] ??
              address['village'] ??
              address['town']) as String?)
          ?.trim() ??
          '';
      final district = ((address['city_district'] ??
              address['county'] ??
              address['district']) as String?)
          ?.trim() ??
          '';
      final city = ((address['city'] ??
              address['state'] ??
              address['province']) as String?)
          ?.trim() ??
          '';

      final title = name.isNotEmpty
          ? name
          : (road.isNotEmpty
              ? road
              : (suburb.isNotEmpty
                  ? suburb
                  : (district.isNotEmpty ? district : 'ตำแหน่งที่เลือก')));

      final parts = <String>[
        if (road.isNotEmpty && road != title) road,
        if (suburb.isNotEmpty && suburb != title) suburb,
        if (district.isNotEmpty && district != title) district,
        if (city.isNotEmpty && city != district) city,
      ];
      final display = (data['display_name'] as String?)?.trim() ?? '';
      final subtitle = parts.isNotEmpty
          ? parts.join(', ')
          : (display.isNotEmpty
              ? display
              : '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}');

      return PlaceSuggestion(
        title: title,
        subtitle: subtitle,
        location: point,
      );
    } catch (e) {
      debugPrint('Reverse geocode warning: $e');
      return null;
    }
  }

  /// ค้นหาสถานที่จากชื่อถนน ซอย หรือแลนด์มาร์กในประเทศไทย
  static Future<List<PlaceSuggestion>> searchPlaces(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return const [];
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2',
        'q': clean,
        'countrycodes': 'th',
        'limit': '5',
        'addressdetails': '1',
        'accept-language': 'th',
      });
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return const [];

      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is! List) return const [];

      final results = <PlaceSuggestion>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final lat = double.tryParse('${item['lat']}');
        final lon = double.tryParse('${item['lon']}');
        if (lat == null || lon == null) continue;
        final display = (item['display_name'] as String?)?.trim() ?? '';
        final rawName = (item['name'] as String?)?.trim() ?? '';
        final parts = display.split(',').map((s) => s.trim()).toList();
        final title = rawName.isNotEmpty
            ? rawName
            : (parts.isNotEmpty ? parts.first : clean);
        final subtitle =
            parts.length > 1 ? parts.skip(1).take(3).join(', ') : display;
        results.add(PlaceSuggestion(
          title: title,
          subtitle: subtitle,
          location: LatLng(lat, lon),
        ));
      }
      return results;
    } catch (e) {
      debugPrint('Search places warning: $e');
      return const [];
    }
  }
}
