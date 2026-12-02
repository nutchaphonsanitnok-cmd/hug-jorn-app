import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import '../widgets/common.dart';

/// บริการเปิดแอปนำทางภายนอก (Google Maps / Apple Maps)
class MapLauncher {
  /// แสดง Bottom Sheet ให้ผู้ใช้เลือกเปิด Google Maps หรือ Apple Maps
  static void showNavigationSheet(
    BuildContext context, {
    required String title,
    LatLng? location,
    String? query,
  }) {
    if (location == null && (query == null || query.trim().isEmpty)) {
      showSnack(context, 'ไม่พบข้อมูลพิกัดหรือสถานที่สำหรับนำทาง');
      return;
    }

    final coordText = location != null
        ? '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}'
        : query!.trim();

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'เลือกแอปสำหรับนำทาง',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.brown,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$title ($coordText)',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 16),
              _NavOptionTile(
                icon: Icons.map_outlined,
                iconBg: const Color(0xFFE3F2FD),
                iconColor: const Color(0xFF1A73E8),
                title: 'เปิดด้วย Google Maps',
                subtitle: 'นำทางเส้นทางผ่าน Google Maps',
                onTap: () {
                  Navigator.pop(ctx);
                  openGoogleMaps(context,
                      location: location, query: query, label: title);
                },
              ),
              const SizedBox(height: 10),
              _NavOptionTile(
                icon: Icons.explore_outlined,
                iconBg: const Color(0xFFE8F5E9),
                iconColor: const Color(0xFF2E7D32),
                title: 'เปิดด้วย Apple Maps',
                subtitle: 'นำทางเส้นทางผ่าน Apple Maps (เหมาะสำหรับ iOS/macOS)',
                onTap: () {
                  Navigator.pop(ctx);
                  openAppleMaps(context,
                      location: location, query: query, label: title);
                },
              ),
              const SizedBox(height: 10),
              _NavOptionTile(
                icon: Icons.copy_outlined,
                iconBg: const Color(0xFFF5EFE6),
                iconColor: AppColors.brown,
                title: 'คัดลอกพิกัด / สถานที่',
                subtitle: coordText,
                onTap: () async {
                  Navigator.pop(ctx);
                  await Clipboard.setData(ClipboardData(text: coordText));
                  if (context.mounted) {
                    showSnack(context, 'คัดลอกพิกัดแล้ว: $coordText');
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> openGoogleMaps(
    BuildContext context, {
    LatLng? location,
    String? query,
    String? label,
  }) async {
    final Uri uri;
    if (location != null) {
      uri = Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'destination': '${location.latitude},${location.longitude}',
      });
    } else {
      uri = Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': query!.trim(),
      });
    }
    await _launch(context, uri, 'Google Maps');
  }

  static Future<void> openAppleMaps(
    BuildContext context, {
    LatLng? location,
    String? query,
    String? label,
  }) async {
    final Uri uri;
    if (location != null) {
      uri = Uri.https('maps.apple.com', '/', {
        'daddr': '${location.latitude},${location.longitude}',
        'dirflg': 'd',
        if (label != null && label.isNotEmpty) 'q': label,
      });
    } else {
      uri = Uri.https('maps.apple.com', '/', {
        'q': query!.trim(),
      });
    }
    await _launch(context, uri, 'Apple Maps');
  }

  static Future<void> _launch(
    BuildContext context,
    Uri uri,
    String appName,
  ) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        showSnack(context, 'ไม่สามารถเปิด $appName ได้ในอุปกรณ์นี้');
      }
    } catch (_) {
      if (context.mounted) {
        showSnack(context, 'ไม่สามารถเปิด $appName ได้ในอุปกรณ์นี้');
      }
    }
  }
}

class _NavOptionTile extends StatelessWidget {
  const _NavOptionTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.brown,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const Icon(Icons.open_in_new, size: 18, color: AppColors.muted),
        ],
      ),
    );
  }
}
