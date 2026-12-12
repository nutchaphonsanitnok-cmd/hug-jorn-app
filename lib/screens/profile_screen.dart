import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../utils/haversine.dart';
import '../widgets/common.dart';
import 'add_lost_pet_screen.dart';
import 'admin_portal_screen.dart';
import 'adoption_form_screen.dart';
import 'adoption_requests_screen.dart';
import 'chat_screen.dart';
import 'foundation_admin_screen.dart';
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
  int _knnK = 3; // ค่าเริ่มต้น K=3 ตามอัลกอริทึม KNN (บทที่ 2.2)

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final knnFoundations = store.knnFoundationsNear(
            store.userLocation,
            k: _knnK == 0 ? 100 : _knnK,
            prioritizeReady: false,
          );

          return ListView(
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
                    IconButton(
                      tooltip: 'แก้ไขข้อมูลโปรไฟล์',
                      icon: const Icon(Icons.edit_outlined,
                          size: 20, color: AppColors.muted),
                      onPressed: () => _openEditProfileDialog(context, store),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // กล่องข้อความ / แชทสื่อสารระหว่างผู้ใช้–มูลนิธิ (สไลด์บทที่ 1)
              _MenuTile(
                icon: Icons.chat_bubble_outline,
                title: 'กล่องข้อความ / แชทประสานงาน',
                subtitle: store.chatRooms.isEmpty
                    ? 'สื่อสารกับมูลนิธิหรือเจ้าของประกาศสัตว์หายแบบเรียลไทม์'
                    : 'มีห้องสนทนา ${store.chatRooms.length} ห้อง · ล่าสุด: ${store.chatRooms.first.title}',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ChatListScreen()),
                ),
              ),
              const SizedBox(height: 12),

              ..._roleSection(context, store),

              // มูลนิธิช่วยเหลือสัตว์จรจัด (Mockup หน้า 15 + KNN หน้า 4 + ความพร้อม หน้า 5)
              Row(
                children: [
                  const Expanded(
                    child: FieldLabel('มูลนิธิช่วยเหลือสัตว์จรจัด (KNN)'),
                  ),
                  DropdownButton<int>(
                    value: _knnK,
                    underline: const SizedBox.shrink(),
                    style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.brown,
                        fontWeight: FontWeight.w600),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('ใกล้สุด K=1')),
                      DropdownMenuItem(value: 3, child: Text('ใกล้สุด K=3')),
                      DropdownMenuItem(value: 5, child: Text('ใกล้สุด K=5')),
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
                      'พิกัดอ้างอิง: พื้นที่ ม.รามคำแหง หัวหมาก (จัดลำดับด้วย Haversine + KNN)',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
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

              const SizedBox(height: 18),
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
        final urgentSent = store.urgentFoundationCases();
        final openUrgent =
            urgentSent.where((s) => s.caseStatus != 'helped').length;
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
            icon: Icons.admin_panel_settings_outlined,
            title: 'เปิดหน้า Admin Portal (ระบบจัดการข้อมูล)',
            subtitle:
                'จัดการข้อมูลมูลนิธิ, ความพร้อม/ความจุ, ข้อมูลสัตว์ และผู้ใช้งาน',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AdminPortalScreen())),
          ),
          const SizedBox(height: 8),
          _MenuTile(
            icon: Icons.emergency_outlined,
            title: 'ติดตามเคสเร่งด่วน (สีแดง) ถึงมูลนิธิ',
            subtitle:
                'เคสสีแดงส่งถึงมูลนิธิ $urgentAdmin เคส · เคสบนแผนที่ทั้งหมด ${store.strays.length} เคส',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const FoundationCasesScreen())),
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
                              'Animal ID: ${pet.petCode} · ${pet.type.label} (${pet.breed})',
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
          _kv('ชนิด', '${pet.type.label} (${pet.breed})'),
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
                  TagChip('อันดับ #${match.rank} (KNN)',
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
                        foregroundColor: AppColors.brown,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        openChatWithFoundation(context, f);
                      },
                      icon: const Icon(Icons.chat_bubble_outline, size: 18),
                      label: const Text('แชทประสานงาน'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        backgroundColor: const Color(0xFFBED37F),
                        foregroundColor: AppColors.brown,
                      ),
                      onPressed: () => MapLauncher.showNavigationSheet(
                        ctx,
                        title: f.name,
                        location: f.location,
                      ),
                      icon: const Icon(Icons.directions_outlined, size: 18),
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
                  Text('#${match.rank} KNN',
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
