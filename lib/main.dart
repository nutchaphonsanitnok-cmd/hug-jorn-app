import 'package:flutter/material.dart';

import 'screens/home_shell.dart';
import 'theme.dart';

void main() {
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
      home: const HomeShell(),
    );
  }
}
