import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'adoption_form_screen.dart';
import 'adoption_requests_screen.dart';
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ProfileAvatar(
                      photoUrl: store.currentUser?.photoUrl ?? '',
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
                          if ((store.currentUser?.phone ?? '').isNotEmpty)
                            Text(
                              'โทร: ${store.currentUser!.phone}',
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted),
                            ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (store.currentUser?.authProvider == 'google')
                                const TagChip(
                                  'บัญชี Google',
                                  color: Color(0xFFE3F2FD),
                                ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: store.firebaseReady
                                          ? AppColors.green
                                          : const Color(0xFFD9534F),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    store.firebaseReady
                                        ? 'เชื่อมต่อ Firebase แล้ว'
                                        : 'โหมดออฟไลน์',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.muted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'แก้ไขข้อมูลโปรไฟล์',
                      icon: const Icon(Icons.edit_outlined,
                          size: 20, color: AppColors.muted),
                      onPressed: () => _openEditProfileDialog(context, store),
                    ),
                  ],
                ),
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
                    onTap: () => MapLauncher.showNavigationSheet(
                      context,
                      title: f.name,
                      location: f.location,
                    ),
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
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(distanceText(f.location),
                                style: const TextStyle(
                                    color: AppColors.berry,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.directions_outlined,
                                    size: 14, color: AppColors.brown),
                                SizedBox(width: 2),
                                Text('นำทาง',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.brown)),
                              ],
                            ),
                          ],
                        ),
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
                onPressed: () async {
                  await store.logout();
                  if (context.mounted) {
                    showSnack(context, 'ออกจากระบบเรียบร้อยแล้ว');
                  }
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
                    PhotoBox(
                        bytes: p.image,
                        imageUrl: p.imageUrl,
                        width: 48,
                        height: 48),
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
          const SizedBox(height: 8),
          _MenuTile(
            icon: Icons.inbox_outlined,
            title: 'ดูคำขอรับเลี้ยงจากผู้ใช้งาน',
            subtitle:
                'มีคำขอทั้งหมด ${store.adoptionRequests.length} รายการ (รอพิจารณา ${store.adoptionRequests.where((r) => r.status == 'pending').length})',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AdoptionRequestsScreen())),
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

  void _openEditProfileDialog(BuildContext context, AppStore store) {
    final user = store.currentUser;
    if (user == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _EditProfileSheet(
        store: store,
        user: user,
        parentContext: context,
      ),
    );
  }

  void _openRegisterPetDialog(BuildContext context, AppStore store) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _RegisterPetSheet(
        store: store,
        parentContext: context,
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.photoUrl});
  final String photoUrl;

  @override
  Widget build(BuildContext context) {
    if (photoUrl.isEmpty) {
      return const CircleAvatar(
        radius: 28,
        backgroundColor: AppColors.yellow,
        child: Icon(Icons.person, color: AppColors.brown),
      );
    }
    return ClipOval(
      child: Image.network(
        photoUrl,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const CircleAvatar(
          radius: 28,
          backgroundColor: AppColors.yellow,
          child: Icon(Icons.person, color: AppColors.brown),
        ),
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({
    required this.store,
    required this.user,
    required this.parentContext,
  });

  final AppStore store;
  final AppUser user;
  final BuildContext parentContext;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final _nameCtrl = TextEditingController(text: widget.user.name);
  late final _phoneCtrl = TextEditingController(text: widget.user.phone);
  late final _foundationCtrl =
      TextEditingController(text: widget.user.foundationName);
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _foundationCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      showSnack(widget.parentContext, 'กรุณากรอกชื่อผู้ใช้งาน');
      return;
    }
    setState(() => _saving = true);
    final err = await widget.store.updateProfile(
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      foundationName: widget.user.role == UserRole.foundation
          ? _foundationCtrl.text.trim()
          : widget.user.foundationName,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      if (widget.parentContext.mounted) {
        showSnack(widget.parentContext, err);
      }
      return;
    }
    Navigator.pop(context);
    if (widget.parentContext.mounted) {
      showSnack(widget.parentContext, 'บันทึกข้อมูลโปรไฟล์เรียบร้อยแล้ว');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('แก้ไขข้อมูลโปรไฟล์',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const FieldLabel('ชื่อ-นามสกุล *'),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(hintText: 'กรอกชื่อของคุณ'),
              ),
              const FieldLabel('เบอร์โทรศัพท์'),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(hintText: '08x-xxx-xxxx'),
              ),
              if (widget.user.role == UserRole.foundation) ...[
                const FieldLabel('ชื่อมูลนิธิ / องค์กรที่สังกัด'),
                TextField(
                  controller: _foundationCtrl,
                  decoration: const InputDecoration(hintText: 'กรอกชื่อมูลนิธิ'),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : const Text('บันทึกการเปลี่ยนแปลง'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegisterPetSheet extends StatefulWidget {
  const _RegisterPetSheet({
    required this.store,
    required this.parentContext,
  });

  final AppStore store;
  final BuildContext parentContext;

  @override
  State<_RegisterPetSheet> createState() => _RegisterPetSheetState();
}

class _RegisterPetSheetState extends State<_RegisterPetSheet> {
  final _nameCtrl = TextEditingController();
  final _breedCtrl = TextEditingController();
  final _chipCtrl = TextEditingController();
  final _featureCtrl = TextEditingController();
  AnimalType _selectedType = AnimalType.dog;
  Uint8List? _imageBytes;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _breedCtrl.dispose();
    _chipCtrl.dispose();
    _featureCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty || _breedCtrl.text.trim().isEmpty) {
      showSnack(widget.parentContext, 'กรุณากรอกชื่อและสายพันธุ์');
      return;
    }
    setState(() => _saving = true);
    final count = widget.store.userPets.length + 1;
    final code =
        'HJ-${DateTime.now().year + 543}-${count.toString().padLeft(3, '0')}';
    final err = await widget.store.addUserPet(UserPet(
      id: widget.store.newId('up'),
      petCode: code,
      name: _nameCtrl.text.trim(),
      type: _selectedType,
      breed: _breedCtrl.text.trim(),
      microchipNo:
          _chipCtrl.text.trim().isEmpty ? 'ไม่มี' : _chipCtrl.text.trim(),
      physicalFeatures: _featureCtrl.text.trim(),
      image: _imageBytes,
    ));
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      if (widget.parentContext.mounted) {
        showSnack(widget.parentContext, err);
      }
      return;
    }
    Navigator.pop(context);
    if (widget.parentContext.mounted) {
      showSnack(widget.parentContext, 'ลงทะเบียนสัตว์เลี้ยงสำเร็จ (รหัส: $code)');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ลงทะเบียนสัตว์เลี้ยง (ระบุอัตลักษณ์)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              const FieldLabel('รูปภาพสัตว์เลี้ยง'),
              ImagePickBox(
                bytes: _imageBytes,
                height: 120,
                label: 'ถ่ายรูป / อัปโหลดรูปสัตว์เลี้ยง',
                onPicked: (b) => setState(() => _imageBytes = b),
              ),
              const FieldLabel('ประเภท'),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in AnimalType.values)
                    ChoiceChip(
                      label: Text(t.label),
                      selected: _selectedType == t,
                      onSelected: (_) => setState(() => _selectedType = t),
                    ),
                ],
              ),
              const FieldLabel('ชื่อสัตว์เลี้ยง *'),
              TextField(
                controller: _nameCtrl,
                decoration:
                    const InputDecoration(hintText: 'เช่น มอมแมม, ลัคกี้'),
              ),
              const FieldLabel('สายพันธุ์ *'),
              TextField(
                controller: _breedCtrl,
                decoration:
                    const InputDecoration(hintText: 'เช่น โกลเด้น, ไทย'),
              ),
              const FieldLabel('เลขไมโครชิป (ถ้ามี)'),
              TextField(
                controller: _chipCtrl,
                decoration:
                    const InputDecoration(hintText: 'เช่น 900115xxxxxxxxx'),
              ),
              const FieldLabel('คุณลักษณะทางกายภาพ / อัตลักษณ์เด่น'),
              TextField(
                controller: _featureCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                    hintText: 'เช่น สีขน ปาน แผลเป็น หางม้วน'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : const Text('บันทึกการลงทะเบียน'),
              ),
            ],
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
