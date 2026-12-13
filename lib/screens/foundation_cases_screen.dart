import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/haversine.dart';
import '../widgets/common.dart';
import 'adoption_form_screen.dart';
import 'chat_screen.dart';
import 'map_screen.dart' show pinColor;

/// หน้าจัดการ "เคสสีแดง (บาดเจ็บ/เร่งด่วน) ที่ส่งให้มูลนิธิ" สำหรับเจ้าหน้าที่มูลนิธิและผู้ดูแลระบบ
/// รับเฉพาะเคสสีแดงที่ถูกส่งไปยังมูลนิธิใกล้จุดเกิดเหตุที่สุดโดยอัตโนมัติ
class FoundationCasesScreen extends StatefulWidget {
  const FoundationCasesScreen({super.key});

  @override
  State<FoundationCasesScreen> createState() => _FoundationCasesScreenState();
}

class _FoundationCasesScreenState extends State<FoundationCasesScreen> {
  final _store = AppStore.instance;
  int _tab = 0; // 0=รอช่วยเหลือ, 1=กำลังช่วยเหลือ, 2=ช่วยเหลือแล้ว, 3=เคสแดงทั้งหมด
  bool _isGrid = false; // false = List, true = รูปใหญ่

  Future<void> _updateStatusWithNote(
    BuildContext context,
    StrayReport report,
    String targetStatus,
    String dialogTitle,
    String hintText,
  ) async {
    final noteCtrl = TextEditingController(text: report.caseNote);
    var selectedAnimalStatus =
        targetStatus == 'helped' ? StrayStatus.normal : report.status;
    var postRescueChoice = report.careOutcome.isNotEmpty
        ? report.careOutcome
        : 'at_foundation';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.cream,
          title: Text(dialogTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                const Text(
                  'อัปเดตสถานะของสัตว์ปัจจุบัน *',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in StrayStatus.values)
                      ChoiceChip(
                        avatar: Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: pinColor(s),
                            shape: BoxShape.circle,
                          ),
                        ),
                        label: Text(s.shortLabel,
                            style: const TextStyle(fontSize: 12)),
                        selected: selectedAnimalStatus == s,
                        selectedColor: pinColor(s).withValues(alpha: 0.25),
                        onSelected: (_) =>
                            setDialogState(() => selectedAnimalStatus = s),
                      ),
                  ],
                ),
                if (targetStatus == 'helped') ...[
                  const SizedBox(height: 14),
                  const Text(
                    'การดูแลหลังช่วยเหลือ',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('อยู่ที่มูลนิธิ (ยังไม่ประกาศหาบ้าน)',
                            style: TextStyle(fontSize: 11.5)),
                        selected: postRescueChoice == 'at_foundation',
                        selectedColor: const Color(0xFFD6E8ED),
                        onSelected: (_) => setDialogState(
                            () => postRescueChoice = 'at_foundation'),
                      ),
                      ChoiceChip(
                        label: const Text('อยู่ที่มูลนิธิ + ประกาศหาบ้านเลย',
                            style: TextStyle(fontSize: 11.5)),
                        selected: postRescueChoice == 'list_now',
                        selectedColor: AppColors.pink,
                        onSelected: (_) =>
                            setDialogState(() => postRescueChoice = 'list_now'),
                      ),
                      ChoiceChip(
                        label: const Text('ดูแลในพื้นที่เดิม',
                            style: TextStyle(fontSize: 11.5)),
                        selected: postRescueChoice == 'on_site',
                        selectedColor: const Color(0xFFDCF5E3),
                        onSelected: (_) =>
                            setDialogState(() => postRescueChoice = 'on_site'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: 'บันทึกการเข้าช่วยเหลือ (ไม่บังคับ)',
                    hintText: hintText,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 42)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );
    final noteText = noteCtrl.text.trim();
    noteCtrl.dispose();

    if (confirmed != true || !context.mounted) return;

    final careOutcomeToSave = targetStatus == 'helped'
        ? (postRescueChoice == 'list_now' ? 'at_foundation' : postRescueChoice)
        : null;

    final err = await _store.updateStrayCaseStatus(
      report.id,
      targetStatus,
      caseNote: noteText,
      animalStatus: selectedAnimalStatus,
      careOutcome: careOutcomeToSave,
    );
    if (!context.mounted) return;
    if (err != null) {
      showSnack(context, err);
      return;
    }

    if (targetStatus == 'helped' && postRescueChoice == 'list_now') {
      final latest =
          _store.strays.where((s) => s.id == report.id).firstOrNull ?? report;
      showSnack(context, 'บันทึกว่าน้องอยู่ที่มูลนิธิแล้ว กำลังเปิดหน้าประกาศหาบ้าน...');
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AdoptionFormScreen(fromStrayReport: latest),
        ),
      );
      return;
    }

    showSnack(
      context,
      targetStatus == 'in_progress'
          ? 'รับเคสแล้ว · อัปเดตสถานะสัตว์เป็น "${selectedAnimalStatus.label}"'
          : 'ปิดเคสเรียบร้อย · สภาพสัตว์: ${selectedAnimalStatus.label}',
    );
  }

  Future<void> _openPostRescueSheet(
    BuildContext context,
    StrayReport report,
  ) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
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
                  'จัดการสถานะน้องหลังช่วยเหลือ',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  report.title,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.home_work_outlined,
                    color: Color(0xFF1A73E8)),
                title: const Text('อยู่ที่มูลนิธิ (ยังไม่ประกาศหาบ้าน)'),
                subtitle: const Text(
                    'บันทึกว่าน้องกลับมาดูแลที่มูลนิธิแล้ว รอพร้อมค่อยเปิดประกาศหาบ้าน'),
                onTap: () => Navigator.pop(ctx, 'at_foundation'),
              ),
              ListTile(
                leading: const Icon(Icons.favorite_outline,
                    color: AppColors.berry),
                title: const Text('อยู่ที่มูลนิธิ + เพิ่มเข้าประกาศหาบ้านเลย'),
                subtitle: const Text(
                    'ดึงรูปและรายละเอียดน้องไปสร้างประกาศในหน้า "หาบ้าน" ทันที'),
                onTap: () => Navigator.pop(ctx, 'list_now'),
              ),
              ListTile(
                leading: const Icon(Icons.park_outlined,
                    color: Color(0xFF1E7E34)),
                title: const Text('ดูแลในพื้นที่เดิม'),
                subtitle: const Text(
                    'รักษา/ดูแลในพื้นที่เดิมแล้ว ไม่ได้รับกลับมาที่มูลนิธิ'),
                onTap: () => Navigator.pop(ctx, 'on_site'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;

    if (choice == 'list_now') {
      await _store.updateStrayCareOutcome(
        report.id,
        careOutcome: 'at_foundation',
      );
      if (!context.mounted) return;
      final latest =
          _store.strays.where((s) => s.id == report.id).firstOrNull ?? report;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AdoptionFormScreen(fromStrayReport: latest),
        ),
      );
      return;
    }

    final err = await _store.updateStrayCareOutcome(
      report.id,
      careOutcome: choice,
    );
    if (!context.mounted) return;
    showSnack(
      context,
      err ??
          (choice == 'at_foundation'
              ? 'บันทึกแล้ว: น้องกลับมาอยู่ที่มูลนิธิ (ยังไม่ประกาศหาบ้าน)'
              : 'บันทึกแล้ว: ดูแลน้องในพื้นที่เดิม'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('เคสเร่งด่วน (สีแดง) ถึงมูลนิธิ'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: ViewModeTogglePill(
                isGrid: _isGrid,
                onChanged: (v) => setState(() => _isGrid = v),
              ),
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final urgentAssigned = _store.urgentFoundationCases();
          final allUrgent = _store.allUrgentCases();
          final openCount =
              urgentAssigned.where((s) => s.isOpenCase).length;
          final inProgressCount =
              urgentAssigned.where((s) => s.isInProgress).length;
          final helpedCount =
              urgentAssigned.where((s) => s.isHelped).length;

          final visible = switch (_tab) {
            0 => urgentAssigned.where((s) => s.isOpenCase).toList(),
            1 => urgentAssigned.where((s) => s.isInProgress).toList(),
            2 => urgentAssigned.where((s) => s.isHelped).toList(),
            _ => allUrgent,
          };

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
            children: [
              // แจ้งกติกาการส่งเคส (เฉพาะเคสแดง -> มูลนิธิใกล้ที่สุด)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEAEA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.emergency_outlined,
                        size: 16, color: Color(0xFFEA4335)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'แสดงเฉพาะเคสสีแดง (บาดเจ็บ/เร่งด่วน) ที่ระบบส่งไปยังมูลนิธิใกล้จุดเกิดเหตุที่สุด',
                        style: TextStyle(
                            fontSize: 11.5, color: Color(0xFFB3261E)),
                      ),
                    ),
                  ],
                ),
              ),

              // สรุปจำนวนเคสสีแดง
              Row(
                children: [
                  _MiniStat('รอช่วยเหลือ', openCount, const Color(0xFFFFEAEA)),
                  const SizedBox(width: 8),
                  _MiniStat('กำลังช่วย', inProgressCount,
                      const Color(0xFFFFF3C4)),
                  const SizedBox(width: 8),
                  _MiniStat('ช่วยแล้ว', helpedCount, const Color(0xFFDCF5E3)),
                  const SizedBox(width: 8),
                  _MiniStat(
                      'เคสแดงรวม', allUrgent.length, const Color(0xFFE8F0FE)),
                ],
              ),
              const SizedBox(height: 12),

              // ตัวกรองตามสถานะ
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip(0, 'รอช่วยเหลือ ($openCount)'),
                    const SizedBox(width: 6),
                    _filterChip(1, 'กำลังช่วยเหลือ ($inProgressCount)'),
                    const SizedBox(width: 6),
                    _filterChip(2, 'ช่วยเหลือแล้ว ($helpedCount)'),
                    const SizedBox(width: 6),
                    _filterChip(3, 'เคสแดงทั้งหมด (${allUrgent.length})'),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.assignment_turned_in_outlined,
                            size: 48, color: AppColors.muted),
                        SizedBox(height: 8),
                        Text(
                          'ยังไม่มีเคสสีแดง (บาดเจ็บ/เร่งด่วน) ในหมวดหมู่นี้',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),

              for (final r in visible)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _FoundationCaseCard(
                    report: r,
                    largePhoto: _isGrid,
                    onTakeCase: () => _updateStatusWithNote(
                      context,
                      r,
                      'in_progress',
                      'รับเคสเข้าช่วยเหลือ',
                      'เช่น ส่งเจ้าหน้าที่/รถรับส่งออกตรวจสอบพื้นที่แล้ว',
                    ),
                    onMarkHelped: () => _updateStatusWithNote(
                      context,
                      r,
                      'helped',
                      'บันทึกการช่วยเหลือเสร็จสิ้น',
                      'เช่น นำส่งคลินิกรักษา/ให้อาหารและดูแลเรียบร้อยแล้ว',
                    ),
                    onManageShelter: () => _openPostRescueSheet(context, r),
                    onPostForAdoption: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AdoptionFormScreen(fromStrayReport: r),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _filterChip(int index, String label) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: _tab == index,
      onSelected: (_) => setState(() => _tab = index),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.count, this.bg);
  final String label;
  final int count;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.brown,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: AppColors.brown),
            ),
          ],
        ),
      ),
    );
  }
}

class _FoundationCaseCard extends StatelessWidget {
  const _FoundationCaseCard({
    required this.report,
    required this.onTakeCase,
    required this.onMarkHelped,
    required this.onManageShelter,
    required this.onPostForAdoption,
    this.largePhoto = false,
  });

  final StrayReport report;
  final VoidCallback onTakeCase;
  final VoidCallback onMarkHelped;
  final VoidCallback onManageShelter;
  final VoidCallback onPostForAdoption;
  final bool largePhoto;

  void _openGallery(BuildContext context, String dist) {
    showFullScreenGallery(
      context,
      bytesList: report.allImages,
      imageUrls: report.allImageUrls,
      title: report.title,
      subtitle:
          'ห่าง $dist · แจ้งเมื่อ ${timeAgo(report.reportedAt)} · ยืนยัน ${report.confirmCount} ครั้ง',
      badges: [
        report.typeLabel,
        report.status.label,
        report.caseStatusLabel,
        if (report.assignedFoundationName.isNotEmpty)
          report.assignedFoundationName,
      ],
      description: [
        if (report.symptoms.isNotEmpty) 'อาการ: ${report.symptoms}',
        if (report.reportedByName.isNotEmpty) 'ผู้แจ้ง: ${report.reportedByName}',
        if (report.caseNote.isNotEmpty) 'บันทึก: ${report.caseNote}',
      ].join(' · '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final me = store.currentUser;
    final dist = formatDistance(store.distanceTo(report.location));
    final severityColor = pinColor(report.status);
    final canChatReporter = me != null &&
        report.reportedByUid.isNotEmpty &&
        report.reportedByUid != me.id;
    final photoCount = report.allImages.isNotEmpty
        ? report.allImages.length
        : report.allImageUrls.length;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (largePhoto) ...[
            MultiPhotoCarousel(
              bytesList: report.allImages,
              imageUrls: report.allImageUrls,
              height: 190,
              radius: 14,
              title: report.title,
              subtitle:
                  'ห่าง $dist · แจ้งเมื่อ ${timeAgo(report.reportedAt)} · ยืนยัน ${report.confirmCount} ครั้ง',
              badges: [
                report.typeLabel,
                report.status.label,
                report.caseStatusLabel,
              ],
              description: report.symptoms.isNotEmpty
                  ? 'อาการ: ${report.symptoms}'
                  : '',
            ),
            const SizedBox(height: 10),
            Text(
              report.title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15.5,
                color: AppColors.brown,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                TagChip(
                  report.status.label,
                  color: severityColor.withValues(alpha: 0.24),
                ),
                TagChip(
                  report.caseStatusLabel,
                  color: report.isHelped
                      ? const Color(0xFFDCF5E3)
                      : (report.isInProgress
                          ? const Color(0xFFFFF3C4)
                          : const Color(0xFFE8F0FE)),
                ),
                if (report.careOutcomeLabel.isNotEmpty)
                  TagChip(
                    report.careOutcomeLabel,
                    color: report.isListedForAdoption
                        ? AppColors.pink
                        : (report.isAtFoundation
                            ? const Color(0xFFD6E8ED)
                            : AppColors.beige),
                  ),
              ],
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: photoCount > 0 ? () => _openGallery(context, dist) : null,
                  child: Stack(
                    children: [
                      PhotoBox(
                        bytes: report.primaryImage,
                        imageUrl: report.primaryImageUrl,
                        width: 64,
                        height: 64,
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
                        report.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppColors.brown,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          TagChip(
                            report.status.label,
                            color: severityColor.withValues(alpha: 0.24),
                          ),
                          TagChip(
                            report.caseStatusLabel,
                            color: report.isHelped
                                ? const Color(0xFFDCF5E3)
                                : (report.isInProgress
                                    ? const Color(0xFFFFF3C4)
                                    : const Color(0xFFE8F0FE)),
                          ),
                          if (report.careOutcomeLabel.isNotEmpty)
                            TagChip(
                              report.careOutcomeLabel,
                              color: report.isListedForAdoption
                                  ? AppColors.pink
                                  : (report.isAtFoundation
                                      ? const Color(0xFFD6E8ED)
                                      : AppColors.beige),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 8),
          if (report.assignedFoundationName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  const Icon(Icons.home_work_outlined,
                      size: 14, color: Color(0xFF1A73E8)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'ส่งเคสถึง: ${report.assignedFoundationName}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A73E8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (report.symptoms.isNotEmpty)
            Text(
              'อาการ: ${report.symptoms}',
              style: const TextStyle(fontSize: 13),
            ),
          const SizedBox(height: 4),
          Text(
            'ห่าง $dist · แจ้งเมื่อ ${timeAgo(report.reportedAt)} · ยืนยัน ${report.confirmCount} ครั้ง',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          if (report.reportedByName.isNotEmpty)
            Text(
              'ผู้แจ้ง: ${report.reportedByName}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          if (report.handledByName.isNotEmpty)
            Text(
              'ผู้รับผิดชอบเคส: ${report.handledByName}',
              style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.berry,
                  fontWeight: FontWeight.w600),
            ),
          if (report.caseNote.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(8),
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF6F1E7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'บันทึกการช่วยเหลือ: ${report.caseNote}',
                style: const TextStyle(fontSize: 12, color: AppColors.brown),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (report.isOpenCase)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    backgroundColor: AppColors.yellow,
                    foregroundColor: AppColors.brown,
                  ),
                  onPressed: onTakeCase,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('รับเคส/กำลังช่วย',
                      style: TextStyle(fontSize: 12.5)),
                ),
              if (!report.isHelped)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    backgroundColor: const Color(0xFFBED37F),
                    foregroundColor: AppColors.brown,
                  ),
                  onPressed: onMarkHelped,
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: const Text('ช่วยเหลือแล้ว',
                      style: TextStyle(fontSize: 12.5)),
                ),
              if (report.isHelped && !report.isListedForAdoption) ...[
                if (!report.isAtFoundation)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      backgroundColor: const Color(0xFFD6E8ED),
                      foregroundColor: AppColors.brown,
                    ),
                    onPressed: onManageShelter,
                    icon: const Icon(Icons.home_work_outlined, size: 17),
                    label: const Text('รับกลับมูลนิธิ / หาบ้าน',
                        style: TextStyle(fontSize: 12.5)),
                  )
                else ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      backgroundColor: AppColors.pink,
                      foregroundColor: AppColors.brown,
                    ),
                    onPressed: onPostForAdoption,
                    icon: const Icon(Icons.favorite_outline, size: 17),
                    label: const Text('เพิ่มเข้าประกาศหาบ้าน',
                        style: TextStyle(fontSize: 12.5)),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      foregroundColor: AppColors.brown,
                      side: const BorderSide(color: AppColors.border),
                    ),
                    onPressed: onManageShelter,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('เปลี่ยนสถานะดูแล',
                        style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ],
              if (report.isListedForAdoption)
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: AppColors.pink.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle,
                          size: 16, color: AppColors.berry),
                      SizedBox(width: 5),
                      Text(
                        'ประกาศหาบ้านแล้ว',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.berry,
                        ),
                      ),
                    ],
                  ),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  foregroundColor: const Color(0xFF1A73E8),
                  side: const BorderSide(color: Color(0xFFDADCE0)),
                ),
                onPressed: () => MapLauncher.showNavigationSheet(
                  context,
                  title: report.title,
                  location: report.location,
                ),
                icon: const Icon(Icons.directions_outlined, size: 17),
                label: const Text('นำทาง', style: TextStyle(fontSize: 12.5)),
              ),
              if (canChatReporter)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    foregroundColor: AppColors.brown,
                    side: const BorderSide(color: AppColors.border),
                  ),
                  onPressed: () => openChatWithUser(
                    context,
                    peerUid: report.reportedByUid,
                    peerName: report.reportedByName,
                    subtitle: 'เคสสัตว์จรจัด: ${report.title}',
                  ),
                  icon: const Icon(Icons.chat_bubble_outline, size: 16),
                  label: const Text('แชทผู้แจ้ง',
                      style: TextStyle(fontSize: 12.5)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
