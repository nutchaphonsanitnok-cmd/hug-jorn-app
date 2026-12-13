import 'package:web/web.dart' as web;

/// เปิดแอปโทรศัพท์ของมือถือจากเว็บเบราว์เซอร์แบบ synchronous ในเหตุการณ์แตะของผู้ใช้
/// ใช้ `<a href="tel:...">` เพื่อให้ iOS Safari และ Android Chrome เด้งเข้าหน้าโทรทันทีโดยไม่ถูกบล็อกป๊อปอัป
bool openPhoneDialerSync(String telUri) {
  try {
    final anchor = web.HTMLAnchorElement()
      ..href = telUri
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    return true;
  } catch (_) {
    return false;
  }
}
