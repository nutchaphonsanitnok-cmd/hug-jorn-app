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

/// บริการระบุชื่อสถานที่และค้นหาที่อยู่ภาษาไทย:
/// - ช่องทางหลัก: Google Places API (New) — แม่นยำทั้งชื่ออาคาร ซอย ร้านค้า และที่อยู่ภาษาไทย
///   - Android/iOS: ส่งคีย์ผ่าน `--dart-define=GOOGLE_MAPS_API_KEY=...`
///   - Web (Vercel): เรียกผ่าน Serverless Proxy `/api/places` (อ่าน `GOOGLE_MAPS_API_KEY` จาก Vercel Env)
/// - ช่องทางสำรอง (Fallback): OpenStreetMap Nominatim กรณีออฟไลน์หรือยังไม่ได้ตั้งคีย์
class GeocodingService {
  static const String _googleMapsKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: '',
  );

  static const String _fieldMask =
      'places.displayName,places.formattedAddress,places.shortFormattedAddress,places.location';

  static const Map<String, String> _nominatimHeaders = {
    'Accept': 'application/json',
    'Accept-Language': 'th,en;q=0.8',
    'User-Agent': 'HugJornApp/2.1 (com.example.stray_animal_app)',
  };

  /// ค้นหาสถานที่ใกล้เคียงรอบพิกัด [point] (สำหรับแสดงรายการสถานที่ใกล้เคียงสไตล์ GrabMaps)
  static Future<List<PlaceSuggestion>> nearbyPlaces(
    LatLng point, {
    int limit = 4,
    double radiusMeters = 250,
  }) async {
    final fromGoogle = await _googleSearchNearby(
      point,
      limit: limit,
      radiusMeters: radiusMeters,
    );
    if (fromGoogle.isNotEmpty) return fromGoogle;

    final fallback = await _nominatimReverse(point);
    return fallback != null ? [fallback] : const [];
  }

  /// แปลงพิกัด LatLng เป็นชื่อสถานที่ภาษาไทยที่อ่านง่าย (ใช้ Google Places API (New) ก่อน แล้ว fallback เป็น Nominatim)
  static Future<PlaceSuggestion?> reverseGeocode(LatLng point) async {
    final nearby = await _googleSearchNearby(point, limit: 1, radiusMeters: 200);
    if (nearby.isNotEmpty) {
      final top = nearby.first;
      return PlaceSuggestion(
        title: top.title,
        subtitle: top.subtitle,
        location: point,
      );
    }
    return _nominatimReverse(point);
  }

  /// ค้นหาสถานที่จากชื่อถนน ซอย อาคาร หรือแลนด์มาร์กในประเทศไทย
  static Future<List<PlaceSuggestion>> searchPlaces(
    String query, {
    LatLng? bias,
  }) async {
    final clean = query.trim();
    if (clean.isEmpty) return const [];

    final fromGoogle = await _googleSearchText(clean, bias: bias);
    if (fromGoogle.isNotEmpty) return fromGoogle;

    return _nominatimSearch(clean);
  }

  // ------------------------------------------------ Google Places API (New)
  static Future<List<PlaceSuggestion>> _googleSearchNearby(
    LatLng point, {
    int limit = 4,
    double radiusMeters = 250,
  }) async {
    if (_googleMapsKey.isEmpty && !kIsWeb) return const [];
    try {
      http.Response? resp;
      if (_googleMapsKey.isNotEmpty) {
        final uri =
            Uri.parse('https://places.googleapis.com/v1/places:searchNearby');
        resp = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'X-Goog-Api-Key': _googleMapsKey,
                'X-Goog-FieldMask': _fieldMask,
              },
              body: jsonEncode({
                'locationRestriction': {
                  'circle': {
                    'center': {
                      'latitude': point.latitude,
                      'longitude': point.longitude,
                    },
                    'radius': radiusMeters,
                  },
                },
                'rankPreference': 'DISTANCE',
                'maxResultCount': limit.clamp(1, 10),
                'languageCode': 'th',
              }),
            )
            .timeout(const Duration(seconds: 6));
      } else if (kIsWeb) {
        final uri = Uri.base.resolve('/api/places');
        resp = await http
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'action': 'nearby',
                'lat': point.latitude,
                'lng': point.longitude,
                'radius': radiusMeters,
                'limit': limit,
              }),
            )
            .timeout(const Duration(seconds: 6));
      }

      if (resp != null && resp.statusCode == 200) {
        return _parseGooglePlaces(resp.bodyBytes);
      }
    } catch (e) {
      debugPrint('Google Places nearby warning: $e');
    }
    return const [];
  }

  static Future<List<PlaceSuggestion>> _googleSearchText(
    String query, {
    LatLng? bias,
  }) async {
    if (_googleMapsKey.isEmpty && !kIsWeb) return const [];
    try {
      http.Response? resp;
      if (_googleMapsKey.isNotEmpty) {
        final uri =
            Uri.parse('https://places.googleapis.com/v1/places:searchText');
        final payload = <String, dynamic>{
          'textQuery': query,
          'languageCode': 'th',
          'regionCode': 'TH',
          'pageSize': 6,
        };
        if (bias != null) {
          payload['locationBias'] = {
            'circle': {
              'center': {
                'latitude': bias.latitude,
                'longitude': bias.longitude,
              },
              'radius': 15000.0,
            },
          };
        }
        resp = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'X-Goog-Api-Key': _googleMapsKey,
                'X-Goog-FieldMask': _fieldMask,
              },
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 6));
      } else if (kIsWeb) {
        final uri = Uri.base.resolve('/api/places');
        resp = await http
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'action': 'search',
                'query': query,
                if (bias != null) 'biasLat': bias.latitude,
                if (bias != null) 'biasLng': bias.longitude,
              }),
            )
            .timeout(const Duration(seconds: 6));
      }

      if (resp != null && resp.statusCode == 200) {
        return _parseGooglePlaces(resp.bodyBytes);
      }
    } catch (e) {
      debugPrint('Google Places search warning: $e');
    }
    return const [];
  }

  static List<PlaceSuggestion> _parseGooglePlaces(Uint8List bodyBytes) {
    final decoded = jsonDecode(utf8.decode(bodyBytes));
    if (decoded is! Map<String, dynamic>) return const [];
    final places = decoded['places'] as List?;
    if (places == null || places.isEmpty) return const [];

    final results = <PlaceSuggestion>[];
    for (final item in places) {
      if (item is! Map) continue;
      final loc = item['location'];
      if (loc is! Map) continue;
      final lat = (loc['latitude'] as num?)?.toDouble();
      final lng = (loc['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null) continue;

      final displayName = item['displayName'];
      final name = displayName is Map
          ? (displayName['text'] as String?)?.trim() ?? ''
          : '';
      final shortAddr = (item['shortFormattedAddress'] as String?)?.trim() ?? '';
      final fullAddr = (item['formattedAddress'] as String?)?.trim() ?? '';
      final subtitle = shortAddr.isNotEmpty ? shortAddr : fullAddr;
      final title = name.isNotEmpty
          ? name
          : (subtitle.isNotEmpty ? subtitle.split(',').first.trim() : 'ตำแหน่งที่เลือก');

      results.add(PlaceSuggestion(
        title: title,
        subtitle: subtitle,
        location: LatLng(lat, lng),
      ));
    }
    return results;
  }

  // ------------------------------------------------ OpenStreetMap Fallback
  static Future<PlaceSuggestion?> _nominatimReverse(LatLng point) async {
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
          .get(uri, headers: _nominatimHeaders)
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

  static Future<List<PlaceSuggestion>> _nominatimSearch(String clean) async {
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
          .get(uri, headers: _nominatimHeaders)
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
