import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'adoption_form_screen.dart';
import 'add_lost_pet_screen.dart';
import 'admin_portal_screen.dart';
import 'foundation_admin_screen.dart';
import 'home_shell.dart';
import 'map_screen.dart' show distanceText;

/// หน้าโปรไฟล์ + เมนูตามบทบาท (สมาชิก / มูลนิธิ / ผู้ดูแลระบบ)
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, kNavBarSpace),
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Image.asset(
                    'assets/images/logo.png',
                    height: 80,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const ScreenHeader(title: 'โปรไฟล์'),
              const SizedBox(height: 14),
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 28,
                      backgroundColor: AppColors.yellow,
                      child: Icon(Icons.person, color: AppColors.brown),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(store.currentUser?.name ?? 'ผู้ใช้งาน HUG JORN',
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w700)),
                          Text(
                              '${store.currentUser?.email ?? ''} · ${store.role.label}',
                              style: const TextStyle(color: AppColors.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const FieldLabel('สลับบทบาท (โหมดทดลอง)'),
              SegmentedButton<UserRole>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: UserRole.member, label: Text('สมาชิก')),
                  ButtonSegment(
                      value: UserRole.foundation, label: Text('มูลนิธิ')),
                  ButtonSegment(value: UserRole.admin, label: Text('แอดมิน')),
                ],
                selected: {store.role},
                onSelectionChanged: (s) => store.setRole(s.first),
              ),
              const SizedBox(height: 16),
              ..._roleSection(context, store),
              const FieldLabel('มูลนิธิใกล้คุณ (คำนวณด้วยสูตร Haversine)'),
              if (!store.hasRealLocation)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                      'พิกัดอ้างอิง: พื้นที่ ม.รามคำแหง หัวหมาก (ตามขอบเขตการศึกษา)',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ),
              for (final f in store.nearestFoundations())
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    child: Row(
                      children: [
                        const Icon(Icons.home_work_outlined,
                            color: AppColors.berry),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(f.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              Text(f.address,
                                  style: const TextStyle(
                                      fontSize: 12, color: AppColors.muted)),
                            ],
                          ),
                        ),
                        Text(distanceText(f.location),
                            style: const TextStyle(
                                color: AppColors.berry,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: const Color(0xFFD9534F),
                  side: const BorderSide(color: Color(0xFFEAA2A0)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () {
                  store.logout();
                  showSnack(context, 'ออกจากระบบเรียบร้อยแล้ว');
                },
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('ออกจากระบบ (Logout)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _roleSection(BuildContext context, AppStore store) {
    switch (store.role) {
      case UserRole.member:
        return [
          Row(
            children: [
              _Stat('สัตว์จรที่แจ้ง', store.strays.length, AppColors.green),
              const SizedBox(width: 10),
              _Stat('ประกาศสัตว์หาย', store.lostPets.length, AppColors.yellow),
              const SizedBox(width: 10),
              _Stat('รอบ้านใหม่', store.adoptions.length, AppColors.pink),
            ],
          ),
          const SizedBox(height: 14),
          const FieldLabel('สัตว์เลี้ยงของฉัน (ระบบลงทะเบียนสัตว์เลี้ยง)'),
          for (final p in store.userPets)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: Row(
                  children: [
                    PhotoBox(bytes: p.image, width: 48, height: 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(p.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(width: 8),
                              TagChip(p.petCode, color: AppColors.yellow),
                            ],
                          ),
                          Text(
                              'ไมโครชิป: ${p.microchipNo} · ${p.type.label} (${p.breed})',
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                          if (p.physicalFeatures.isNotEmpty)
                            Text('อัตลักษณ์: ${p.physicalFeatures}',
                                style: const TextStyle(
                                    fontSize: 11, color: AppColors.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              foregroundColor: AppColors.brown,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _openRegisterPetDialog(context, store),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('ลงทะเบียนสัตว์เลี้ยงใหม่'),
          ),
          const SizedBox(height: 10),
          _MenuTile(
            icon: Icons.campaign_outlined,
            title: 'เพิ่มข้อมูลสัตว์หาย / ประกาศตามหา',
            subtitle: 'กรอกรายละเอียดเพื่อสร้างประกาศตามหาสัตว์หาย',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AddLostPetScreen())),
          ),
          const SizedBox(height: 10),
        ];
      case UserRole.foundation:
        return [
          _MenuTile(
            icon: Icons.add_home_outlined,
            title: 'เพิ่มประกาศหาบ้าน',
            subtitle: 'สร้างประกาศให้สัตว์จรจัดได้บ้านใหม่',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AdoptionFormScreen())),
          ),
        ];
      case UserRole.admin:
        return [
          _MenuTile(
            icon: Icons.admin_panel_settings_outlined,
            title: 'เปิดหน้า Admin Portal (ระบบจัดการข้อมูล)',
            subtitle:
                'จัดการข้อมูลมูลนิธิ, เพิ่มมูลนิธิใหม่, ข้อมูลสัตว์ และผู้ใช้งาน',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AdminPortalScreen())),
          ),
          const SizedBox(height: 8),
          _MenuTile(
            icon: Icons.list_alt_outlined,
            title: 'รายการมูลนิธิในระบบ (แบบย่อ)',
            subtitle:
                'ทั้งหมด ${store.foundations.length} แห่ง · อนุมัติแล้ว ${store.approvedFoundations.length}',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const FoundationAdminScreen())),
          ),
        ];
    }
  }

  void _openRegisterPetDialog(BuildContext context, AppStore store) {
    final nameCtrl = TextEditingController();
    final breedCtrl = TextEditingController();
    final chipCtrl = TextEditingController();
    final featureCtrl = TextEditingController();
    var selectedType = AnimalType.dog;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('ลงทะเบียนสัตว์เลี้ยง (ระบุอัตลักษณ์)',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  const FieldLabel('ประเภท'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final t in AnimalType.values)
                        ChoiceChip(
                          label: Text(t.label),
                          selected: selectedType == t,
                          onSelected: (_) =>
                              setModalState(() => selectedType = t),
                        ),
                    ],
                  ),
                  const FieldLabel('ชื่อสัตว์เลี้ยง *'),
                  TextField(
                    controller: nameCtrl,
                    decoration:
                        const InputDecoration(hintText: 'เช่น มอมแมม, ลัคกี้'),
                  ),
                  const FieldLabel('สายพันธุ์ *'),
                  TextField(
                    controller: breedCtrl,
                    decoration:
                        const InputDecoration(hintText: 'เช่น โกลเด้น, ไทย'),
                  ),
                  const FieldLabel('เลขไมโครชิป (ถ้ามี)'),
                  TextField(
                    controller: chipCtrl,
                    decoration:
                        const InputDecoration(hintText: 'เช่น 900115xxxxxxxxx'),
                  ),
                  const FieldLabel('คุณลักษณะทางกายภาพ / อัตลักษณ์เด่น'),
                  TextField(
                    controller: featureCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        hintText: 'เช่น สีขน ปาน แผลเป็น หางม้วน'),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () {
                      if (nameCtrl.text.trim().isEmpty ||
                          breedCtrl.text.trim().isEmpty) {
                        showSnack(context, 'กรุณากรอกชื่อและสายพันธุ์');
                        return;
                      }
                      final count = store.userPets.length + 1;
                      final code =
                          'HJ-${DateTime.now().year + 543}-${count.toString().padLeft(3, '0')}';
                      store.addUserPet(UserPet(
                        id: store.newId('up'),
                        petCode: code,
                        name: nameCtrl.text.trim(),
                        type: selectedType,
                        breed: breedCtrl.text.trim(),
                        microchipNo: chipCtrl.text.trim().isEmpty
                            ? 'ไม่มี'
                            : chipCtrl.text.trim(),
                        physicalFeatures: featureCtrl.text.trim(),
                      ));
                      Navigator.pop(ctx);
                      showSnack(
                          context, 'ลงทะเบียนสัตว์เลี้ยงสำเร็จ (รหัส: $code)');
                    },
                    child: const Text('บันทึกการลงทะเบียน'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color);
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text('$value',
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(icon, color: AppColors.berry, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(subtitle,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
