import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/common.dart';

/// ตัวช่วยเปิดแอปโทรศัพท์ (`tel:`) สำหรับโทรติดต่อมูลนิธิหรือผู้ใช้งานได้ทันที
class PhoneLauncher {
  static Future<void> call(
    BuildContext context,
    String phone, {
    String? contactName,
  }) async {
    final trimmed = phone.trim();
    final clean = trimmed.replaceAll(RegExp(r'[^0-9+]'), '');
    final targetLabel = (contactName != null && contactName.trim().isNotEmpty)
        ? contactName.trim()
        : 'ผู้ติดต่อ';

    if (clean.isEmpty) {
      if (context.mounted) {
        showSnack(context, '$targetLabel ยังไม่ได้ระบุเบอร์โทรศัพท์ติดต่อ');
      }
      return;
    }

    final uri = Uri(scheme: 'tel', path: clean);
    try {
      final launched = await launchUrl(uri);
      if (!launched && context.mounted) {
        showSnack(context, 'เบอร์ติดต่อ $targetLabel: $trimmed');
      }
    } catch (_) {
      if (context.mounted) {
        showSnack(context, 'เบอร์ติดต่อ $targetLabel: $trimmed');
      }
    }
  }
}
