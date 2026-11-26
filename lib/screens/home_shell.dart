import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'adoption_screen.dart';
import 'lost_pet_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'report_screen.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  static const _items = [
    NavItem(Icons.map_outlined, 'แผนที่', AppColors.green),
    NavItem(Icons.search, 'ตามหา', Color(0xFF8DC9D9)),
    NavItem(Icons.add_box_outlined, 'แจ้งพบสัตว์', AppColors.green),
    NavItem(Icons.favorite_border, 'หาบ้าน', AppColors.pink),
    NavItem(Icons.account_circle_outlined, 'โปรไฟล์', AppColors.yellow),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppStore.instance,
      builder: (context, _) {
        final index = AppStore.instance.currentTab;
        return Scaffold(
          extendBody: true,
          body: IndexedStack(
            index: index,
            children: [
              const MapScreen(),
              const LostPetScreen(),
              ReportScreen(onSaved: () => AppStore.instance.setTab(0)),
              const AdoptionScreen(),
              const ProfileScreen(),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: PillNavBar(
              items: _items,
              index: index,
              onTap: (i) => AppStore.instance.setTab(i),
            ),
          ),
        );
      },
    );
  }
}

/// ระยะเว้นด้านล่างของแต่ละหน้า เพื่อไม่ให้เนื้อหาถูกแถบนำทางบัง
const double kNavBarSpace = 100;
