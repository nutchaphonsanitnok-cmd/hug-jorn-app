import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// รูปแบบแผนที่ที่ผู้ใช้สามารถสลับได้เหมือน Google Maps Layer Switcher
enum AppMapStyle {
  /// โทนสีพาสเทลสะอาดตา ถนนและสวนสาธารณะอ่านง่ายคล้าย Google Maps (CARTO Voyager)
  friendly,

  /// ภาพถ่ายดาวเทียม (Esri World Imagery)
  satellite,

  /// แผนที่รายละเอียดสูง (OpenStreetMap Standard)
  detailed,
}

extension AppMapStyleInfo on AppMapStyle {
  String get label => switch (this) {
        AppMapStyle.friendly => 'สะอาดตา',
        AppMapStyle.satellite => 'ดาวเทียม',
        AppMapStyle.detailed => 'ละเอียด',
      };

  String get subtitle => switch (this) {
        AppMapStyle.friendly => 'โทนสีสบายตา อ่านง่าย',
        AppMapStyle.satellite => 'ภาพถ่ายทางอากาศ',
        AppMapStyle.detailed => 'ซอยและสถานที่ละเอียด',
      };

  IconData get icon => switch (this) {
        AppMapStyle.friendly => Icons.map_outlined,
        AppMapStyle.satellite => Icons.satellite_alt_outlined,
        AppMapStyle.detailed => Icons.layers_outlined,
      };

  Color get previewColor => switch (this) {
        AppMapStyle.friendly => const Color(0xFFD8F0DC),
        AppMapStyle.satellite => const Color(0xFF334B3D),
        AppMapStyle.detailed => const Color(0xFFF3EFE6),
      };

  Color get backgroundColor => switch (this) {
        AppMapStyle.friendly => const Color(0xFFD4ECFA),
        AppMapStyle.satellite => const Color(0xFF1F2D24),
        AppMapStyle.detailed => const Color(0xFFE3F0F4),
      };

  String get urlTemplate => switch (this) {
        AppMapStyle.friendly =>
          'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
        AppMapStyle.satellite =>
          'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
        AppMapStyle.detailed =>
          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      };

  List<String> get subdomains => switch (this) {
        AppMapStyle.friendly => const ['a', 'b', 'c', 'd'],
        AppMapStyle.satellite => const [],
        AppMapStyle.detailed => const [],
      };

  bool get supportsRetina => this == AppMapStyle.friendly;

  String get attribution => switch (this) {
        AppMapStyle.friendly => '© CARTO · © OpenStreetMap',
        AppMapStyle.satellite => '© Esri · World Imagery',
        AppMapStyle.detailed => '© OpenStreetMap',
      };
}

/// สร้าง [TileLayer] ตามรูปแบบแผนที่ที่เลือก (ใช้ร่วมกันทั้งหน้าแผนที่และหน้าปักหมุดแจ้งพบสัตว์)
TileLayer buildAppTileLayer(
  AppMapStyle style, {
  required BuildContext context,
}) {
  final isHighDensity = MediaQuery.devicePixelRatioOf(context) > 1.0;
  return TileLayer(
    key: ValueKey(style),
    urlTemplate: style.urlTemplate,
    subdomains: style.subdomains,
    retinaMode: style.supportsRetina && isHighDensity,
    maxNativeZoom: 19,
    userAgentPackageName: 'com.example.stray_animal_app',
  );
}
