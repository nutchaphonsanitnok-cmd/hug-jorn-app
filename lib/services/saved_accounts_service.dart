import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// ข้อมูลบัญชีที่เคยเข้าสู่ระบบบนอุปกรณ์นี้สำหรับสลับบัญชีอย่างรวดเร็ว (Quick Account Switch)
class SavedAccount {
  const SavedAccount({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
    required this.authProvider,
    required this.lastUsedAt,
    this.photoUrl = '',
    this.encodedSecret = '',
  });

  final String uid;
  final String email;
  final String name;
  final UserRole role;
  final String authProvider; // 'google' | 'password'
  final DateTime lastUsedAt;
  final String photoUrl;
  final String encodedSecret;

  bool get isGoogle => authProvider == 'google';
  bool get canOneTapSwitch => isGoogle || encodedSecret.isNotEmpty;

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'email': email,
        'name': name,
        'role': role.name,
        'authProvider': authProvider,
        'lastUsedAt': lastUsedAt.toIso8601String(),
        'photoUrl': photoUrl,
        'encodedSecret': encodedSecret,
      };

  factory SavedAccount.fromMap(Map<String, dynamic> map) {
    return SavedAccount(
      uid: (map['uid'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      name: (map['name'] as String?) ?? 'ผู้ใช้งาน HUG JORN',
      role: UserRoleLabel.fromName(map['role'] as String?),
      authProvider: (map['authProvider'] as String?) ?? 'password',
      lastUsedAt: DateTime.tryParse((map['lastUsedAt'] as String?) ?? '') ??
          DateTime.now(),
      photoUrl: (map['photoUrl'] as String?) ?? '',
      encodedSecret: (map['encodedSecret'] as String?) ?? '',
    );
  }
}

class SavedAccountsService {
  static const _storageKey = 'hug_jorn_saved_accounts_v1';
  static const _maxAccounts = 8;
  static const _salt = 'hj_acc_v2::';

  static String _encodeSecret(String password) {
    if (password.isEmpty) return '';
    final bytes = utf8.encode('$_salt$password');
    final masked = [for (var i = 0; i < bytes.length; i++) bytes[i] ^ ((i * 31 + 73) & 0xFF)];
    return base64UrlEncode(masked);
  }

  static String? decodeSecret(String encoded) {
    if (encoded.isEmpty) return null;
    try {
      final masked = base64Url.decode(encoded);
      final bytes = [for (var i = 0; i < masked.length; i++) masked[i] ^ ((i * 31 + 73) & 0xFF)];
      final raw = utf8.decode(bytes);
      if (!raw.startsWith(_salt)) return null;
      return raw.substring(_salt.length);
    } catch (_) {
      return null;
    }
  }

  static Future<List<SavedAccount>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = <SavedAccount>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final acc = SavedAccount.fromMap(item);
          if (acc.email.isNotEmpty) list.add(acc);
        } else if (item is Map) {
          final acc = SavedAccount.fromMap(Map<String, dynamic>.from(item));
          if (acc.email.isNotEmpty) list.add(acc);
        }
      }
      list.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
      return list;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _persist(List<SavedAccount> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode([for (final a in list) a.toMap()]);
      await prefs.setString(_storageKey, encoded);
    } catch (_) {
      // ข้ามเงียบ ๆ หากอยู่ในสภาพแวดล้อมทดสอบที่ไม่มี SharedPreferences
    }
  }

  static Future<List<SavedAccount>> saveAccount(
    AppUser user, {
    String? password,
  }) async {
    final cleanEmail = user.email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return await load();

    final current = [...await load()];
    final existingIdx = current.indexWhere(
      (a) =>
          a.email.trim().toLowerCase() == cleanEmail ||
          (user.id.isNotEmpty && a.uid == user.id),
    );
    final existing = existingIdx >= 0 ? current[existingIdx] : null;
    if (existingIdx >= 0) current.removeAt(existingIdx);

    // เก็บเฉพาะ URL ปกติที่ไม่ใหญ่เกินไป (หลีกเลี่ยง base64 ขนาดใหญ่ใน localStorage)
    final safePhoto =
        user.photoUrl.startsWith('http') && user.photoUrl.length <= 1024
            ? user.photoUrl
            : (existing?.photoUrl ?? '');

    final secret = (password != null && password.isNotEmpty)
        ? _encodeSecret(password)
        : (user.authProvider == 'google' ? '' : (existing?.encodedSecret ?? ''));

    final entry = SavedAccount(
      uid: user.id.isNotEmpty ? user.id : (existing?.uid ?? ''),
      email: cleanEmail,
      name: user.name.trim().isNotEmpty
          ? user.name.trim()
          : (existing?.name ?? cleanEmail),
      role: user.role,
      authProvider: user.authProvider,
      lastUsedAt: DateTime.now(),
      photoUrl: safePhoto,
      encodedSecret: secret,
    );

    current.insert(0, entry);
    final trimmed = current.take(_maxAccounts).toList();
    await _persist(trimmed);
    return trimmed;
  }

  static Future<List<SavedAccount>> removeAccount(String email) async {
    final target = email.trim().toLowerCase();
    final current = [...await load()]
      ..removeWhere((a) => a.email.trim().toLowerCase() == target);
    await _persist(current);
    return current;
  }
}
