import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// บริการอัปโหลดรูปภาพและเอกสารไปยัง Firebase Storage (บทที่ 3.3.2)
///
/// - ช่องทางหลัก: อัปโหลดไปยัง Firebase Storage แล้วคืนค่า Download URL
/// - กรณีสำรอง (Fallback): หากยังไม่ได้เปิดใช้งาน Storage Bucket บนแผน Spark
///   จะย่อขนาดภาพเป็น JPEG และแปลงเป็น data URI เพื่อบันทึกใช้งานจริงได้ทันที
class FirebaseMediaService {
  static final FirebaseStorage _storage = FirebaseStorage.instance;
  static bool _storageUnavailable = false;

  /// อัปโหลดไฟล์ภาพไปยัง Firebase Storage ที่ [storagePath]
  /// คืนค่า Download URL (หรือ data URI หาก Storage ยังไม่เปิดใช้บนแผน Spark)
  static Future<String> uploadImage({
    required Uint8List bytes,
    required String storagePath,
    String contentType = 'image/jpeg',
    int maxFallbackBytes = 140 * 1024,
  }) async {
    if (_storageUnavailable) {
      return await _compressToDataUri(bytes, maxFallbackBytes);
    }
    try {
      final ref = _storage.ref().child(storagePath);
      final task = ref.putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );
      final snapshot = await task.timeout(const Duration(seconds: 4));
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      _storageUnavailable = true;
      debugPrint(
        'Firebase Storage unavailable ($e) — using compressed data URI fallback for $storagePath',
      );
      return await _compressToDataUri(bytes, maxFallbackBytes);
    }
  }

  /// อัปโหลดหลายรูปภาพพร้อมกัน (รองรับสูงสุด 5 รูป และควบคุมขนาดให้ไม่เกินขีดจำกัด Firestore)
  static Future<List<String>> uploadMultipleImages({
    required List<Uint8List> images,
    required String folderPath,
  }) async {
    final urls = <String>[];
    final maxPerImageBytes = images.length > 1 ? 85 * 1024 : 140 * 1024;
    for (var i = 0; i < images.length; i++) {
      final url = await uploadImage(
        bytes: images[i],
        storagePath: '$folderPath/$i.jpg',
        maxFallbackBytes: maxPerImageBytes,
      );
      urls.add(url);
    }
    return urls;
  }

  /// ลบไฟล์ภาพจาก Firebase Storage (เฉพาะที่เป็น URL ของ Storage)
  static Future<void> deleteByUrl(String? url) async {
    if (url == null || !url.startsWith('http')) return;
    try {
      await _storage.refFromURL(url).delete();
    } catch (_) {
      // ไม่ต้อง throw หากไฟล์ถูกลบไปแล้วหรือไม่มีสิทธิ์
    }
  }

  static Future<String> _compressToDataUri(
    Uint8List bytes,
    int maxBytes,
  ) async {
    final compressed = await compute(
      _resizeAndEncodeJpeg,
      (bytes: bytes, maxBytes: maxBytes),
    );
    return 'data:image/jpeg;base64,${base64Encode(compressed)}';
  }

  static Uint8List _resizeAndEncodeJpeg(
    ({Uint8List bytes, int maxBytes}) args,
  ) {
    final decoded = img.decodeImage(args.bytes);
    if (decoded == null) return args.bytes;

    // ย่อขนาดไม่เกิน 640px เพื่อควบคุมขนาดเอกสาร Firestore ให้เล็กและโหลดเร็ว
    final resized = decoded.width > 640 || decoded.height > 640
        ? img.copyResize(
            decoded,
            width: decoded.width >= decoded.height ? 640 : null,
            height: decoded.height > decoded.width ? 640 : null,
          )
        : decoded;

    var quality = 70;
    var encoded = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
    while (encoded.length > args.maxBytes && quality > 24) {
      quality -= 12;
      encoded = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
    }
    return encoded;
  }
}
