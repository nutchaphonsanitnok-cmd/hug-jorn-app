import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';

/// หน้าแสดงรายละเอียดสัตว์หาย (รองรับหลายรูป, โทรออก, แชร์คัดลอกข้อความ, และนำทาง)
class LostPetDetailScreen extends StatefulWidget {
  const LostPetDetailScreen({super.key, required this.pet});
  final LostPet pet;

  @override
  State<LostPetDetailScreen> createState() => _LostPetDetailScreenState();
}

class _LostPetDetailScreenState extends State<LostPetDetailScreen> {
  int _photoIndex = 0;

  LostPet get pet => widget.pet;

  String _formatAge(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty || clean == 'ไม่ระบุ') return 'ไม่ระบุ';
    if (clean.contains('ปี') ||
        clean.contains('เดือน') ||
        clean.contains('สัปดาห์') ||
        clean.contains('วัน')) {
      return clean;
    }
    return '$clean ปี';
  }

  Future<void> _callOwner(BuildContext context) async {
    final cleanPhone = pet.contact.replaceAll(RegExp(r'\D'), '');
    final uri = Uri.parse('tel:$cleanPhone');

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        if (context.mounted) {
          showSnack(context, 'เปิดแอปโทรศัพท์ไม่สำเร็จ: โทร ${pet.contact}');
        }
      }
    } catch (_) {
      if (context.mounted) {
        showSnack(context, 'โทรหาเจ้าของเบอร์: ${pet.contact}');
      }
    }
  }

  Future<void> _shareAnnouncement(BuildContext context) async {
    final text = '🐾 ประกาศตามหาสัตว์หาย (HUG JORN)\n'
        'ชื่อ: ${pet.name} (${pet.type.label} / ${pet.breed})\n'
        'อายุ: ${_formatAge(pet.age)} | โรคประจำตัว: ${pet.disease}\n'
        'หายเมื่อ: ${thaiDate(pet.lostAt)}\n'
        'สถานที่พบล่าสุด: ${pet.lastSeenPlace}\n'
        'ติดต่อเจ้าของ: ${pet.contact}';
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      showSnack(context, 'คัดลอกข้อความประกาศตามหา "${pet.name}" แล้ว พร้อมส่งต่อ!');
    }
  }

  void _goToReportFound(BuildContext context) {
    Navigator.pop(context);
    AppStore.instance.setTab(2);
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final current =
            store.lostPets.where((p) => p.id == pet.id).firstOrNull ?? pet;
        final me = store.currentUser;
        final canUpdateStatus = me != null &&
            (me.role == UserRole.admin || me.id == current.ownerUid);
        final canChatOwner = me != null &&
            current.ownerUid.isNotEmpty &&
            me.id != current.ownerUid;

        final bytePhotos = current.allImages;
        final urlPhotos = current.allImageUrls;
        final photoCount =
            bytePhotos.isNotEmpty ? bytePhotos.length : urlPhotos.length;

        return _buildScaffold(
          context,
          current: current,
          bytePhotos: bytePhotos,
          urlPhotos: urlPhotos,
          photoCount: photoCount,
          canUpdateStatus: canUpdateStatus,
          canChatOwner: canChatOwner,
        );
      },
    );
  }

  Widget _buildScaffold(
    BuildContext context, {
    required LostPet current,
    required List<Uint8List> bytePhotos,
    required List<String> urlPhotos,
    required int photoCount,
    required bool canUpdateStatus,
    required bool canChatOwner,
  }) {

    return Scaffold(
      backgroundColor: const Color(0xFFFCFAF6),
      extendBody: true,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: PillNavBar(
          items: const [
            NavItem(Icons.map_outlined, 'แผนที่', AppColors.green),
            NavItem(Icons.search, 'ตามหา', AppColors.yellow),
            NavItem(Icons.add_box_outlined, 'แจ้งพบสัตว์', AppColors.green),
            NavItem(Icons.favorite_border, 'หาบ้าน', AppColors.pink),
            NavItem(Icons.account_circle_outlined, 'โปรไฟล์', Color(0xFF8DC9D9)),
          ],
          index: 1,
          onTap: (i) {
            Navigator.of(context).maybePop();
            AppStore.instance.setTab(i);
          },
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Bar
              Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_back,
                        color: AppColors.brown, size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      'ตามหาสัตว์หาย',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.brown,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'คัดลอกข้อความเพื่อแชร์ประกาศ',
                    icon: const Icon(Icons.share_outlined,
                        color: AppColors.brown, size: 22),
                    onPressed: () => _shareAnnouncement(context),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(left: 44, bottom: 16),
                child: Text(
                  'ช่วยกันตามหาน้องให้กลับบ้านอย่างปลอดภัย',
                  style: TextStyle(fontSize: 13, color: Color(0xFF8A7B6C)),
                ),
              ),

              // Main Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFEBE5D8)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Photo Box (รองรับสไลด์หลายรูป)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        width: double.infinity,
                        height: 220,
                        child: photoCount > 0
                            ? Stack(
                                children: [
                                  PageView.builder(
                                    itemCount: photoCount,
                                    onPageChanged: (i) =>
                                        setState(() => _photoIndex = i),
                                    itemBuilder: (_, i) => PhotoBox(
                                      bytes: i < bytePhotos.length
                                          ? bytePhotos[i]
                                          : null,
                                      imageUrl: bytePhotos.isEmpty &&
                                              i < urlPhotos.length
                                          ? urlPhotos[i]
                                          : null,
                                      width: double.infinity,
                                      height: 220,
                                      radius: 0,
                                    ),
                                  ),
                                  if (photoCount > 1)
                                    Positioned(
                                      right: 10,
                                      bottom: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.black54,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          '${_photoIndex + 1}/$photoCount',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              )
                            : Container(
                                color: const Color(0xFFE9E1D3),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.photo_outlined,
                                      size: 48,
                                      color: AppColors.muted
                                          .withValues(alpha: 0.5),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'รูปภาพสัตว์',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: AppColors.muted
                                            .withValues(alpha: 0.8),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Name + Status Tag
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pet.name,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.brown,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: current.isFound
                                ? const Color(0xFFDCF5E3)
                                : const Color(0xFFF3D0DC),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            current.statusLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: current.isFound
                                  ? const Color(0xFF1E7E34)
                                  : const Color(0xFF8E4A66),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (current.animalId.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      TagChip('Animal ID: ${current.animalId}',
                          color: const Color(0xFFD6E8ED)),
                    ],
                    const SizedBox(height: 16),

                    // Details
                    _infoRow(
                      icon: Icons.category_outlined,
                      label: 'ประเภท',
                      value: current.type.label,
                    ),
                    const SizedBox(height: 12),
                    _infoRow(
                      icon: Icons.pets_outlined,
                      label: 'พันธุ์',
                      value: current.breed,
                    ),
                    if (current.sex.isNotEmpty && current.sex != 'ไม่ระบุ') ...[
                      const SizedBox(height: 12),
                      _infoRow(
                        icon: Icons.wc_outlined,
                        label: 'เพศ',
                        value: current.sex,
                      ),
                    ],
                    if (current.bodySize.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _infoRow(
                        icon: Icons.straighten_outlined,
                        label: 'ขนาดลำตัว',
                        value: current.bodySize,
                      ),
                    ],
                    if (current.coatColor.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _infoRow(
                        icon: Icons.palette_outlined,
                        label: 'สีขน',
                        value: current.coatColor +
                            (current.pattern.isNotEmpty
                                ? ' (${current.pattern})'
                                : ''),
                      ),
                    ],
                    if (current.furLength.isNotEmpty ||
                        current.earType.isNotEmpty ||
                        current.tailType.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _infoRow(
                        icon: Icons.auto_awesome_outlined,
                        label: 'ลักษณะเพิ่มเติม',
                        value: [
                          if (current.furLength.isNotEmpty) current.furLength,
                          if (current.earType.isNotEmpty) current.earType,
                          if (current.tailType.isNotEmpty) current.tailType,
                        ].join(' · '),
                      ),
                    ],
                    if (current.distinctiveMark.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _infoRow(
                        icon: Icons.fingerprint_outlined,
                        label: 'ตำหนิเฉพาะตัว',
                        value: current.distinctiveMark,
                      ),
                    ],
                    const SizedBox(height: 12),
                    _infoRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'อายุ',
                      value: _formatAge(pet.age),
                    ),
                    const SizedBox(height: 12),
                    _infoRow(
                      icon: Icons.favorite_border,
                      label: 'โรคประจำตัว',
                      value: pet.disease,
                    ),
                    const SizedBox(height: 12),
                    _infoRow(
                      icon: Icons.event_outlined,
                      label: 'วันที่หาย',
                      value: thaiDate(pet.lostAt),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(color: Color(0xFFF0EBE1), height: 1),
                    ),

                    // Location + ปุ่มนำทาง
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 20, color: Color(0xFF8A7B6C)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('สถานที่ที่พบล่าสุด',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF8A7B6C),
                                      fontWeight: FontWeight.w500)),
                              const SizedBox(height: 4),
                              Text(
                                pet.lastSeenPlace,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.brown),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => MapLauncher.showNavigationSheet(
                            context,
                            title: pet.lastSeenPlace,
                            query: pet.lastSeenPlace,
                          ),
                          icon: const Icon(Icons.directions_outlined, size: 18),
                          label: const Text('นำทาง'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Contact
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.phone_outlined,
                            size: 20, color: Color(0xFF8A7B6C)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('เบอร์โทรติดต่อ',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF8A7B6C),
                                      fontWeight: FontWeight.w500)),
                              const SizedBox(height: 4),
                              Text(
                                pet.contact,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.brown),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Button 1: ติดต่อเจ้าของ (โทร)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: const Color(0xFFDF97AC),
                  foregroundColor: AppColors.brown,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () => _callOwner(context),
                icon: const Icon(Icons.phone_outlined, size: 20),
                label: const Text(
                  'โทรติดต่อเจ้าของ',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),

              if (canChatOwner) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: const Color(0xFF8DC9D9),
                    foregroundColor: AppColors.brown,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () => openChatWithUser(
                    context,
                    peerUid: current.ownerUid,
                    peerName: current.ownerName.isNotEmpty
                        ? current.ownerName
                        : 'เจ้าของน้อง${current.name}',
                    subtitle: 'ประกาศสัตว์หาย: ${current.name}',
                  ),
                  icon: const Icon(Icons.chat_bubble_outline, size: 20),
                  label: const Text(
                    'แชทส่งข้อความหาเจ้าของ',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // Button 2: แจ้งพบสัตว์
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: const Color(0xFFBED37F),
                  foregroundColor: AppColors.brown,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () => _goToReportFound(context),
                icon: const Icon(Icons.location_on_outlined, size: 20),
                label: const Text(
                  'แจ้งพบสัตว์',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),

              if (canUpdateStatus) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: current.isFound
                        ? AppColors.brown
                        : const Color(0xFF1E7E34),
                    side: BorderSide(
                      color: current.isFound
                          ? AppColors.border
                          : const Color(0xFF34A853),
                    ),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () async {
                    final next = current.isFound ? 'searching' : 'found';
                    final err = await AppStore.instance
                        .updateLostPetStatus(current.id, next);
                    if (context.mounted) {
                      showSnack(
                        context,
                        err ??
                            (next == 'found'
                                ? 'ปิดเคสประกาศเป็น "พบตัวแล้ว" เรียบร้อย 🎉'
                                : 'เปิดสถานะ "กำลังตามหา" อีกครั้ง'),
                      );
                    }
                  },
                  icon: Icon(current.isFound
                      ? Icons.refresh
                      : Icons.check_circle_outline),
                  label: Text(
                    current.isFound
                        ? 'เปลี่ยนกลับเป็น "กำลังตามหา"'
                        : 'พบตัวแล้ว (ปิดเคสประกาศ)',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF8A7B6C)),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF8A7B6C)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.brown,
            ),
          ),
        ),
      ],
    );
  }
}
