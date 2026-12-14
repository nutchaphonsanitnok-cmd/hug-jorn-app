// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// การตั้งค่า Firebase สำหรับโปรเจกต์ Strayanimalapp (strayanimalapp)
///
/// รองรับ Web ทันทีจากค่า Config ใน Firebase Console
/// หากต้องการ build บน Android/iOS ให้เพิ่มแอปใน Firebase Console
/// แล้วนำค่า apiKey/appId มาใส่ใน android/ios หรือรัน `flutterfire configure`
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return web;
      case TargetPlatform.macOS:
        return web;
      case TargetPlatform.windows:
        return web;
      case TargetPlatform.linux:
        return web;
      default:
        return web;
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAEKwNEaIwSI363sp65plYb58NZjw1ZoR0',
    appId: '1:855757301228:android:11bd05e8b54f3b8c284cc9',
    messagingSenderId: '855757301228',
    projectId: 'strayanimalapp',
    databaseURL: 'https://strayanimalapp-default-rtdb.firebaseio.com',
    storageBucket: 'strayanimalapp.firebasestorage.app',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAe9MJg6D09_udyKp5q9mpSSFSqimCJ4H0',
    appId: '1:855757301228:web:37869f56756aae35284cc9',
    messagingSenderId: '855757301228',
    projectId: 'strayanimalapp',
    authDomain: 'strayanimalapp.firebaseapp.com',
    storageBucket: 'strayanimalapp.firebasestorage.app',
    measurementId: 'G-XEDR1YDBLM',
  );
}
