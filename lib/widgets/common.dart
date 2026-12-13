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

/// ปุ่มสลับมุมมอง List ↔ Grid สไตล์ Material 3 (เหมือนรูปตัวอย่างที่ผู้ใช้แนบ)
class ViewModeTogglePill extends StatelessWidget {
  const ViewModeTogglePill({
    super.key,
    required this.isGrid,
    required this.onChanged,
  });

  final bool isGrid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    const selectedBg = Color(0xFFC2E7FF);
    const selectedFg = Color(0xFF004A77);
    const unselectedFg = Color(0xFF1F1F1F);
    const borderColor = Color(0xFF747775);
    const height = 36.0;
    const radius = BorderRadius.all(Radius.circular(height / 2));

    return CustomPaint(
      foregroundPainter: const _PillOutlinePainter(
        color: borderColor,
        strokeWidth: 1.2,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          color: Colors.white,
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _segment(
                  selected: !isGrid,
                  icon: Icons.menu_rounded,
                  tooltip: 'มุมมองรายการ (List)',
                  selectedBg: selectedBg,
                  selectedFg: selectedFg,
                  unselectedFg: unselectedFg,
                  onTap: () => onChanged(false),
                ),
                const VerticalDivider(
                  width: 1.2,
                  thickness: 1.2,
                  color: borderColor,
                ),
                _segment(
                  selected: isGrid,
                  icon: Icons.grid_view_outlined,
                  tooltip: 'มุมมองรูปใหญ่ (Grid)',
                  selectedBg: selectedBg,
                  selectedFg: selectedFg,
                  unselectedFg: unselectedFg,
                  onTap: () => onChanged(true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _segment({
    required bool selected,
    required IconData icon,
    required String tooltip,
    required Color selectedBg,
    required Color selectedFg,
    required Color unselectedFg,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          color: selected ? selectedBg : Colors.white,
          padding: EdgeInsets.symmetric(horizontal: selected ? 13 : 15),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Icons.check_rounded, size: 16, color: selectedFg),
                const SizedBox(width: 5),
              ],
              Icon(
                icon,
                size: 18,
                color: selected ? selectedFg : unselectedFg,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillOutlinePainter extends CustomPainter {
  const _PillOutlinePainter({
    required this.color,
    required this.strokeWidth,
  });

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..isAntiAlias = true;
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _PillOutlinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// เปิดดูรูปภาพสัตว์แบบเต็มจอ (สไลด์หลายรูป + ซูมเข้าออกได้ + แสดง/ซ่อนรายละเอียดด้านล่าง)
void showFullScreenGallery(
  BuildContext context, {
  List<Uint8List> bytesList = const [],
  List<String> imageUrls = const [],
  int initialIndex = 0,
  String title = '',
  String subtitle = '',
  List<String> badges = const [],
  String description = '',
}) {
  final total = bytesList.isNotEmpty ? bytesList.length : imageUrls.length;
  if (total == 0) return;

  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => FullScreenPhotoViewer(
        bytesList: bytesList,
        imageUrls: imageUrls,
        initialIndex: initialIndex.clamp(0, total - 1),
        title: title,
        subtitle: subtitle,
        badges: badges,
        description: description,
      ),
    ),
  );
}

class FullScreenPhotoViewer extends StatefulWidget {
  const FullScreenPhotoViewer({
    super.key,
    this.bytesList = const [],
    this.imageUrls = const [],
    this.initialIndex = 0,
    this.title = '',
    this.subtitle = '',
    this.badges = const [],
    this.description = '',
  });

  final List<Uint8List> bytesList;
  final List<String> imageUrls;
  final int initialIndex;
  final String title;
  final String subtitle;
  final List<String> badges;
  final String description;

  @override
  State<FullScreenPhotoViewer> createState() => _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState extends State<FullScreenPhotoViewer> {
  late final PageController _pageCtrl =
      PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  bool _showOverlay = true;

  int get _total => widget.bytesList.isNotEmpty
      ? widget.bytesList.length
      : widget.imageUrls.length;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Widget _buildImage(int i) {
    if (widget.bytesList.isNotEmpty && i < widget.bytesList.length) {
      return Image.memory(widget.bytesList[i], fit: BoxFit.contain);
    }
    final url = widget.imageUrls[i];
    if (url.startsWith('data:image')) {
      final decoded = decodeDataUri(url);
      if (decoded != null) {
        return Image.memory(decoded, fit: BoxFit.contain);
      }
    }
    return Image.network(
      url,
      fit: BoxFit.contain,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
      errorBuilder: (_, __, ___) => const Center(
        child: Icon(Icons.broken_image_outlined,
            color: Colors.white54, size: 56),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasDetails = widget.title.isNotEmpty ||
        widget.subtitle.isNotEmpty ||
        widget.badges.isNotEmpty ||
        widget.description.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ภาพเต็มจอพร้อมหยิกซูมได้ (Pinch-to-zoom)
          Positioned.fill(
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: _total,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => setState(() => _showOverlay = !_showOverlay),
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.5,
                  child: Center(child: _buildImage(i)),
                ),
              ),
            ),
          ),

          // แถบด้านบน (จำนวนรูป + ปุ่มซ่อนรายละเอียด + ปุ่มปิด)
          if (_showOverlay)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(
                    12, MediaQuery.paddingOf(context).top + 8, 12, 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'ปิด',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close,
                          color: Colors.white, size: 26),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '${_index + 1} / $_total',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'แตะภาพเพื่อซ่อน/แสดงข้อความ',
                      onPressed: () =>
                          setState(() => _showOverlay = !_showOverlay),
                      icon: const Icon(Icons.fullscreen,
                          color: Colors.white, size: 24),
                    ),
                  ],
                ),
              ),
            ),

          // ปุ่มเลื่อนซ้าย-ขวา (สำหรับหลายรูป)
          if (_showOverlay && _total > 1) ...[
            if (_index > 0)
              Positioned(
                left: 10,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _pageCtrl.previousPage(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                    ),
                    icon: const Icon(Icons.chevron_left, size: 28),
                  ),
                ),
              ),
            if (_index < _total - 1)
              Positioned(
                right: 10,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _pageCtrl.nextPage(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                    ),
                    icon: const Icon(Icons.chevron_right, size: 28),
                  ),
                ),
              ),
          ],

          // แถบรายละเอียดสัตว์ด้านล่าง (ซ่อนได้ด้วยการแตะที่ภาพ)
          if (_showOverlay && hasDetails)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(
                    18, 22, 18, MediaQuery.paddingOf(context).bottom + 18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.black54, Colors.transparent],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.title.isNotEmpty)
                      Text(
                        widget.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    if (widget.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        widget.subtitle,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13),
                      ),
                    ],
                    if (widget.badges.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final b in widget.badges)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white24,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                b,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (widget.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        widget.description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 6),
                    const Text(
                      'แตะที่รูปเพื่อซ่อน/แสดงข้อความ · หยิกเพื่อซูมดูรายละเอียด',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// กรอบสไลด์รูปหลายรูปสำหรับหน้ารายละเอียด (แตะเพื่อเปิดดูเต็มจอได้ทันที)
class MultiPhotoCarousel extends StatefulWidget {
  const MultiPhotoCarousel({
    super.key,
    this.bytesList = const [],
    this.imageUrls = const [],
    this.height = 200,
    this.radius = 16,
    this.title = '',
    this.subtitle = '',
    this.badges = const [],
    this.description = '',
  });

  final List<Uint8List> bytesList;
  final List<String> imageUrls;
  final double height;
  final double radius;
  final String title;
  final String subtitle;
  final List<String> badges;
  final String description;

  @override
  State<MultiPhotoCarousel> createState() => _MultiPhotoCarouselState();
}

class _MultiPhotoCarouselState extends State<MultiPhotoCarousel> {
  int _index = 0;

  int get _count => widget.bytesList.isNotEmpty
      ? widget.bytesList.length
      : widget.imageUrls.length;

  @override
  Widget build(BuildContext context) {
    if (_count == 0) {
      return PhotoBox(
        height: widget.height,
        width: double.infinity,
        radius: widget.radius,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox(
        width: double.infinity,
        height: widget.height,
        child: Stack(
          children: [
            PageView.builder(
              itemCount: _count,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => showFullScreenGallery(
                  context,
                  bytesList: widget.bytesList,
                  imageUrls: widget.imageUrls,
                  initialIndex: i,
                  title: widget.title,
                  subtitle: widget.subtitle,
                  badges: widget.badges,
                  description: widget.description,
                ),
                child: PhotoBox(
                  bytes: widget.bytesList.isNotEmpty
                      ? widget.bytesList[i]
                      : null,
                  imageUrl: widget.bytesList.isEmpty
                      ? widget.imageUrls[i]
                      : null,
                  width: double.infinity,
                  height: widget.height,
                  radius: 0,
                ),
              ),
            ),
            // ปุ่มขยายดูเต็มจอมุมซ้ายล่าง
            Positioned(
              left: 10,
              bottom: 10,
              child: GestureDetector(
                onTap: () => showFullScreenGallery(
                  context,
                  bytesList: widget.bytesList,
                  imageUrls: widget.imageUrls,
                  initialIndex: _index,
                  title: widget.title,
                  subtitle: widget.subtitle,
                  badges: widget.badges,
                  description: widget.description,
                ),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fullscreen, color: Colors.white, size: 15),
                      SizedBox(width: 4),
                      Text(
                        'ดูเต็มจอ',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_count > 1)
              Positioned(
                right: 10,
                bottom: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_index + 1}/$_count',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// ช่องอัปโหลดรูปภาพสัตว์หลายรูป (สูงสุด [maxImages] รูป)
/// รองรับทั้งถ่ายภาพด้วยกล้อง และเลือกหลายรูปพร้อมกันจากคลังภาพ
class MultiImagePickBox extends StatelessWidget {
  const MultiImagePickBox({
    super.key,
    required this.images,
    required this.onChanged,
    this.existingUrls = const [],
    this.onRemoveExistingUrl,
    this.maxImages = 5,
    this.label = 'ถ่ายรูป / อัปโหลดรูปภาพสัตว์ (ได้สูงสุด 5 รูป)',
  });

  final List<Uint8List> images;
  final ValueChanged<List<Uint8List>> onChanged;
  final List<String> existingUrls;
  final ValueChanged<int>? onRemoveExistingUrl;
  final int maxImages;
  final String label;

  int get _totalCount => existingUrls.length + images.length;

  Future<void> _pick(BuildContext context) async {
    final remaining = maxImages - _totalCount;
    if (remaining <= 0) {
      showSnack(context, 'อัปโหลดได้สูงสุด $maxImages รูป');
      return;
    }

    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('ถ่ายรูปด้วยกล้อง'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text('เลือกจากคลังภาพ (เลือกเพิ่มได้อีก $remaining รูป)'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;

    final picker = ImagePicker();
    try {
      if (choice == 'camera') {
        final file = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1280,
          imageQuality: 85,
        );
        if (file == null) return;
        final bytes = await file.readAsBytes();
        onChanged([...images, bytes]);
      } else {
        final files = await picker.pickMultiImage(
          maxWidth: 1280,
          imageQuality: 85,
        );
        if (files.isEmpty) return;
        final next = [...images];
        for (final f in files.take(remaining)) {
          next.add(await f.readAsBytes());
        }
        onChanged(next);
      }
    } catch (_) {
      if (context.mounted) {
        showSnack(context, 'อัปโหลดรูปภาพล้มเหลว กรุณาลองใหม่');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _totalCount;

    return CustomPaint(
      painter: _DashedBorderPainter(),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        child: total == 0
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _pick(context),
                child: SizedBox(
                  height: 112,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.add_photo_alternate_outlined,
                          size: 30, color: AppColors.muted),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 108,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        // รูปเดิมที่บันทึกอยู่แล้ว (กรณีแก้ไข)
                        for (var i = 0; i < existingUrls.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Stack(
                              children: [
                                GestureDetector(
                                  onTap: () => showFullScreenGallery(
                                    context,
                                    imageUrls: existingUrls,
                                    initialIndex: i,
                                  ),
                                  child: PhotoBox(
                                    imageUrl: existingUrls[i],
                                    width: 104,
                                    height: 104,
                                    radius: 12,
                                  ),
                                ),
                                if (onRemoveExistingUrl != null)
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: GestureDetector(
                                      onTap: () => onRemoveExistingUrl!(i),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: Colors.black54,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.close,
                                            size: 13, color: Colors.white),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        // รูปใหม่ที่เพิ่งเลือก
                        for (var i = 0; i < images.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Stack(
                              children: [
                                GestureDetector(
                                  onTap: () => showFullScreenGallery(
                                    context,
                                    bytesList: images,
                                    initialIndex: i,
                                  ),
                                  child: PhotoBox(
                                    bytes: images[i],
                                    width: 104,
                                    height: 104,
                                    radius: 12,
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: GestureDetector(
                                    onTap: () {
                                      final next = [...images]..removeAt(i);
                                      onChanged(next);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: Colors.black54,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.close,
                                          size: 13, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        // ปุ่มเพิ่มรูปเพิ่ม
                        if (total < maxImages)
                          GestureDetector(
                            onTap: () => _pick(context),
                            child: Container(
                              width: 92,
                              height: 104,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F1E9),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_photo_alternate_outlined,
                                      color: AppColors.brown, size: 24),
                                  SizedBox(height: 4),
                                  Text(
                                    'เพิ่มรูป',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.brown,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        'เลือกแล้ว $total/$maxImages รูป (แตะรูปเพื่อดูเต็มจอ)',
                        style: const TextStyle(
                            fontSize: 11.5, color: AppColors.muted),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

/// ตัวเลือกประเภทสัตว์ (สุนัข / แมว / อื่น ๆ พร้อมช่องพิมพ์ระบุเมื่อเลือก "อื่น ๆ")
class AnimalTypeSelector extends StatelessWidget {
  const AnimalTypeSelector({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.otherController,
    this.allowDeselect = false,
    this.selectedColor,
    this.otherHint = 'ระบุประเภทสัตว์ เช่น กระต่าย, นก, เต่า',
  });

  final AnimalType? selected;
  final ValueChanged<AnimalType?> onChanged;
  final TextEditingController otherController;
  final bool allowDeselect;
  final Color? selectedColor;
  final String otherHint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final t in AnimalType.values)
              ChoiceChip(
                label: Text(t.label, style: const TextStyle(fontSize: 12.5)),
                selected: selected == t,
                selectedColor: selectedColor,
                onSelected: (v) {
                  if (!v && allowDeselect) {
                    onChanged(null);
                  } else {
                    onChanged(t);
                  }
                },
              ),
          ],
        ),
        if (selected == AnimalType.other) ...[
          const SizedBox(height: 8),
          TextField(
            controller: otherController,
            decoration: InputDecoration(
              hintText: otherHint,
              isDense: true,
              prefixIcon: const Icon(Icons.edit_outlined, size: 18),
            ),
          ),
        ],
      ],
    );
  }
}

/// ตัวเลือกเพศ (แยกจากขนาดชัดเจน: ผู้ / เมีย / อื่น ๆ พร้อมช่องพิมพ์ระบุเมื่อเลือก "อื่น ๆ")
class SexSelector extends StatelessWidget {
  const SexSelector({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.otherController,
    this.allowDeselect = false,
    this.selectedColor,
    this.otherHint = 'ระบุเพิ่มเติม เช่น ไม่ทราบเพศ, ทำหมันแล้ว',
  });

  /// ค่าในกลุ่มชิป: '', 'ผู้', 'เมีย', หรือ 'อื่น ๆ'
  final String selected;
  final ValueChanged<String> onChanged;
  final TextEditingController otherController;
  final bool allowDeselect;
  final Color? selectedColor;
  final String otherHint;

  /// แยกค่าที่เก็บในฐานข้อมูลออกเป็น (chipSelection, otherText)
  static ({String chip, String otherText}) split(String raw,
      {bool defaultEmpty = false}) {
    final v = raw.trim();
    if (v.isEmpty) {
      return (chip: defaultEmpty ? '' : 'อื่น ๆ', otherText: '');
    }
    if (v == 'ผู้' || v == 'เมีย') {
      return (chip: v, otherText: '');
    }
    if (v == 'อื่น ๆ' || v == 'ไม่ระบุ') {
      return (chip: defaultEmpty ? '' : 'อื่น ๆ', otherText: '');
    }
    return (chip: 'อื่น ๆ', otherText: v);
  }

  /// แปลงค่าที่เลือก + ข้อความช่อง "อื่น ๆ" ให้เป็นค่าสำหรับบันทึกหรือค้นหา
  static String resolve(String chip, String otherText,
      {String emptyFallback = ''}) {
    if (chip.isEmpty) return emptyFallback;
    if (chip == 'ผู้' || chip == 'เมีย') return chip;
    final custom = otherText.trim();
    return custom.isNotEmpty ? custom : 'อื่น ๆ';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final sx in AnimalIdentityOptions.sexes)
              ChoiceChip(
                label: Text(
                  sx == 'อื่น ๆ' ? 'อื่น ๆ' : 'เพศ$sx',
                  style: const TextStyle(fontSize: 12.5),
                ),
                selected: selected == sx,
                selectedColor: selectedColor,
                onSelected: (v) {
                  if (!v && allowDeselect) {
                    onChanged('');
                  } else {
                    onChanged(sx);
                  }
                },
              ),
          ],
        ),
        if (selected == 'อื่น ๆ') ...[
          const SizedBox(height: 8),
          TextField(
            controller: otherController,
            decoration: InputDecoration(
              hintText: otherHint,
              isDense: true,
              prefixIcon: const Icon(Icons.edit_outlined, size: 18),
            ),
          ),
        ],
      ],
    );
  }
}

/// ตัวเลือกขนาดลำตัว (แยกหมวดจากเพศชัดเจน: เล็ก / กลาง / ใหญ่)
class BodySizeSelector extends StatelessWidget {
  const BodySizeSelector({
    super.key,
    required this.selected,
    required this.onChanged,
    this.allowDeselect = true,
    this.selectedColor,
  });

  final String selected;
  final ValueChanged<String> onChanged;
  final bool allowDeselect;
  final Color? selectedColor;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final sz in AnimalIdentityOptions.bodySizes)
          ChoiceChip(
            label: Text('ขนาด$sz', style: const TextStyle(fontSize: 12.5)),
            selected: selected == sz,
            selectedColor: selectedColor,
            onSelected: (v) {
              if (!v && allowDeselect) {
                onChanged('');
              } else {
                onChanged(sz);
              }
            },
          ),
      ],
    );
  }
}

/// ช่องกรอกอายุ (โดยประมาณ) พร้อมปุ่มกด "ไม่ทราบ"
class AgeInputRow extends StatelessWidget {
  const AgeInputRow({
    super.key,
    required this.controller,
    required this.isUnknown,
    required this.onUnknownChanged,
    this.hintText = 'เช่น 6 เดือน, 2 ปี, ลูกสัตว์',
  });

  final TextEditingController controller;
  final bool isUnknown;
  final ValueChanged<bool> onUnknownChanged;
  final String hintText;

  static String resolve(bool isUnknown, String text,
      {String emptyFallback = ''}) {
    if (isUnknown) return 'ไม่ทราบ';
    final clean = text.trim();
    return clean.isEmpty ? emptyFallback : clean;
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            enabled: !isUnknown,
            decoration: InputDecoration(
              hintText: isUnknown ? 'ไม่ทราบอายุ' : hintText,
              isDense: true,
              prefixIcon: const Icon(Icons.cake_outlined, size: 18),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilterChip(
          selected: isUnknown,
          selectedColor: AppColors.yellow,
          label: const Text('ไม่ทราบ', style: TextStyle(fontSize: 12.5)),
          onSelected: (v) {
            if (v) controller.clear();
            onUnknownChanged(v);
          },
        ),
      ],
    );
  }
}
