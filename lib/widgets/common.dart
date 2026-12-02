import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/models.dart';
import '../theme.dart';

/// การ์ดพื้นขาว ขอบมน ตามภาพออกแบบ
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// หัวข้อหน้าจอ + คำอธิบาย
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!,
              style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        ],
      ],
    );
  }
}

/// แท็กเล็ก ๆ เช่น [อายุ] [เพศ] ฉีดวัคซีนแล้ว
class TagChip extends StatelessWidget {
  const TagChip(this.text, {super.key, this.color = AppColors.olive});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

final Map<String, Uint8List> _dataUriCache = {};

Uint8List? decodeDataUri(String? uri) {
  if (uri == null || !uri.startsWith('data:image')) return null;
  final cached = _dataUriCache[uri];
  if (cached != null) return cached;
  final comma = uri.indexOf(',');
  if (comma < 0) return null;
  try {
    final decoded = base64Decode(uri.substring(comma + 1));
    if (_dataUriCache.length > 80) _dataUriCache.clear();
    _dataUriCache[uri] = decoded;
    return decoded;
  } catch (_) {
    return null;
  }
}

/// กรอบรูปภาพ (รองรับทั้ง Uint8List, Firebase Storage URL และ data URI)
class PhotoBox extends StatelessWidget {
  const PhotoBox({
    super.key,
    this.bytes,
    this.imageUrl,
    this.width,
    this.height,
    this.radius = 12,
    this.type,
  });

  final Uint8List? bytes;
  final String? imageUrl;
  final double? width;
  final double? height;
  final double radius;
  final AnimalType? type;

  Widget _placeholder() => Icon(
        Icons.pets,
        color: AppColors.muted.withValues(alpha: 0.35),
        size: (height ?? 56) * 0.4,
      );

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (bytes != null) {
      child = Image.memory(
        bytes!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    } else if (imageUrl != null && imageUrl!.startsWith('data:image')) {
      final decoded = decodeDataUri(imageUrl);
      child = decoded != null
          ? Image.memory(
              decoded,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _placeholder(),
            )
          : _placeholder();
    } else if (imageUrl != null && imageUrl!.isNotEmpty) {
      child = Image.network(
        imageUrl!,
        fit: BoxFit.cover,
        loadingBuilder: (_, widget, progress) => progress == null
            ? widget
            : const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    } else {
      child = _placeholder();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: width,
        height: height,
        color: AppColors.beige,
        child: child,
      ),
    );
  }
}

/// ช่องอัปโหลดรูปแบบเส้นประ (ใช้ซ้ำในหลายฟอร์ม)
class ImagePickBox extends StatelessWidget {
  const ImagePickBox({
    super.key,
    required this.bytes,
    required this.onPicked,
    this.label = 'อัปโหลดรูปสัตว์ของคุณ',
    this.height = 140,
  });

  final Uint8List? bytes;
  final ValueChanged<Uint8List> onPicked;
  final String label;
  final double height;

  Future<void> _pick(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('ถ่ายรูป'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('เลือกจากคลังภาพ'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    try {
      final file = await ImagePicker()
          .pickImage(source: source, maxWidth: 1280, imageQuality: 85);
      if (file == null) return;
      onPicked(await file.readAsBytes());
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('อัปโหลดรูปภาพล้มเหลว กรุณาลองใหม่')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _pick(context),
      child: CustomPaint(
        painter: _DashedBorderPainter(),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: bytes != null
              ? Padding(
                  padding: const EdgeInsets.all(6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(bytes!, fit: BoxFit.cover),
                  ),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.photo_camera_outlined,
                        color: AppColors.muted),
                    const SizedBox(height: 6),
                    Text(label,
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 13)),
                  ],
                ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.olive
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(16)));
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// ป้ายกำกับฟิลด์ในฟอร์ม
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

/// แถบนำทางด้านล่างแบบเม็ดยา (pill) ตามภาพออกแบบ
class NavItem {
  const NavItem(this.icon, this.label, this.color);
  final IconData icon;
  final String label;
  final Color color;
}

class PillNavBar extends StatelessWidget {
  const PillNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onTap,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (var i = 0; i < items.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                padding: EdgeInsets.symmetric(
                    horizontal: i == index ? 16 : 12, vertical: 10),
                decoration: BoxDecoration(
                  color: i == index ? items[i].color : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(items[i].icon, size: 22, color: AppColors.brown),
                    if (i == index) ...[
                      const SizedBox(width: 6),
                      Text(items[i].label,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14)),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

void showSnack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}
