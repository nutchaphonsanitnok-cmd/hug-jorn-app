import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/map_launcher.dart';
import '../services/phone_launcher.dart';
import '../services/saved_accounts_service.dart';
import '../theme.dart';
import '../utils/haversine.dart';
import '../widgets/common.dart';
import 'admin_portal_screen.dart';
import 'adoption_form_screen.dart';
import 'adoption_requests_screen.dart';
import 'chat_screen.dart';
import 'foundation_cases_screen.dart';
import 'home_shell.dart';
import 'pet_id_card_screen.dart';

/// หน้าโปรไฟล์ (สไลด์ Mockup หน้า 15):
/// - ข้อมูลผู้ใช้ + Google Avatar + แก้ไขโปรไฟล์
/// - สัตว์เลี้ยงของฉัน (Animal ID, ชนิด, สี, เลขไมโครชิป + ปุ่ม "ดูบัตรสัตว์เลี้ยง")
/// - กล่องข้อความ / แชทประสานงานระหว่างผู้ใช้–มูลนิธิ
/// - มูลนิธิช่วยเหลือสัตว์จรจัดใกล้คุณ (KNN: K=3 / 5 / ทั้งหมด + ความพร้อม + ปุ่ม "ดูข้อมูลมูลนิธิ")
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  int _knnK = 3; // ค่าเริ่มต้นแสดง 3 มูลนิธิใกล้ที่สุด
  int _adminPage = -1; // -1=โปรไฟล์, 0=แดชบอร์ด, 1=มูลนิธิ, 2=สัตว์, 3=ผู้ใช้, 4=หาบ้าน

  static const _adminMenuItems = <({int id, IconData icon, String label})>[
    (id: 0, icon: Icons.grid_view_outlined, label: 'แดชบอร์ด'),
    (id: 1, icon: Icons.account_balance_outlined, label: 'จัดการข้อมูลมูลนิธิ'),
    (id: 2, icon: Icons.pets_outlined, label: 'จัดการข้อมูลสัตว์'),
    (id: 3, icon: Icons.people_outline, label: 'จัดการผู้ใช้งาน'),
    (id: 4, icon: Icons.home_outlined, label: 'ประกาศหาบ้าน'),
  ];

  String _pageTitle(bool isAdmin) {
    if (!isAdmin || _adminPage < 0) return 'โปรไฟล์';
    for (final item in _adminMenuItems) {
      if (item.id == _adminPage) return item.label;
    }
    return 'Admin Portal';
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final isAdmin = store.role == UserRole.admin;
        final activeAdminPage = isAdmin ? _adminPage : -1;
        final knnFoundations = store.knnFoundationsNear(
          store.userLocation,
          k: _knnK == 0 ? 100 : _knnK,
          prioritizeReady: false,
        );

        Widget buildHeaderRow() => Row(
              children: [
                if (isAdmin) ...[
                  IconButton.filledTonal(
                    tooltip: 'เมนูหลัก Admin',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.brown,
                      side: const BorderSide(color: AppColors.border),
                    ),
                    icon: const Icon(Icons.menu_rounded, size: 22),
                    onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(child: ScreenHeader(title: _pageTitle(isAdmin))),
                IconButton.filledTonal(
                  tooltip: 'ตั้งค่าบัญชีและโปรไฟล์',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.brown,
                    side: const BorderSide(color: AppColors.border),
                  ),
                  icon: const Icon(Icons.settings_outlined, size: 22),
                  onPressed: () => _openSettingsSheet(context, store),
                ),
              ],
            );

        final body = SafeArea(
          bottom: false,
          child: activeAdminPage >= 0
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: buildHeaderRow(),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFE8DC)),
                    Expanded(
                      child: AdminPortalScreen(
                        embedded: true,
                        selectedMenu: activeAdminPage,
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, kNavBarSpace),
                  children: [
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Image.asset(
                          'assets/images/logo.png',
                          height: 74,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    buildHeaderRow(),
                    const SizedBox(height: 14),
                    AppCard(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: () => _pickProfilePhoto(context, store),
                            child: Stack(
                              children: [
                                _ProfileAvatar(
                                  photoUrl: store.currentUser?.photoUrl ?? '',
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: AppColors.border, width: 1),
                                    ),
                                    child: const Icon(Icons.camera_alt_outlined,
                                        size: 12, color: AppColors.brown),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    store.currentUser?.name ??
                                        'ผู้ใช้งาน HUG JORN',
                                    style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700)),
                                Text(
                                    '${store.currentUser?.email ?? ''} · ${store.role.label}',
                                    style:
                                        const TextStyle(color: AppColors.muted)),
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
                                    if (store.currentUser?.authProvider ==
                                        'google')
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
                                              ? 'เชื่อมต่อ Firebase แล้ว (v2)'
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
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (store.role == UserRole.foundation)
                      _foundationVerificationBanner(store),

                    // กล่องข้อความ / แชทสื่อสารระหว่างผู้ใช้–มูลนิธิ (สไลด์บทที่ 1)
                    _MenuTile(
                      icon: Icons.chat_bubble_outline,
                      title: 'กล่องข้อความ / แชทประสานงาน',
                      subtitle: store.chatRooms.isEmpty
                          ? 'สื่อสารกับมูลนิธิหรือเจ้าของประกาศสัตว์หายแบบเรียลไทม์'
                          : 'มีห้องสนทนา ${store.chatRooms.length} ห้อง · ล่าสุด: ${store.chatRooms.first.title}',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const ChatListScreen()),
                      ),
                    ),
                    const SizedBox(height: 12),

                    ..._roleSection(context, store),

                    // มูลนิธิช่วยเหลือสัตว์จรจัดใกล้คุณ (จัดลำดับด้วยระยะทางใกล้ที่สุด + ความพร้อม)
                    Row(
                      children: [
                        const Expanded(
                          child: FieldLabel('มูลนิธิช่วยเหลือสัตว์จรจัดใกล้คุณ'),
                        ),
                        DropdownButton<int>(
                          value: _knnK,
                          underline: const SizedBox.shrink(),
                          style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.brown,
                              fontWeight: FontWeight.w600),
                          items: const [
                            DropdownMenuItem(
                                value: 1, child: Text('ใกล้สุด 1 แห่ง')),
                            DropdownMenuItem(
                                value: 3, child: Text('ใกล้สุด 3 แห่ง')),
                            DropdownMenuItem(
                                value: 5, child: Text('ใกล้สุด 5 แห่ง')),
                            DropdownMenuItem(value: 0, child: Text('ทั้งหมด')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _knnK = v);
                          },
                        ),
                      ],
                    ),
                    if (!store.hasRealLocation)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                            'พิกัดอ้างอิง: พื้นที่ ม.รามคำแหง หัวหมาก (เรียงตามระยะทางใกล้ที่สุด)',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                      ),
                    if (knnFoundations.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(
                          child: Text('ยังไม่มีมูลนิธิที่ผ่านการตรวจสอบในระบบ',
                              style: TextStyle(color: AppColors.muted)),
                        ),
                      ),
                    for (final m in knnFoundations)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _FoundationProfileCard(match: m),
                      ),
                  ],
                ),
        );

        if (!isAdmin) return body;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: AppColors.cream,
          drawer: Drawer(
            width: 265,
            backgroundColor: const Color(0xFFFAF7F0),
            child: SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                      child: Text(
                        'เมนูหลัก Admin',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF8A7B6C),
                        ),
                      ),
                    ),
                    _adminDrawerTile(
                      icon: Icons.person_outline,
                      label: 'หน้าโปรไฟล์ของฉัน',
                      selected: activeAdminPage == -1,
                      onTap: () {
                        setState(() => _adminPage = -1);
                        Navigator.pop(context);
                      },
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                      child: Divider(height: 1, color: Color(0xFFEBE4D7)),
                    ),
                    for (final item in _adminMenuItems)
                      _adminDrawerTile(
                        icon: item.icon,
                        label: item.label,
                        selected: activeAdminPage == item.id,
                        onTap: () {
                          setState(() => _adminPage = item.id);
                          Navigator.pop(context);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
          body: body,
        );
      },
    );
  }

  Widget _adminDrawerTile({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? const Color(0xFFDDE7C7) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 21, color: AppColors.brown),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: AppColors.brown,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _foundationVerificationBanner(AppStore store) {
    final myFoundation = store.currentUserFoundation;
    final isVerifiedFoundation = myFoundation != null && myFoundation.approved;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isVerifiedFoundation
            ? const Color(0xFFDCF5E3)
            : const Color(0xFFFFF3C4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            isVerifiedFoundation
                ? Icons.verified_outlined
                : Icons.pending_actions_outlined,
            size: 20,
            color: isVerifiedFoundation
                ? const Color(0xFF1E7E34)
                : AppColors.brown,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isVerifiedFoundation
                  ? 'ยืนยันมูลนิธิแล้ว: ${myFoundation.name} (${myFoundation.licenseNo})'
                  : 'บัญชีมูลนิธิอยู่ระหว่างรอผู้ดูแลระบบ (Admin) ตรวจสอบและอนุมัติใบอนุญาต',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isVerifiedFoundation
                    ? const Color(0xFF1E7E34)
                    : AppColors.brown,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _roleSection(BuildContext context, AppStore store) {
    switch (store.role) {
      case UserRole.member:
        return [
          const FieldLabel('สัตว์เลี้ยงของฉัน'),
          for (final p in store.userPets)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _UserPetMockupCard(pet: p),
            ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              foregroundColor: AppColors.brown,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => openRegisterOrEditPetSheet(context, store: store),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('ลงทะเบียนสัตว์เลี้ยงใหม่'),
          ),
          const SizedBox(height: 10),
        ];
      case UserRole.foundation:
        final urgentSent = store.urgentFoundationCases();
        final openUrgent =
            urgentSent.where((s) => !s.isHelped).length;
        return [
          _MenuTile(
            icon: Icons.emergency_outlined,
            title: 'เคสเร่งด่วน (สีแดง) ที่ส่งให้มูลนิธิ',
            subtitle:
                'เคสสีแดงทั้งหมด ${urgentSent.length} เคส · รอช่วยเหลือ $openUrgent เคส',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const FoundationCasesScreen())),
          ),
          const SizedBox(height: 8),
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
        final urgentAdmin = store.urgentFoundationCases().length;
        return [
          _MenuTile(
            icon: Icons.emergency_outlined,
            title: 'ติดตามเคสเร่งด่วน (สีแดง) ถึงมูลนิธิ',
            subtitle:
                'เคสสีแดงส่งถึงมูลนิธิ $urgentAdmin เคส · เคสบนแผนที่ทั้งหมด ${store.strays.length} เคส',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const FoundationCasesScreen())),
          ),
        ];
    }
  }

  void _openSettingsSheet(BuildContext context, AppStore store) {
    final user = store.currentUser;
    if (user == null) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    'ตั้งค่าบัญชีและโปรไฟล์',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined,
                    color: AppColors.brown),
                title: const Text('เปลี่ยนรูปโปรไฟล์'),
                subtitle: const Text('ถ่ายรูปใหม่หรือเลือกจากคลังภาพ'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickProfilePhoto(context, store);
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.person_outline, color: AppColors.brown),
                title: const Text('แก้ไขข้อมูลส่วนตัว / เปลี่ยนชื่อ'),
                subtitle: const Text('ชื่อ-นามสกุล, เบอร์โทรศัพท์'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openEditProfileDialog(context, store);
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.email_outlined, color: AppColors.brown),
                title: const Text('เปลี่ยนอีเมล'),
                subtitle: Text(
                  user.email.isNotEmpty ? user.email : 'อัปเดตอีเมลของบัญชี',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _openChangeEmailSheet(context, store);
                },
              ),
              ListTile(
                leading: const Icon(Icons.switch_account_outlined,
                    color: AppColors.brown),
                title: const Text('เปลี่ยนบัญชีผู้ใช้'),
                subtitle: const Text('สลับบัญชี Google หรือเข้าสู่ระบบบัญชีอื่น'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openSwitchAccountDialog(context, store);
                },
              ),
              const Divider(height: 16),
              ListTile(
                leading: const Icon(Icons.logout, color: Color(0xFFD9534F)),
                title: const Text(
                  'ออกจากระบบ',
                  style: TextStyle(
                    color: Color(0xFFD9534F),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  await store.logout();
                  if (context.mounted) {
                    showSnack(context, 'ออกจากระบบเรียบร้อยแล้ว');
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickProfilePhoto(BuildContext context, AppStore store) async {
    final hasPhoto = (store.currentUser?.photoUrl ?? '').isNotEmpty;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('ถ่ายรูปโปรไฟล์ด้วยกล้อง'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('เลือกจากคลังภาพ'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: Color(0xFFD9534F)),
                title: const Text(
                  'ลบรูปโปรไฟล์',
                  style: TextStyle(color: Color(0xFFD9534F)),
                ),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;

    if (choice == 'remove') {
      final err = await store.removeProfilePhoto();
      if (context.mounted) {
        showSnack(context, err ?? 'ลบรูปโปรไฟล์เรียบร้อยแล้ว');
      }
      return;
    }

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 800,
        imageQuality: 85,
      );
      if (picked == null || !context.mounted) return;
      final bytes = await picked.readAsBytes();
      if (!context.mounted) return;
      showSnack(context, 'กำลังอัปโหลดรูปโปรไฟล์...');
      final err = await store.updateProfilePhoto(bytes);
      if (context.mounted) {
        showSnack(context, err ?? 'เปลี่ยนรูปโปรไฟล์เรียบร้อยแล้ว');
      }
    } catch (_) {
      if (context.mounted) {
        showSnack(context, 'ไม่สามารถเลือกรูปโปรไฟล์ได้ กรุณาลองใหม่');
      }
    }
  }

  void _openChangeEmailSheet(BuildContext context, AppStore store) {
    final user = store.currentUser;
    if (user == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ChangeEmailSheet(
        store: store,
        user: user,
        parentContext: context,
      ),
    );
  }

  void _openSwitchAccountDialog(BuildContext context, AppStore store) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _SwitchAccountSheet(
        store: store,
        parentContext: context,
      ),
    );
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
}

/// การ์ด "สัตว์เลี้ยงของฉัน" ตรงตาม Mockup สไลด์หน้า 15 พร้อมปุ่ม "ดูบัตรสัตว์เลี้ยง"
class _UserPetMockupCard extends StatelessWidget {
  const _UserPetMockupCard({required this.pet});
  final UserPet pet;

  @override
  Widget build(BuildContext context) {
    final photoCount = pet.allImages.isNotEmpty
        ? pet.allImages.length
        : pet.allImageUrls.length;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: photoCount > 0
                    ? () => showFullScreenGallery(
                          context,
                          bytesList: pet.allImages,
                          imageUrls: pet.allImageUrls,
                          title: pet.name,
                          subtitle:
                              'Animal ID: ${pet.petCode} · ${pet.typeLabel} (${pet.breed})',
                          badges: [
                            if (pet.sex.isNotEmpty) 'เพศ${pet.sex}',
                            if (pet.coatColor.isNotEmpty) 'สี${pet.coatColor}',
                            if (pet.bodySize.isNotEmpty) 'ขนาด${pet.bodySize}',
                          ],
                          description: [
                            if (pet.distinctiveMark.isNotEmpty)
                              'ตำหนิ: ${pet.distinctiveMark}',
                            'ไมโครชิป: ${pet.microchipNo}',
                          ].join(' · '),
                        )
                    : null,
                child: Stack(
                  children: [
                    PhotoBox(
                      bytes: pet.primaryImage,
                      imageUrl: pet.primaryImageUrl,
                      width: 58,
                      height: 58,
                      radius: 12,
                    ),
                    if (photoCount > 1)
                      Positioned(
                        right: 3,
                        bottom: 3,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$photoCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Animal ID: ${pet.petCode}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      pet.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brown,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'แก้ไขคุณลักษณะ (คงรหัสเดิม)',
                icon: const Icon(Icons.edit_outlined,
                    size: 19, color: AppColors.muted),
                onPressed: () => openRegisterOrEditPetSheet(
                  context,
                  store: AppStore.instance,
                  existing: pet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _kv('ชนิด', '${pet.typeLabel} (${pet.breed})'),
          _kv('สี', pet.coatColor.isEmpty ? 'ไม่ระบุ' : pet.coatColor),
          _kv('เลขไมโครชิป', pet.microchipNo),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(42),
              backgroundColor: const Color(0xFF7EC8D9),
              foregroundColor: AppColors.brown,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => PetIdCardScreen(petId: pet.id)),
            ),
            child: const Text('ดูบัตรสัตว์เลี้ยง',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            Text(k,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            const Spacer(),
            Text(v,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brown)),
          ],
        ),
      );
}

/// การ์ด "มูลนิธิช่วยเหลือสัตว์จรจัด" ตรงตาม Mockup สไลด์หน้า 15 + ความพร้อม + แชท
class _FoundationProfileCard extends StatelessWidget {
  const _FoundationProfileCard({required this.match});
  final KnnFoundationMatch match;

  void _showFoundationDetail(BuildContext context) {
    final f = match.foundation;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    radius: 22,
                    backgroundColor: Color(0xFFE2EAC7),
                    child: Icon(Icons.home_work_outlined,
                        color: AppColors.brown),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(f.name,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w700)),
                        const Row(
                          children: [
                            Icon(Icons.verified,
                                size: 14, color: Color(0xFF34A853)),
                            SizedBox(width: 4),
                            Text('ผ่านการตรวจสอบแล้ว',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF34A853),
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  TagChip('ใกล้สุดอันดับ #${match.rank}',
                      color: const Color(0xFFE8F0FE)),
                  TagChip('ห่าง ${formatDistance(match.distanceMeters)}',
                      color: AppColors.yellow),
                  TagChip(
                    f.readinessLabel,
                    color: f.isReady
                        ? const Color(0xFFDCF5E3)
                        : const Color(0xFFFFE4C4),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('ที่อยู่: ${f.address}'),
              Text('เลขที่ใบอนุญาต: ${f.licenseNo}'),
              Text('อีเมล: ${f.email}'),
              if (f.phone.isNotEmpty) Text('เบอร์ติดต่อ: ${f.phone}'),
              Text(
                  'ความจุพื้นที่พักพิง: ดูแลอยู่ ${f.currentAnimals} / ${f.maxCapacity} ตัว'),
              if (f.resourceNote.isNotEmpty)
                Text('ความพร้อม/ทรัพยากร: ${f.resourceNote}'),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        foregroundColor: AppColors.brown,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        openChatWithFoundation(context, f);
                      },
                      icon: const Icon(Icons.chat_bubble_outline, size: 17),
                      label: const Text('แชท'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        foregroundColor: const Color(0xFF1E7E34),
                        side: const BorderSide(color: Color(0xFFB7E1C1)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => PhoneLauncher.call(
                        ctx,
                        f.phone,
                        contactName: f.name,
                      ),
                      icon: const Icon(Icons.call_outlined, size: 17),
                      label: const Text('โทร'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        backgroundColor: const Color(0xFFBED37F),
                        foregroundColor: AppColors.brown,
                      ),
                      onPressed: () => MapLauncher.showNavigationSheet(
                        ctx,
                        title: f.name,
                        location: f.location,
                      ),
                      icon: const Icon(Icons.directions_outlined, size: 17),
                      label: const Text('นำทาง'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = match.foundation;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.beige,
                  borderRadius: BorderRadius.circular(12),
                ),
                child:
                    const Icon(Icons.home_work_outlined, color: AppColors.brown),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                    const Row(
                      children: [
                        Icon(Icons.check_circle_outline,
                            size: 13, color: Color(0xFF34A853)),
                        SizedBox(width: 4),
                        Text('ผ่านการตรวจสอบแล้ว',
                            style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF34A853),
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatDistance(match.distanceMeters),
                    style: const TextStyle(
                        color: AppColors.berry,
                        fontWeight: FontWeight.w700,
                        fontSize: 13),
                  ),
                  Text('อันดับ #${match.rank}',
                      style: const TextStyle(
                          fontSize: 10.5, color: AppColors.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          _infoLine(Icons.location_on_outlined, f.address),
          _infoLine(Icons.description_outlined, 'เลขที่ใบอนุญาต: ${f.licenseNo}'),
          _infoLine(Icons.email_outlined, f.email),
          if (f.phone.isNotEmpty) _infoLine(Icons.phone_outlined, f.phone),
          _infoLine(Icons.health_and_safety_outlined, f.readinessLabel),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(40),
                    backgroundColor: const Color(0xFFBED37F),
                    foregroundColor: AppColors.brown,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _showFoundationDetail(context),
                  child: const Text('ดูข้อมูลมูลนิธิ',
                      style:
                          TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'แชทกับมูลนิธิ',
                onPressed: () => openChatWithFoundation(context, f),
                icon: const Icon(Icons.chat_bubble_outline, size: 19),
              ),
              const SizedBox(width: 6),
              IconButton.outlined(
                tooltip: f.phone.isNotEmpty
                    ? 'โทรหา ${f.name} (${f.phone})'
                    : 'โทรหามูลนิธิ',
                onPressed: () => PhoneLauncher.call(
                  context,
                  f.phone,
                  contactName: f.name,
                ),
                icon: const Icon(Icons.call_outlined, size: 19),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoLine(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(
          children: [
            Icon(icon, size: 14, color: AppColors.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
          ],
        ),
      );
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
    if (photoUrl.startsWith('data:image')) {
      final decoded = decodeDataUri(photoUrl);
      if (decoded != null) {
        return ClipOval(
          child: Image.memory(
            decoded,
            width: 56,
            height: 56,
            fit: BoxFit.cover,
          ),
        );
      }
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

class _ChangeEmailSheet extends StatefulWidget {
  const _ChangeEmailSheet({
    required this.store,
    required this.user,
    required this.parentContext,
  });

  final AppStore store;
  final AppUser user;
  final BuildContext parentContext;

  @override
  State<_ChangeEmailSheet> createState() => _ChangeEmailSheetState();
}

class _ChangeEmailSheetState extends State<_ChangeEmailSheet> {
  late final _emailCtrl = TextEditingController(text: widget.user.email);
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _saving = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final err = await widget.store.changeEmail(
      newEmail: _emailCtrl.text.trim(),
      currentPassword: _passCtrl.text,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      if (widget.parentContext.mounted) showSnack(widget.parentContext, err);
      return;
    }
    Navigator.pop(context);
    if (widget.parentContext.mounted) {
      showSnack(
        widget.parentContext,
        'ส่งลิงก์ยืนยันไปยังอีเมลใหม่แล้ว กรุณาตรวจสอบกล่องข้อความเพื่อยืนยัน',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isGoogle = widget.user.authProvider == 'google';
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('เปลี่ยนอีเมล',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (isGoogle)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F2FD),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'บัญชีนี้เข้าสู่ระบบด้วย Google จึงใช้อีเมลตามบัญชี Google ของคุณโดยตรง หากต้องการใช้อีเมลอื่นให้เลือก "เปลี่ยนบัญชีผู้ใช้" ในเมนูตั้งค่า',
                    style: TextStyle(fontSize: 13, color: AppColors.brown),
                  ),
                )
              else ...[
                const FieldLabel('อีเมลใหม่ *'),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration:
                      const InputDecoration(hintText: 'example@email.com'),
                ),
                const FieldLabel('รหัสผ่านปัจจุบัน (เพื่อยืนยันตัวตน)'),
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    hintText: 'กรอกรหัสผ่านปัจจุบัน',
                    suffixIcon: IconButton(
                      icon: Icon(_obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : const Text('ส่งลิงก์ยืนยันเปลี่ยนอีเมล'),
                ),
              ],
            ],
          ),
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

class _SwitchAccountSheet extends StatefulWidget {
  const _SwitchAccountSheet({
    required this.store,
    required this.parentContext,
  });

  final AppStore store;
  final BuildContext parentContext;

  @override
  State<_SwitchAccountSheet> createState() => _SwitchAccountSheetState();
}

class _SwitchAccountSheetState extends State<_SwitchAccountSheet> {
  String? _switchingEmail;

  Future<void> _switchTo(SavedAccount account) async {
    final activeEmail =
        widget.store.currentUser?.email.trim().toLowerCase() ?? '';
    if (activeEmail == account.email.trim().toLowerCase()) {
      Navigator.pop(context);
      return;
    }

    setState(() => _switchingEmail = account.email);
    final res = await widget.store.switchToSavedAccount(account);
    if (!mounted) return;
    setState(() => _switchingEmail = null);

    if (res.needsPassword) {
      await _promptPasswordForAccount(account, initialError: res.error);
      return;
    }

    if (res.error != null) {
      if (widget.parentContext.mounted) {
        showSnack(widget.parentContext, res.error!);
      }
      return;
    }

    Navigator.pop(context);
    if (!res.redirected && widget.parentContext.mounted) {
      showSnack(
        widget.parentContext,
        'สลับไปยังบัญชี ${account.name} (${account.role.label}) แล้ว',
      );
    }
  }

  Future<void> _promptPasswordForAccount(
    SavedAccount account, {
    String? initialError,
  }) async {
    final passCtrl = TextEditingController();
    var obscure = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.cream,
          title: Text('เข้าสู่ระบบ ${account.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                account.email,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              if (initialError != null) ...[
                const SizedBox(height: 6),
                Text(
                  initialError,
                  style: const TextStyle(
                      fontSize: 12, color: Color(0xFFD9534F)),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: passCtrl,
                obscureText: obscure,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'รหัสผ่าน (กรอกครั้งเดียว ระบบจะจำไว้ให้)',
                  suffixIcon: IconButton(
                    icon: Icon(obscure
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined),
                    onPressed: () => setDialogState(() => obscure = !obscure),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 42)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('เข้าสู่ระบบ'),
            ),
          ],
        ),
      ),
    );
    final pass = passCtrl.text;
    passCtrl.dispose();
    if (confirmed != true || pass.isEmpty || !mounted) return;

    setState(() => _switchingEmail = account.email);
    final err = await widget.store.login(account.email, pass);
    if (!mounted) return;
    setState(() => _switchingEmail = null);
    if (err != null) {
      if (widget.parentContext.mounted) showSnack(widget.parentContext, err);
      return;
    }
    Navigator.pop(context);
    if (widget.parentContext.mounted) {
      showSnack(
        widget.parentContext,
        'สลับไปยังบัญชี ${account.name} แล้ว (จำบัญชีไว้สำหรับครั้งถัดไป)',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final activeEmail =
            store.currentUser?.email.trim().toLowerCase() ?? '';
        final accounts = store.savedAccounts;

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.82,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'เปลี่ยนบัญชีผู้ใช้',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    child: Text(
                      'แตะบัญชีที่เคยเข้าสู่ระบบไว้เพื่อสลับใช้งานได้ทันทีโดยไม่ต้องกรอกใหม่',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (accounts.isNotEmpty) ...[
                    for (final acc in accounts) ...[
                      () {
                        final isCurrent =
                            acc.email.trim().toLowerCase() == activeEmail;
                        final isLoading = _switchingEmail == acc.email;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            onTap: _switchingEmail != null
                                ? null
                                : () => _switchTo(acc),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: switch (acc.role) {
                                    UserRole.admin => AppColors.pink,
                                    UserRole.foundation => AppColors.yellow,
                                    UserRole.member => const Color(0xFFD6E8ED),
                                  },
                                  backgroundImage: acc.photoUrl.isNotEmpty
                                      ? NetworkImage(acc.photoUrl)
                                      : null,
                                  child: acc.photoUrl.isEmpty
                                      ? Icon(
                                          acc.isGoogle
                                              ? Icons.g_mobiledata
                                              : Icons.person,
                                          color: AppColors.brown,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              acc.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          TagChip(
                                            acc.role.label,
                                            color: switch (acc.role) {
                                              UserRole.admin => AppColors.pink,
                                              UserRole.foundation =>
                                                AppColors.yellow,
                                              UserRole.member =>
                                                const Color(0xFFE8F0FE),
                                            },
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        acc.email,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isLoading)
                                  const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                else if (isCurrent)
                                  const TagChip(
                                    'ใช้งานอยู่',
                                    color: Color(0xFFDCF5E3),
                                  )
                                else
                                  IconButton(
                                    tooltip: 'ลบบัญชีนี้ออกจากรายการจำไว้',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.close,
                                        size: 18, color: AppColors.muted),
                                    onPressed: () =>
                                        store.removeSavedAccount(acc.email),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }(),
                    ],
                    const Divider(height: 16),
                  ],
                  ListTile(
                    leading: const Icon(Icons.g_mobiledata,
                        size: 28, color: Color(0xFF4285F4)),
                    title: const Text('เพิ่ม / สลับบัญชี Google อื่น'),
                    subtitle: const Text('เลือกบัญชี Google ใหม่ได้ทันที'),
                    onTap: _switchingEmail != null
                        ? null
                        : () async {
                            Navigator.pop(context);
                            final res = await store.switchGoogleAccount();
                            if (!widget.parentContext.mounted) return;
                            if (res.error != null) {
                              showSnack(widget.parentContext, res.error!);
                            } else if (!res.redirected) {
                              showSnack(widget.parentContext,
                                  'สลับบัญชี Google เรียบร้อยแล้ว');
                            }
                          },
                  ),
                  ListTile(
                    leading: const Icon(Icons.person_add_alt_1_outlined,
                        color: AppColors.brown),
                    title: const Text('เข้าสู่ระบบด้วยบัญชีอื่น (อีเมล/รหัสผ่าน)'),
                    subtitle: const Text('ออกจากบัญชีนี้เพื่อล็อกอินบัญชีใหม่'),
                    onTap: _switchingEmail != null
                        ? null
                        : () async {
                            Navigator.pop(context);
                            await store.logout();
                            if (widget.parentContext.mounted) {
                              showSnack(widget.parentContext,
                                  'พร้อมเข้าสู่ระบบด้วยบัญชีใหม่แล้ว');
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
