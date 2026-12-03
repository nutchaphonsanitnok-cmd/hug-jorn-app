import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'data/app_store.dart';
import 'firebase_options.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await AppStore.instance.initFirebase();
  } catch (e, st) {
    debugPrint('Firebase initialization error: $e\n$st');
    AppStore.instance.lastError = 'เชื่อมต่อ Firebase ไม่สำเร็จ: $e';
  }
  runApp(const StrayApp());
}

class StrayApp extends StatelessWidget {
  const StrayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HUG JORN',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: ListenableBuilder(
        listenable: AppStore.instance,
        builder: (context, _) {
          final store = AppStore.instance;
          if (store.authInitializing) {
            return const Scaffold(
              backgroundColor: Color(0xFFFCFAF6),
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text(
                      'กำลังเชื่อมต่อ HUG JORN...',
                      style: TextStyle(color: AppColors.brown),
                    ),
                  ],
                ),
              ),
            );
          }
          return store.currentUser == null
              ? const AuthScreen()
              : const HomeShell();
        },
      ),
    );
  }
}
