import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// หน้าแสดงรายละเอียดสัตว์หายตามม็อกอัพ 100%
class LostPetDetailScreen extends StatelessWidget {
  const LostPetDetailScreen({super.key, required this.pet});
  final LostPet pet;

  Future<void> _callOwner(BuildContext context) async {
    // ดึงเฉพาะตัวเลขเบอร์โทรศัพท์
    final cleanPhone = pet.contact.replaceAll(RegExp(r'\D'), '');
    final uri = Uri.parse('tel:$cleanPhone');

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        // กรณีเปิดบนเบราว์เซอร์หรือเครื่องที่ไม่มีแอพโทร
        if (context.mounted) {
          showSnack(context, 'เปิดแอพโทรศัพท์ไม่สำเร็จ: โทร ${pet.contact}');
        }
      }
    } catch (_) {
      if (context.mounted) {
        showSnack(context, 'โทรหาเจ้าของเบอร์: ${pet.contact}');
      }
    }
  }

  void _goToReportFound(BuildContext context) {
    // ปิดหน้านี้แล้วสลับไปที่แท็บ "แจ้งพบสัตว์" (Tab index 2)
    Navigator.pop(context);
    AppStore.instance.setTab(2);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFAF6),
      extendBody: true,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: PillNavBar(
          items: const [
            NavItem(Icons.map_outlined, 'แผนที่', AppColors.green),
            NavItem(Icons.search, 'ตามหา', Color(0xFF8DC9D9)),
            NavItem(Icons.add_box_outlined, 'แจ้งพบสัตว์', AppColors.green),
            NavItem(Icons.favorite_border, 'หาบ้าน', AppColors.pink),
            NavItem(Icons.account_circle_outlined, 'โปรไฟล์', AppColors.yellow),
          ],
          index: 1, // ไฮไลต์แท็บตามหาตามม็อกอัพ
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
              // Top Bar: Back button, Title, Share icon
              Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_back,
                        color: AppColors.brown, size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'ตามหาสัตว์หาย',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.brown,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.share_outlined,
                        color: AppColors.brown, size: 22),
                    onPressed: () {
                      showSnack(context, 'แชร์ประกาศตามหา ${pet.name} แล้ว');
                    },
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

              // Main Card: ข้อมูลสัตว์หาย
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
                    // Photo Box
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: double.infinity,
                        height: 220,
                        color: const Color(0xFFE9E1D3),
                        child: pet.image != null
                            ? Image.memory(pet.image!, fit: BoxFit.cover)
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.photo_outlined,
                                    size: 48,
                                    color:
                                        AppColors.muted.withValues(alpha: 0.5),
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
                            color: const Color(0xFFF3D0DC), // ชมพูอ่อน
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'กำลังตามหา',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF8E4A66), // ม่วงแดง
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Details
                    _infoRow(
                      icon: Icons.pets_outlined,
                      label: 'พันธุ์',
                      value: pet.breed,
                    ),
                    const SizedBox(height: 12),
                    _infoRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'อายุ',
                      value: '${pet.age} ปี',
                    ),
                    const SizedBox(height: 12),
                    _infoRow(
                      icon: Icons.favorite_border,
                      label: 'โรคประจำตัว',
                      value: pet.disease,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(color: Color(0xFFF0EBE1), height: 1),
                    ),

                    // Location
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

              // Button 1: ติดต่อเจ้าของ (เปิดแอพโทรศัพท์)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: const Color(0xFFDF97AC), // ชมพูนมตามม็อกอัพ
                  foregroundColor: AppColors.brown,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () => _callOwner(context),
                icon: const Icon(Icons.phone_outlined, size: 20),
                label: const Text(
                  'ติดต่อเจ้าของ',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),

              const SizedBox(height: 12),

              // Button 2: แจ้งพบสัตว์ (สลับไปที่แท็บแจ้งพบสัตว์)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: const Color(0xFFBED37F), // เขียวมะกอกตามม็อกอัพ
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
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.brown,
          ),
        ),
      ],
    );
  }
}
