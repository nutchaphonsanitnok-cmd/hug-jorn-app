import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../theme.dart';

/// สีไล่ระดับความหนาแน่นแบบต่อเนื่อง (เขียว -> เขียวมะนาว -> เหลือง -> ส้ม -> แดง)
/// อ้างอิงรูปแบบแผนที่ความหนาแน่นแบบต่อเนื่องทั่วทั้งแผนที่โดยไม่แบ่งเขตจังหวัด
const List<Color> kDensityGradientColors = [
  Color(0xFF22C55E), // น้อยมาก / พื้นที่ทั่วไป (เขียว)
  Color(0xFF9AE600), // น้อย (เขียวมะนาวสด)
  Color(0xFFFFD600), // ปานกลาง (เหลืองสดชัด)
  Color(0xFFFF8800), // ค่อนข้างมาก (ส้มสดชัด)
  Color(0xFFFF4D00), // มาก (ส้มเข้มจัด)
  Color(0xFFDC2626), // หนาแน่นสูง (แดงสด)
  Color(0xFF991B1B), // หนาแน่นสูงมาก (แดงเข้ม)
];

/// แปลงค่าความหนาแน่นที่ normalize แล้ว [t] (0.0 – 1.0) เป็นสีพร้อมค่าความโปร่งใส
/// โทนสีสดชัดทุกช่วง: เขียว -> เหลืองสด -> ส้มสด -> ส้มเข้ม -> แดงสด -> แดงเข้ม
Color densityColorFor(double t) {
  final clamped = t.clamp(0.0, 1.0);
  const stops = [0.0, 0.18, 0.36, 0.54, 0.70, 0.85, 1.0];

  Color base = kDensityGradientColors.last;
  for (var i = 0; i < stops.length - 1; i++) {
    if (clamped <= stops[i + 1]) {
      final localT = (clamped - stops[i]) / (stops[i + 1] - stops[i]);
      base = Color.lerp(
        kDensityGradientColors[i],
        kDensityGradientColors[i + 1],
        localT,
      )!;
      break;
    }
  }

  // ใช้โค้งยกช่วงกลาง (pow 0.72) เพื่อให้โทนสีเหลืองและส้มเด่นชัดขึ้นมาก ขณะที่พื้นเขียวทั่วไปยังโปร่งเบา
  final alpha = 0.22 + math.pow(clamped, 0.72) * 0.52;
  return base.withValues(alpha: alpha);
}

/// เลเยอร์แผนที่ความหนาแน่นแบบไล่สีต่อเนื่องทุกพื้นที่บนแมพ (Continuous KDE Heatmap)
/// วาดผ่าน GPU triangle mesh (`canvas.drawVertices`) ลื่นไหลทุกการเลื่อน/ซูม
class ContinuousDensityHeatmapLayer extends StatelessWidget {
  const ContinuousDensityHeatmapLayer({
    super.key,
    required this.reports,
  });

  final List<StrayReport> reports;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);

    // แปลงพิกัดสัตว์ทุกตัวเป็นตำแหน่งพิกเซลบนหน้าจอปัจจุบัน
    final points = <Offset>[
      for (final r in reports) camera.latLngToScreenOffset(r.location),
    ];

    // คำนวณสัดส่วนพิกเซลต่อเมตร ณ ระดับซูมปัจจุบัน เพื่อกำหนดรัศมี Kernel สมดุล (~180 ม.)
    final c = camera.center;
    final p0 = camera.latLngToScreenOffset(c);
    final pNorth = camera.latLngToScreenOffset(
      LatLng(c.latitude + 0.0045, c.longitude), // ~500 เมตร
    );
    final pixelsPer500m = (pNorth - p0).distance;
    final sigmaPx = (pixelsPer500m * 0.36).clamp(24.0, 78.0);

    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _ContinuousHeatmapPainter(
            points: points,
            sigmaPx: sigmaPx,
          ),
        ),
      ),
    );
  }
}

class _ContinuousHeatmapPainter extends CustomPainter {
  _ContinuousHeatmapPainter({
    required this.points,
    required this.sigmaPx,
  });

  final List<Offset> points;
  final double sigmaPx;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // กรณีไม่มีหมุดในตัวกรองปัจจุบัน ให้ระบายพื้นสีเขียวอ่อนทั่วแมพสื่อถึงความหนาแน่นต่ำ
    if (points.isEmpty) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = densityColorFor(0.0),
      );
      return;
    }

    final cols = (size.width / 10).round().clamp(32, 60);
    final rows = (size.height / 10).round().clamp(44, 84);
    final dxStep = size.width / cols;
    final dyStep = size.height / rows;

    final twoSigma2 = 2.0 * sigmaPx * sigmaPx;
    final cutoff = sigmaPx * 2.8;
    final cutoff2 = cutoff * cutoff;

    // กรองเฉพาะจุดที่มีอิทธิพลต่อหน้าจอปัจจุบันเพื่อความเร็วสูงสุด
    final activePoints = <Offset>[];
    for (final p in points) {
      if (p.dx >= -cutoff &&
          p.dx <= size.width + cutoff &&
          p.dy >= -cutoff &&
          p.dy <= size.height + cutoff) {
        activePoints.add(p);
      }
    }

    if (activePoints.isEmpty) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = densityColorFor(0.0),
      );
      return;
    }

    final vCols = cols + 1;
    final vRows = rows + 1;
    final vertexCount = vCols * vRows;

    final positions = Float32List(vertexCount * 2);
    final colors = Int32List(vertexCount);

    var vi = 0;
    for (var r = 0; r < vRows; r++) {
      final y = r * dyStep;
      for (var c = 0; c < vCols; c++) {
        final x = c * dxStep;
        positions[vi * 2] = x;
        positions[vi * 2 + 1] = y;

        var density = 0.0;
        for (var k = 0; k < activePoints.length; k++) {
          final p = activePoints[k];
          final dx = x - p.dx;
          final dy = y - p.dy;
          final d2 = dx * dx + dy * dy;
          if (d2 < cutoff2) {
            density += math.exp(-d2 / twoSigma2);
          }
        }

        // โค้งปรับระดับให้โซนรวมกลุ่มหนาแน่นแสดงสีแดงเข้มเด่นชัด
        final t = (1.0 - math.exp(-density * 0.65)).clamp(0.0, 1.0);
        colors[vi] = densityColorFor(t).toARGB32();
        vi++;
      }
    }

    final indices = Uint16List(cols * rows * 6);
    var ii = 0;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final topLeft = r * vCols + c;
        final topRight = topLeft + 1;
        final bottomLeft = topLeft + vCols;
        final bottomRight = bottomLeft + 1;

        indices[ii++] = topLeft;
        indices[ii++] = topRight;
        indices[ii++] = bottomLeft;

        indices[ii++] = topRight;
        indices[ii++] = bottomRight;
        indices[ii++] = bottomLeft;
      }
    }

    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      colors: colors,
      indices: indices,
    );

    canvas.drawVertices(vertices, BlendMode.srcOver, Paint());
  }

  @override
  bool shouldRepaint(covariant _ContinuousHeatmapPainter oldDelegate) {
    if (oldDelegate.sigmaPx != sigmaPx) return true;
    if (oldDelegate.points.length != points.length) return true;
    for (var i = 0; i < points.length; i++) {
      if (oldDelegate.points[i] != points[i]) return true;
    }
    return false;
  }
}

/// แถบสเกลสีไล่ระดับความหนาแน่น (เขียว -> เหลือง -> ส้ม -> แดง) แสดงบนมุมแผนที่
class DensityGradientLegend extends StatelessWidget {
  const DensityGradientLegend({
    super.key,
    required this.caseCount,
  });

  final int caseCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'ความหนาแน่นสัตว์ ($caseCount เคส)',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.brown,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('น้อย',
                  style: TextStyle(fontSize: 9.5, color: AppColors.muted)),
              const SizedBox(width: 6),
              Container(
                width: 96,
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: const LinearGradient(
                    colors: kDensityGradientColors,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const Text('มาก',
                  style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFDC2626))),
            ],
          ),
        ],
      ),
    );
  }
}
