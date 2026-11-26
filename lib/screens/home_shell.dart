import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';
import 'adoption_screen.dart';
import 'lost_pet_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'report_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _items = [
    NavItem(Icons.map_outlined, 'แผนที่', AppColors.green),
    NavItem(Icons.search, 'สัตว์หาย', AppColors.yellow),
    NavItem(Icons.add_box_outlined, 'แจ้ง', AppColors.green),
    NavItem(Icons.favorite_border, 'หาบ้าน', AppColors.pink),
    NavItem(Icons.account_circle_outlined, 'โปรไฟล์', AppColors.yellow),
  ];

  void _goTo(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: [
          const MapScreen(),
          const LostPetScreen(),
          ReportScreen(onSaved: () => _goTo(0)),
          const AdoptionScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: PillNavBar(items: _items, index: _index, onTap: _goTo),
      ),
    );
  }
}

/// ระยะเว้นด้านล่างของแต่ละหน้า เพื่อไม่ให้เนื้อหาถูกแถบนำทางบัง
const double kNavBarSpace = 100;
