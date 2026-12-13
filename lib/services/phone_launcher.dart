import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/common.dart';
import 'phone_dialer_stub.dart'
    if (dart.library.js_interop) 'phone_dialer_web.dart' as web_dialer;

/// ตัวช่วยเปิดหน้าแอปโทรศัพท์ (`tel:`) ของมือถือพร้อมกรอกเบอร์ให้ เพื่อให้ผู้ใช้กดโทรออกได้ทันที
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

    // บนเว็บ (โดยเฉพาะ iOS Safari / Android Chrome) ต้องเปิด `tel:` แบบ synchronous
    // ผ่าน `<a href="tel:...">` ใน tap gesture เพื่อให้เด้งเข้าหน้าโทรศัพท์มือถือทันที
    if (kIsWeb) {
      final opened = web_dialer.openPhoneDialerSync(uri.toString());
      if (opened) return;
    }

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      );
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
