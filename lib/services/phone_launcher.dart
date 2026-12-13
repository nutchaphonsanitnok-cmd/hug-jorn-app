import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import '../widgets/common.dart';
import 'phone_dialer_stub.dart'
    if (dart.library.js_interop) 'phone_dialer_web.dart' as web_dialer;

/// ตัวช่วยโทรติดต่อ: แสดงหน้าต่างยืนยันเบอร์โทรศัพท์ก่อนทุกครั้ง (ป้องกันการกดโดนแล้วโทรออกทันที)
/// พร้อมตัวเลือกเปิดแอปโทรศัพท์ (`tel:`) และคัดลอกเบอร์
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

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCF5E3),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.call_outlined,
                      color: Color(0xFF1E7E34),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          targetLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.brown,
                          ),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(
                          trimmed,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1E7E34),
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: const Color(0xFF2E7D32),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  final uri = Uri(scheme: 'tel', path: clean);
                  if (kIsWeb) {
                    final opened = web_dialer.openPhoneDialerSync(uri.toString());
                    Navigator.pop(ctx);
                    if (opened) return;
                  } else {
                    Navigator.pop(ctx);
                  }
                  _launchDialerFallback(context, uri, targetLabel, trimmed);
                },
                icon: const Icon(Icons.call, size: 19),
                label: Text(
                  'โทรออก ($trimmed)',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  foregroundColor: AppColors.brown,
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await Clipboard.setData(ClipboardData(text: trimmed));
                  if (context.mounted) {
                    showSnack(context, 'คัดลอกเบอร์ $trimmed แล้ว');
                  }
                },
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text(
                  'คัดลอกเบอร์โทรศัพท์',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _launchDialerFallback(
    BuildContext context,
    Uri uri,
    String targetLabel,
    String displayPhone,
  ) async {
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      );
      if (!launched && context.mounted) {
        showSnack(context, 'เบอร์ติดต่อ $targetLabel: $displayPhone');
      }
    } catch (_) {
      if (context.mounted) {
        showSnack(context, 'เบอร์ติดต่อ $targetLabel: $displayPhone');
      }
    }
  }
}
