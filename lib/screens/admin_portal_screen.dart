import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'map_screen.dart' show pinColor;

/// หน้า Admin Portal แบบ Responsive (รองรับทั้งโหมดเต็มจอและโหมดฝังในหน้าโปรไฟล์)
class AdminPortalScreen extends StatefulWidget {
  const AdminPortalScreen({
    super.key,
    this.embedded = false,
    this.selectedMenu,
  });

  final bool embedded;
  final int? selectedMenu;

  @override
  State<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends State<AdminPortalScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _store = AppStore.instance;

  late int _selectedMenu = widget.selectedMenu ?? 1; // 0=แดชบอร์ด, 1=มูลนิธิ, 2=สัตว์, 3=ผู้ใช้, 4=หาบ้าน
  bool _isEditingForm = false; // แสดงฟอร์มเพิ่ม/แก้ไขมูลนิธิ
  Foundation? _editingFoundation;
  int _animalFilter = 0; // 0=ทั้งหมด, 1=สัตว์จรจัด, 2=สัตว์หาย

  // Form Controllers
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _maxCapCtrl = TextEditingController(text: '50');
  final _curAnimalsCtrl = TextEditingController(text: '20');
  final _resourceNoteCtrl = TextEditingController();
  Uint8List? _uploadedDoc;
  String? _docFileName;
  bool _approved = true;
  bool _acceptingCases = true;
  bool _saving = false;
  bool _seeding = false;

  @override
  void initState() {
    super.initState();
    _latCtrl.text = _store.userLocation.latitude.toStringAsFixed(5);
    _lngCtrl.text = _store.userLocation.longitude.toStringAsFixed(5);
  }

  @override
  void didUpdateWidget(covariant AdminPortalScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedMenu != null &&
        widget.selectedMenu != oldWidget.selectedMenu) {
      setState(() {
        _selectedMenu = widget.selectedMenu!;
        _isEditingForm = false;
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _licenseCtrl.dispose();
    _emailCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _phoneCtrl.dispose();
    _maxCapCtrl.dispose();
    _curAnimalsCtrl.dispose();
    _resourceNoteCtrl.dispose();
    super.dispose();
  }

  void _openAddFoundationForm([Foundation? existing]) {
    setState(() {
      _selectedMenu = 1;
      _isEditingForm = true;
      _editingFoundation = existing;
      _nameCtrl.text = existing?.name ?? '';
      _addressCtrl.text = existing?.address ?? '';
      _licenseCtrl.text = existing?.licenseNo ?? '';
      _emailCtrl.text = existing?.email ?? '';
      final loc = existing?.location ?? _store.userLocation;
      _latCtrl.text = loc.latitude.toStringAsFixed(5);
      _lngCtrl.text = loc.longitude.toStringAsFixed(5);
      _phoneCtrl.text = existing?.phone ?? '';
      _maxCapCtrl.text = '${existing?.maxCapacity ?? 50}';
      _curAnimalsCtrl.text = '${existing?.currentAnimals ?? 20}';
      _resourceNoteCtrl.text = existing?.resourceNote ?? '';
      _uploadedDoc = existing?.document;
      _docFileName = (existing?.document != null ||
              (existing?.documentUrl?.isNotEmpty ?? false))
          ? 'เอกสารที่แนบไว้แล้ว'
          : null;
      _approved = existing?.approved ?? true;
      _acceptingCases = existing?.acceptingCases ?? true;
    });
  }

  void _resetForm() {
    _formKey.currentState?.reset();
    _nameCtrl.clear();
    _addressCtrl.clear();
    _licenseCtrl.clear();
    _emailCtrl.clear();
    _latCtrl.text = _store.userLocation.latitude.toStringAsFixed(5);
    _lngCtrl.text = _store.userLocation.longitude.toStringAsFixed(5);
    _phoneCtrl.clear();
    _maxCapCtrl.text = '50';
    _curAnimalsCtrl.text = '20';
    _resourceNoteCtrl.clear();
    setState(() {
      _editingFoundation = null;
      _uploadedDoc = null;
      _docFileName = null;
      _approved = true;
      _acceptingCases = true;
    });
  }

  Future<void> _pickDocument() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('ถ่ายรูปเอกสารด้วยกล้อง'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('เลือกไฟล์รูปเอกสารจากอุปกรณ์'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    try {
      final picked = await ImagePicker()
          .pickImage(source: source, maxWidth: 1600, imageQuality: 85);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _uploadedDoc = bytes;
        _docFileName = picked.name;
      });
      showSnack(context, 'แนบเอกสารแล้ว: ${picked.name}');
    } catch (_) {
      if (mounted) {
        showSnack(context, 'ไม่สามารถเลือกไฟล์เอกสารได้ กรุณาลองใหม่');
      }
    }
  }

  Future<void> _saveFoundation() async {
    if (!_formKey.currentState!.validate()) return;
    if (_uploadedDoc == null &&
        _editingFoundation == null) {
      showSnack(context, 'กรุณาแนบเอกสารสำคัญ (ใบอนุญาต)');
      return;
    }

    setState(() => _saving = true);
    final lat =
        double.tryParse(_latCtrl.text.trim()) ?? _store.userLocation.latitude;
    final lng =
        double.tryParse(_lngCtrl.text.trim()) ?? _store.userLocation.longitude;

    final f = Foundation(
      id: _editingFoundation?.id ?? _store.newId('f'),
      name: _nameCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      licenseNo: _licenseCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      location: LatLng(lat, lng),
      approved: _approved,
      maxCapacity: int.tryParse(_maxCapCtrl.text.trim()) ?? 50,
      currentAnimals: int.tryParse(_curAnimalsCtrl.text.trim()) ?? 0,
      acceptingCases: _acceptingCases,
      resourceNote: _resourceNoteCtrl.text.trim(),
      document: _uploadedDoc,
      documentUrl: _editingFoundation?.documentUrl,
    );

    final error = await _store.saveFoundation(f);
    if (!mounted) return;
    setState(() => _saving = false);

    if (error != null) {
      showSnack(context, error);
      return;
    }

    showSnack(
      context,
      _editingFoundation == null
          ? 'บันทึกข้อมูลมูลนิธิเรียบร้อยแล้ว'
          : 'แก้ไขข้อมูลมูลนิธิเรียบร้อยแล้ว',
    );
    _resetForm();
    setState(() => _isEditingForm = false);
  }

  int get _notificationCount {
    final pendingFoundations =
        _store.foundations.where((f) => !f.approved).length;
    final urgentStrays = _store.strays
        .where((s) =>
            !s.isHelped &&
            (s.status == StrayStatus.malnourished || s.status.isRedCase))
        .length;
    return pendingFoundations + urgentStrays;
  }

  void _showNotifications() {
    final pending = _store.foundations.where((f) => !f.approved).toList();
    final needCare = _store.strays
        .where((s) =>
            !s.isHelped &&
            (s.status == StrayStatus.malnourished || s.status.isRedCase))
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'การแจ้งเตือนผู้ดูแลระบบ',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                if (pending.isEmpty && needCare.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: Text('ไม่มีรายการแจ้งเตือนค้างอยู่')),
                  ),
                if (pending.isNotEmpty) ...[
                  const Text('มูลนิธิรอตรวจสอบอนุมัติ',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 6),
                  for (final f in pending)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(f.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text('ใบอนุญาต ${f.licenseNo}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.muted)),
                                ],
                              ),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(84, 36),
                                backgroundColor: const Color(0xFFBED37F),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: () {
                                _store.setFoundationApproved(f.id, true);
                                Navigator.pop(ctx);
                                showSnack(context, 'อนุมัติ ${f.name} แล้ว');
                              },
                              child: const Text('อนุมัติ',
                                  style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                if (needCare.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('เคสสัตว์จรจัดที่ต้องดูแลเร่งด่วน',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 6),
                  for (final s in needCare)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text(
                                    s.symptoms.isEmpty
                                        ? 'สถานะ: ${s.status.label}'
                                        : s.symptoms,
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.muted),
                                  ),
                                ],
                              ),
                            ),
                            TagChip(
                              s.status.label,
                              color: pinColor(s.status).withValues(alpha: 0.4),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 768;

            if (widget.embedded) {
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  isDesktop ? 28 : 16,
                  8,
                  isDesktop ? 28 : 16,
                  112,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 880),
                    child: _buildActivePage(isDesktop: isDesktop),
                  ),
                ),
              );
            }

            return Scaffold(
              key: _scaffoldKey,
              backgroundColor: const Color(0xFFFCFAF6),
              drawer: isDesktop
                  ? null
                  : Drawer(
                      width: 260,
                      backgroundColor: const Color(0xFFFAF7F0),
                      child: SafeArea(
                        child: _buildSidebarContent(closeDrawerOnTap: true),
                      ),
                    ),
              body: SafeArea(
                child: Column(
                  children: [
                    _buildTopNavbar(isDesktop: isDesktop),
                    const Divider(height: 1, color: Color(0xFFEFE8DC)),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isDesktop) ...[
                            Container(
                              width: 224,
                              color: const Color(0xFFFAF7F0),
                              child:
                                  _buildSidebarContent(closeDrawerOnTap: false),
                            ),
                            const VerticalDivider(
                                width: 1, color: Color(0xFFEFE8DC)),
                          ],
                          Expanded(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.symmetric(
                                horizontal: isDesktop ? 28 : 16,
                                vertical: isDesktop ? 24 : 16,
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 880),
                                  child: _buildActivePage(isDesktop: isDesktop),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildActivePage({required bool isDesktop}) {
    return switch (_selectedMenu) {
      0 => _buildDashboard(),
      1 => _isEditingForm
          ? _buildAddFoundationForm(isDesktop: isDesktop)
          : _buildFoundationList(),
      2 => _buildAnimalManagement(),
      3 => _buildUserManagement(),
      4 => _buildAdoptionManagement(),
      _ => _buildFoundationList(),
    };
  }

  // ---------------------------------------------------------------- Top Navbar
  Widget _buildTopNavbar({required bool isDesktop}) {
    final badgeCount = _notificationCount;
    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 20 : 8),
      color: Colors.white,
      child: Row(
        children: [
          if (!isDesktop)
            IconButton(
              tooltip: 'เปิดเมนู',
              icon: const Icon(Icons.menu, color: AppColors.brown),
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
          IconButton(
            tooltip: 'กลับไปหน้าแอป',
            icon: const Icon(Icons.arrow_back, color: AppColors.brown),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          Image.asset(
            'assets/images/logo.png',
            height: 38,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Text(
              'HUG JORN',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Color(0xFFE5A84B),
              ),
            ),
          ),
          const Spacer(),
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                tooltip: 'การแจ้งเตือน',
                icon: const Icon(Icons.notifications_none_outlined,
                    color: AppColors.brown),
                onPressed: _showNotifications,
              ),
              if (badgeCount > 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD9534F),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$badgeCount',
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
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F3EB),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircleAvatar(
                  radius: 13,
                  backgroundColor: Color(0xFFE3A4BD),
                  child: Icon(Icons.person, size: 15, color: Colors.white),
                ),
                if (isDesktop) ...[
                  const SizedBox(width: 8),
                  const Text(
                    'Admin',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.brown,
                      fontSize: 14,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- Sidebar
  Widget _buildSidebarContent({required bool closeDrawerOnTap}) {
    void select(int index, {bool showForm = false}) {
      setState(() {
        _selectedMenu = index;
        if (index == 1) _isEditingForm = showForm;
      });
      if (closeDrawerOnTap) Navigator.pop(context);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              'เมนูหลัก Admin',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF8A7B6C),
              ),
            ),
          ),
          const SizedBox(height: 6),
          _sidebarItem(0, Icons.grid_view_outlined, 'แดชบอร์ด',
              onTap: () => select(0)),
          _sidebarItem(1, Icons.account_balance_outlined, 'จัดการข้อมูลมูลนิธิ',
              onTap: () => select(1, showForm: false)),
          _sidebarItem(2, Icons.pets_outlined, 'จัดการข้อมูลสัตว์',
              onTap: () => select(2)),
          _sidebarItem(3, Icons.people_outline, 'จัดการผู้ใช้งาน',
              onTap: () => select(3)),
          _sidebarItem(4, Icons.home_outlined, 'ประกาศหาบ้าน',
              onTap: () => select(4)),
          const Spacer(),
          const Divider(color: Color(0xFFE8E0D2)),
          ListTile(
            dense: true,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            leading:
                const Icon(Icons.logout, size: 20, color: Color(0xFF8A7B6C)),
            title: const Text(
              'ออกจากระบบ',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF8A7B6C),
              ),
            ),
            onTap: () {
              if (closeDrawerOnTap) Navigator.pop(context);
              _store.logout();
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  Widget _sidebarItem(int index, IconData icon, String title,
      {required VoidCallback onTap}) {
    final isSelected = _selectedMenu == index;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFE2EAC7) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListTile(
        dense: true,
        onTap: onTap,
        leading: Icon(
          icon,
          size: 20,
          color: isSelected ? AppColors.brown : const Color(0xFF6F6052),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? AppColors.brown : const Color(0xFF6F6052),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- 0. Dashboard
  Widget _buildDashboard() {
    final pendingCount = _store.foundations.where((f) => !f.approved).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'แดชบอร์ดภาพรวมระบบ',
          style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.brown),
        ),
        const SizedBox(height: 4),
        const Text(
          'สรุปสถานะข้อมูลทั้งหมดในระบบ HUG JORN',
          style: TextStyle(fontSize: 13, color: Color(0xFF8A7B6C)),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 600 ? 3 : 2;
            final itemWidth = (c.maxWidth - (cols - 1) * 12) / cols;
            final cards = [
              (
                'มูลนิธิทั้งหมด',
                '${_store.foundations.length}',
                'รออนุมัติ $pendingCount แห่ง',
                const Color(0xFFE2EAC7),
                Icons.account_balance_outlined,
                () => setState(() {
                      _selectedMenu = 1;
                      _isEditingForm = false;
                    }),
              ),
              (
                'สัตว์จรจัดที่แจ้ง',
                '${_store.strays.length}',
                'เคสบนแผนที่',
                const Color(0xFFFFE4B5),
                Icons.location_on_outlined,
                () => setState(() {
                      _selectedMenu = 2;
                      _animalFilter = 1;
                    }),
              ),
              (
                'ประกาศสัตว์หาย',
                '${_store.lostPets.length}',
                'กำลังตามหา',
                const Color(0xFFFCE4EC),
                Icons.search,
                () => setState(() {
                      _selectedMenu = 2;
                      _animalFilter = 2;
                    }),
              ),
              (
                'ประกาศหาบ้าน',
                '${_store.adoptions.length}',
                'รอครอบครัวใหม่',
                const Color(0xFFE1F5FE),
                Icons.favorite_border,
                () => setState(() => _selectedMenu = 4),
              ),
              (
                'ผู้ใช้งานทั้งหมด',
                '${_store.registeredUsers.length}',
                'สมาชิก/มูลนิธิ/แอดมิน',
                const Color(0xFFF3E5F5),
                Icons.people_outline,
                () => setState(() => _selectedMenu = 3),
              ),
            ];
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final card in cards)
                  SizedBox(
                    width: itemWidth,
                    child: AppCard(
                      onTap: card.$6,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: card.$4,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(card.$5,
                                size: 20, color: AppColors.brown),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            card.$2,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: AppColors.brown,
                            ),
                          ),
                          Text(card.$1,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13)),
                          Text(card.$3,
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.muted)),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(180, 44),
                backgroundColor: const Color(0xFFBED37F),
                foregroundColor: AppColors.brown,
              ),
              onPressed: () => _openAddFoundationForm(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('เพิ่มข้อมูลมูลนิธิใหม่'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(180, 44),
                foregroundColor: AppColors.brown,
                side: const BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _showNotifications,
              icon: const Icon(Icons.notifications_active_outlined, size: 18),
              label: Text('ดูรายการรออนุมัติ ($pendingCount)'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(200, 44),
                foregroundColor: AppColors.brown,
                side: const BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _seeding
                  ? null
                  : () async {
                      setState(() => _seeding = true);
                      final err = await _store.seedSampleDataToFirestore();
                      if (!mounted) return;
                      setState(() => _seeding = false);
                      showSnack(
                        context,
                        err ?? 'เติมข้อมูลตัวอย่างลง Cloud Firestore เรียบร้อยแล้ว',
                      );
                    },
              icon: _seeding
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_outlined, size: 18),
              label: const Text('เติมข้อมูลตัวอย่างลง Firebase'),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------ 1A. Add/Edit Foundation Form
  Widget _buildAddFoundationForm({required bool isDesktop}) {
    final isEdit = _editingFoundation != null;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Breadcrumbs แบบ Wrap ไม่ตัดขอบ
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GestureDetector(
                onTap: () => setState(() => _isEditingForm = false),
                child: const Text(
                  'จัดการข้อมูลมูลนิธิ',
                  style: TextStyle(color: Color(0xFF8A7B6C), fontSize: 13),
                ),
              ),
              Text(
                isEdit ? ' / แก้ไขข้อมูล' : ' / เพิ่มข้อมูล',
                style: const TextStyle(
                  color: AppColors.brown,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Title + Back (ใช้ Expanded ป้องกันข้อความตัดขอบขวาบนมือถือ)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.arrow_back, size: 20),
                onPressed: () => setState(() => _isEditingForm = false),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEdit
                          ? 'แก้ไขข้อมูลมูลนิธิสัตว์จรจัด'
                          : 'เพิ่มข้อมูลมูลนิธิสัตว์จรจัด',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.brown,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'กรอกรายละเอียดเพื่อบันทึกมูลนิธิเข้าสู่ระบบ',
                      style: TextStyle(color: Color(0xFF8A7B6C), fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Card 1: ข้อมูลมูลนิธิ
          _buildCard(
            icon: Icons.account_balance_outlined,
            iconBg: const Color(0xFFE2EAC7),
            title: 'ข้อมูลมูลนิธิ',
            isDesktop: isDesktop,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _formLabel('ชื่อมูลนิธิ *'),
                TextFormField(
                  controller: _nameCtrl,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'กรุณากรอกชื่อมูลนิธิ'
                      : null,
                  decoration: const InputDecoration(hintText: 'กรอกชื่อมูลนิธิ'),
                ),
                _formLabel('ที่อยู่มูลนิธิ *'),
                TextFormField(
                  controller: _addressCtrl,
                  maxLines: 3,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'กรุณากรอกที่อยู่มูลนิธิ'
                      : null,
                  decoration:
                      const InputDecoration(hintText: 'กรอกที่อยู่มูลนิธิ'),
                ),
                _formLabel('เลขที่ใบอนุญาต *'),
                TextFormField(
                  controller: _licenseCtrl,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'กรุณากรอกเลขที่ใบอนุญาต'
                      : null,
                  decoration:
                      const InputDecoration(hintText: 'เช่น มน.0001/2569'),
                ),
                _formLabel('อีเมล *'),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'กรุณากรอกอีเมล';
                    final ok = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$')
                        .hasMatch(v.trim());
                    return ok ? null : 'รูปแบบอีเมลไม่ถูกต้อง';
                  },
                  decoration:
                      const InputDecoration(hintText: 'example@email.com'),
                ),
                _formLabel('พิกัดที่ตั้ง (ละติจูด / ลองจิจูด)'),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _latCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        validator: (v) {
                          final d = double.tryParse(v?.trim() ?? '');
                          return (d == null || d < -90 || d > 90)
                              ? 'พิกัดไม่ถูกต้อง'
                              : null;
                        },
                        decoration:
                            const InputDecoration(labelText: 'ละติจูด'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _lngCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        validator: (v) {
                          final d = double.tryParse(v?.trim() ?? '');
                          return (d == null || d < -180 || d > 180)
                              ? 'พิกัดไม่ถูกต้อง'
                              : null;
                        },
                        decoration:
                            const InputDecoration(labelText: 'ลองจิจูด'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _formLabel('เบอร์ติดต่อมูลนิธิ'),
                TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(hintText: '02-xxx-xxxx'),
                ),
                _formLabel('ความจุและทรัพยากรของมูลนิธิ (สไลด์บทที่ 2.3)'),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _curAnimalsCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'สัตว์ที่ดูแลอยู่'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _maxCapCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'ความจุสูงสุด'),
                      ),
                    ),
                  ],
                ),
                _formLabel('หมายเหตุความพร้อม / ทรัพยากร'),
                TextFormField(
                  controller: _resourceNoteCtrl,
                  decoration: const InputDecoration(
                    hintText: 'เช่น มีสัตวแพทย์ประจำและรถรับส่งฉุกเฉิน',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: AppColors.green,
                  title: const Text('เปิดรับเคสช่วยเหลือสัตว์จรจัดขณะนี้',
                      style: TextStyle(fontSize: 13)),
                  value: _acceptingCases,
                  onChanged: (v) => setState(() => _acceptingCases = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: AppColors.green,
                  title: const Text('อนุมัติให้ใช้งานระบบประกาศหาบ้าน',
                      style: TextStyle(fontSize: 13)),
                  value: _approved,
                  onChanged: (v) => setState(() => _approved = v),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Card 2: เอกสารประกอบ
          _buildCard(
            icon: Icons.description_outlined,
            iconBg: const Color(0xFFD6E8ED),
            title: 'เอกสารประกอบ',
            isDesktop: isDesktop,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _formLabel('แนบเอกสารสำคัญ (ใบอนุญาต) *'),
                _buildUploadBox(),
              ],
            ),
          ),

          const SizedBox(height: 14),

          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 16, color: Color(0xFF8A7B6C)),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'กรุณากรอกข้อมูลที่มีเครื่องหมาย * ให้ครบถ้วน',
                  style: TextStyle(fontSize: 12, color: Color(0xFF8A7B6C)),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Action Buttons (Responsive เต็มความกว้างบนมือถือ, ชิดขวาบนจอใหญ่)
          Row(
            mainAxisAlignment:
                isDesktop ? MainAxisAlignment.end : MainAxisAlignment.center,
            children: [
              Expanded(
                flex: isDesktop ? 0 : 1,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(110, 48),
                    foregroundColor: AppColors.brown,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFE2DACE)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    _resetForm();
                    setState(() => _isEditingForm = false);
                  },
                  child: const Text('ยกเลิก',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: isDesktop ? 0 : 2,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(150, 48),
                    backgroundColor: const Color(0xFFBED37F),
                    foregroundColor: AppColors.brown,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _saving ? null : _saveFoundation,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: const Text('บันทึกข้อมูล',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- Upload Box UI
  Widget _buildUploadBox() {
    return GestureDetector(
      onTap: _pickDocument,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
        decoration: BoxDecoration(
          color: const Color(0xFFF7FCFD),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFFAFD7DF),
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_uploadedDoc != null ||
                (_editingFoundation?.documentUrl?.isNotEmpty ?? false)) ...[
              PhotoBox(
                bytes: _uploadedDoc,
                imageUrl: _uploadedDoc == null
                    ? _editingFoundation?.documentUrl
                    : null,
                height: 140,
                width: double.infinity,
                radius: 10,
              ),
              const SizedBox(height: 10),
            ] else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: Color(0xFFE7F3F6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_upload_outlined,
                    color: Color(0xFF5BA4B5), size: 30),
              ),
            const SizedBox(height: 10),
            Text(
              _docFileName ?? 'แตะเพื่อถ่ายรูปหรือเลือกไฟล์เอกสารจากอุปกรณ์',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF5C6B73),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(140, 38),
                backgroundColor: const Color(0xFFD9ECF0),
                foregroundColor: const Color(0xFF2C6E7E),
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: _pickDocument,
              child: Text(
                _uploadedDoc != null ? 'เปลี่ยนไฟล์เอกสาร' : 'เลือกไฟล์เอกสาร',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            const Text('รองรับรูปภาพ JPG, PNG',
                style: TextStyle(fontSize: 11, color: Color(0xFF9AA7AD))),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------- 1B. List Foundations
  Widget _buildFoundationList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'รายชื่อมูลนิธิในระบบ',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.brown,
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(140, 42),
                backgroundColor: const Color(0xFFBED37F),
                foregroundColor: AppColors.brown,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => _openAddFoundationForm(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('เพิ่มมูลนิธิใหม่',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_store.foundations.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('ยังไม่มีข้อมูลมูลนิธิในระบบ')),
          ),
        for (final f in _store.foundations)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2EAC7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.account_balance_outlined,
                            color: AppColors.brown, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'ใบอนุญาต: ${f.licenseNo}',
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted),
                            ),
                            Text(
                              'อีเมล: ${f.email}',
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted),
                            ),
                            Text(
                              'ที่อยู่: ${f.address}',
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TagChip(
                        f.approved ? 'อนุมัติแล้ว' : 'รอตรวจสอบ',
                        color: f.approved
                            ? const Color(0xFFBED37F)
                            : AppColors.yellow,
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('สถานะอนุมัติ',
                              style: TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                          Switch(
                            value: f.approved,
                            activeTrackColor: AppColors.green,
                            onChanged: (v) =>
                                _store.setFoundationApproved(f.id, v),
                          ),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: () => MapLauncher.showNavigationSheet(
                          context,
                          title: f.name,
                          location: f.location,
                        ),
                        icon: const Icon(Icons.directions_outlined, size: 16),
                        label: const Text('นำทาง'),
                      ),
                      TextButton.icon(
                        onPressed: () => _openAddFoundationForm(f),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('แก้ไข'),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFD9534F)),
                        onPressed: () {
                          _store.removeFoundation(f.id);
                          showSnack(context, 'ลบข้อมูล ${f.name} แล้ว');
                        },
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('ลบ'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------ 2. Animal Management
  Widget _buildAnimalManagement() {
    final showStrays = _animalFilter == 0 || _animalFilter == 1;
    final showLost = _animalFilter == 0 || _animalFilter == 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'จัดการข้อมูลสัตว์ในระบบ',
          style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.brown),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('ทั้งหมด'),
              selected: _animalFilter == 0,
              onSelected: (_) => setState(() => _animalFilter = 0),
            ),
            ChoiceChip(
              label: Text('สัตว์จรจัด (${_store.strays.length})'),
              selected: _animalFilter == 1,
              onSelected: (_) => setState(() => _animalFilter = 1),
            ),
            ChoiceChip(
              label: Text('สัตว์หาย (${_store.lostPets.length})'),
              selected: _animalFilter == 2,
              onSelected: (_) => setState(() => _animalFilter = 2),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (showStrays) ...[
          const Text('รายงานพบสัตว์จรจัด',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 8),
          for (final s in _store.strays)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                child: Row(
                  children: [
                    PhotoBox(
                        bytes: s.image,
                        imageUrl: s.imageUrl,
                        width: 48,
                        height: 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            '${s.status.label} · ${s.caseStatusLabel} · แจ้งเมื่อ ${timeAgo(s.reportedAt)}',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'นำทาง',
                      icon: const Icon(Icons.directions_outlined,
                          color: AppColors.brown),
                      onPressed: () => MapLauncher.showNavigationSheet(
                        context,
                        title: s.title,
                        location: s.location,
                      ),
                    ),
                    IconButton(
                      tooltip: 'ลบเคส',
                      icon: const Icon(Icons.delete_outline,
                          color: Color(0xFFD9534F)),
                      onPressed: () {
                        _store.removeStray(s.id);
                        showSnack(context, 'ลบรายงาน "${s.title}" แล้ว');
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
        if (showLost) ...[
          const SizedBox(height: 10),
          const Text('ประกาศตามหาสัตว์หาย',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 8),
          for (final p in _store.lostPets)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                child: Row(
                  children: [
                    PhotoBox(
                        bytes: p.primaryImage,
                        imageUrl: p.primaryImageUrl,
                        width: 48,
                        height: 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${p.name} (${p.type.label})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            'พบล่าสุด: ${p.lastSeenPlace} · ${p.contact}',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'ลบประกาศ',
                      icon: const Icon(Icons.delete_outline,
                          color: Color(0xFFD9534F)),
                      onPressed: () {
                        _store.removeLostPet(p.id);
                        showSnack(context, 'ลบประกาศ "${p.name}" แล้ว');
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  // --------------------------------------------------- 3. User Management
  Widget _buildUserAvatar(AppUser u) {
    final fallback = CircleAvatar(
      backgroundColor: switch (u.role) {
        UserRole.admin => AppColors.pink,
        UserRole.foundation => AppColors.yellow,
        UserRole.member => AppColors.green.withValues(alpha: 0.4),
      },
      child: const Icon(Icons.person, color: AppColors.brown),
    );
    if (u.photoUrl.isEmpty) return fallback;
    if (u.photoUrl.startsWith('data:image')) {
      final decoded = decodeDataUri(u.photoUrl);
      if (decoded != null) {
        return ClipOval(
          child: Image.memory(decoded, width: 40, height: 40, fit: BoxFit.cover),
        );
      }
      return fallback;
    }
    return ClipOval(
      child: Image.network(
        u.photoUrl,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }

  Widget _buildUserManagement() {
    final privilegedUsers = _store.registeredUsers
        .where((u) =>
            u.role == UserRole.admin || u.role == UserRole.foundation)
        .toList()
      ..sort((a, b) {
        if (a.role == b.role) return a.name.compareTo(b.name);
        return a.role == UserRole.admin ? -1 : 1;
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              'บัญชีผู้ดูแลและมูลนิธิ (${privilegedUsers.length} บัญชี)',
              style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.brown),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                backgroundColor: const Color(0xFFBED37F),
                foregroundColor: AppColors.brown,
              ),
              onPressed: () => _openGrantFoundationSheet(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('เพิ่มสิทธิ์มูลนิธิ',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'แสดงเฉพาะบัญชีผู้ดูแลระบบ (Admin) และบัญชีมูลนิธิ กดปุ่ม "+" เพื่อตรวจสอบใบอนุญาตและให้สิทธิ์แก่บัญชีที่สมัครเข้ามา',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        if (privilegedUsers.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('ยังไม่มีบัญชีผู้ดูแลหรือมูลนิธิ')),
          ),
        for (final u in privilegedUsers) ...[
          () {
            final linkedFoundation =
                u.role == UserRole.foundation ? _store.foundationForUser(u) : null;
            final isVerified =
                linkedFoundation != null && linkedFoundation.approved;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildUserAvatar(u),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(u.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15)),
                              Text(
                                u.email +
                                    (u.phone.isNotEmpty ? ' · ${u.phone}' : ''),
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.muted),
                              ),
                              if (u.role == UserRole.foundation) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (isVerified)
                                      TagChip(
                                        '✓ อนุมัติแล้ว: ${linkedFoundation.name} (${linkedFoundation.licenseNo})',
                                        color: const Color(0xFFDCF5E3),
                                      )
                                    else if (linkedFoundation != null)
                                      TagChip(
                                        'รออนุมัติใบอนุญาต: ${linkedFoundation.name}',
                                        color: const Color(0xFFFFF3C4),
                                      )
                                    else
                                      TagChip(
                                        u.foundationName.isNotEmpty
                                            ? 'รอผูก/ตรวจใบอนุญาต: ${u.foundationName}'
                                            : 'ยังไม่ผูกข้อมูลมูลนิธิ / รอตรวจใบอนุญาต',
                                        color: const Color(0xFFFFEAEA),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        PopupMenuButton<UserRole>(
                          tooltip: 'เปลี่ยนสิทธิ์บัญชี',
                          onSelected: (newRole) async {
                            final err =
                                await _store.updateUserRole(u.id, newRole);
                            if (mounted) {
                              showSnack(
                                context,
                                err ??
                                    (newRole == UserRole.member
                                        ? 'ถอนสิทธิ์ของ ${u.name} กลับเป็นสมาชิกทั่วไปแล้ว'
                                        : 'เปลี่ยนสิทธิ์ของ ${u.name} เป็น "${newRole.label}" แล้ว'),
                              );
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: UserRole.admin,
                              child: Text('ผู้ดูแลระบบ (Admin)'),
                            ),
                            PopupMenuItem(
                              value: UserRole.foundation,
                              child: Text('เจ้าหน้าที่มูลนิธิ'),
                            ),
                            PopupMenuItem(
                              value: UserRole.member,
                              child: Text('ถอนสิทธิ์ (กลับเป็นสมาชิกทั่วไป)'),
                            ),
                          ],
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TagChip(
                                u.role.label,
                                color: u.role == UserRole.admin
                                    ? AppColors.pink
                                    : AppColors.olive,
                              ),
                              const SizedBox(width: 2),
                              const Icon(Icons.arrow_drop_down,
                                  size: 18, color: AppColors.muted),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (u.role == UserRole.foundation) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          foregroundColor: AppColors.brown,
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () =>
                            _openGrantFoundationSheet(preselectedUser: u),
                        icon: Icon(
                          isVerified
                              ? Icons.verified_outlined
                              : Icons.fact_check_outlined,
                          size: 16,
                          color: isVerified
                              ? const Color(0xFF1E7E34)
                              : AppColors.berry,
                        ),
                        label: Text(
                          isVerified
                              ? 'แก้ไข/ตรวจสอบข้อมูลมูลนิธิที่ผูกบัญชี'
                              : 'ตรวจสอบใบอนุญาตและอนุมัติมูลนิธิ',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }(),
        ],
      ],
    );
  }

  /// หน้าต่างสำหรับ Admin เพิ่มสิทธิ์มูลนิธิให้บัญชีที่สมัครเข้ามา พร้อมตรวจสอบและอนุมัติใบอนุญาต
  Future<void> _openGrantFoundationSheet({AppUser? preselectedUser}) async {
    final candidates = _store.registeredUsers
        .where((u) => u.role != UserRole.admin)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    if (preselectedUser == null && candidates.isEmpty) {
      showSnack(context, 'ยังไม่มีบัญชีผู้ใช้ที่สมัครเข้ามาในระบบ');
      return;
    }

    AppUser? selectedUser = preselectedUser ??
        candidates.where((u) => u.role == UserRole.member).firstOrNull ??
        candidates.first;
    final existingForUser = _store.foundationForUser(selectedUser);

    var createNewFoundation =
        existingForUser == null && _store.foundations.isEmpty;
    String? selectedFoundationId =
        existingForUser?.id ?? _store.foundations.firstOrNull?.id;
    var approveLicense = existingForUser?.approved ?? true;
    var searchText = '';
    var saving = false;

    final fNameCtrl = TextEditingController(
      text: existingForUser?.name ??
          (selectedUser.foundationName.isNotEmpty
              ? selectedUser.foundationName
              : ''),
    );
    final fLicenseCtrl =
        TextEditingController(text: existingForUser?.licenseNo ?? '');
    final fAddressCtrl =
        TextEditingController(text: existingForUser?.address ?? '');
    final fPhoneCtrl = TextEditingController(
        text: existingForUser?.phone.isNotEmpty == true
            ? existingForUser!.phone
            : selectedUser.phone);
    Uint8List? docBytes;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filteredCandidates = searchText.trim().isEmpty
              ? candidates
              : candidates
                  .where((u) =>
                      u.name.toLowerCase().contains(searchText.toLowerCase()) ||
                      u.email.toLowerCase().contains(searchText.toLowerCase()))
                  .toList();

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    20, 14, 20, MediaQuery.of(ctx).viewInsets.bottom + 18),
                child: SingleChildScrollView(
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
                      Text(
                        preselectedUser != null
                            ? 'ตรวจสอบใบอนุญาตและผูกมูลนิธิ'
                            : 'เพิ่มสิทธิ์บัญชีมูลนิธิ',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'เลือกบัญชีที่สมัครเข้ามา ตรวจสอบความถูกต้องของมูลนิธิและใบอนุญาต แล้วกดยืนยันให้สิทธิ์',
                        style:
                            TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      const FieldLabel('1. บัญชีผู้ใช้ที่จะให้สิทธิ์มูลนิธิ'),
                      if (preselectedUser != null)
                        AppCard(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              _buildUserAvatar(preselectedUser),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(preselectedUser.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    Text(preselectedUser.email,
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        TextField(
                          onChanged: (v) =>
                              setSheetState(() => searchText = v),
                          decoration: const InputDecoration(
                            hintText: 'ค้นหาชื่อหรืออีเมลผู้สมัคร...',
                            prefixIcon: Icon(Icons.search, size: 18),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 165),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: filteredCandidates.isEmpty
                              ? const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text('ไม่พบบัญชีที่ค้นหา',
                                        style:
                                            TextStyle(color: AppColors.muted)),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: filteredCandidates.length,
                                  separatorBuilder: (_, __) => const Divider(
                                      height: 1, color: Color(0xFFF0EBE1)),
                                  itemBuilder: (_, i) {
                                    final u = filteredCandidates[i];
                                    final isSel = selectedUser?.id == u.id;
                                    return ListTile(
                                      dense: true,
                                      selected: isSel,
                                      selectedTileColor:
                                          const Color(0xFFE8F0D8),
                                      leading: Icon(
                                        isSel
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_off,
                                        size: 19,
                                        color: isSel
                                            ? const Color(0xFF1E7E34)
                                            : AppColors.muted,
                                      ),
                                      title: Text(u.name,
                                          style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600)),
                                      subtitle: Text(
                                        '${u.email} (${u.role.label})',
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      onTap: () => setSheetState(() {
                                        selectedUser = u;
                                        final f = _store.foundationForUser(u);
                                        if (f != null) {
                                          selectedFoundationId = f.id;
                                          fNameCtrl.text = f.name;
                                          fLicenseCtrl.text = f.licenseNo;
                                          fAddressCtrl.text = f.address;
                                          fPhoneCtrl.text = f.phone;
                                          approveLicense = f.approved;
                                        } else {
                                          fNameCtrl.text = u.foundationName;
                                          fPhoneCtrl.text = u.phone;
                                        }
                                      }),
                                    );
                                  },
                                ),
                        ),
                      ],
                      const FieldLabel('2. ข้อมูลมูลนิธิและใบอนุญาต'),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (_store.foundations.isNotEmpty)
                            ChoiceChip(
                              label: const Text('ผูกกับมูลนิธิที่มีในระบบ'),
                              selected: !createNewFoundation,
                              onSelected: (_) => setSheetState(
                                  () => createNewFoundation = false),
                            ),
                          ChoiceChip(
                            label: const Text('สร้างข้อมูลมูลนิธิใหม่'),
                            selected: createNewFoundation,
                            onSelected: (_) => setSheetState(
                                () => createNewFoundation = true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (!createNewFoundation) ...[
                        DropdownButtonFormField<String>(
                          initialValue: _store.foundations
                                  .any((f) => f.id == selectedFoundationId)
                              ? selectedFoundationId
                              : _store.foundations.firstOrNull?.id,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'เลือกมูลนิธิ',
                            isDense: true,
                          ),
                          items: [
                            for (final f in _store.foundations)
                              DropdownMenuItem(
                                value: f.id,
                                child: Text(
                                  '${f.name} (${f.licenseNo.isEmpty ? 'ไม่มีเลขใบอนุญาต' : f.licenseNo})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setSheetState(() {
                            selectedFoundationId = v;
                            final f =
                                v != null ? _store.foundationById(v) : null;
                            if (f != null) approveLicense = f.approved;
                          }),
                        ),
                      ] else ...[
                        TextField(
                          controller: fNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ชื่อมูลนิธิ *',
                            hintText: 'เช่น มูลนิธิรักษ์สัตว์หัวหมาก',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: fLicenseCtrl,
                          decoration: const InputDecoration(
                            labelText: 'เลขที่ใบอนุญาต *',
                            hintText: 'เช่น มน.0123/2569',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: fAddressCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ที่ตั้งมูลนิธิ *',
                            hintText: 'เช่น แขวงหัวหมาก เขตบางกะปิ กรุงเทพฯ',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: fPhoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'เบอร์โทรติดต่อมูลนิธิ',
                            hintText: '02-xxx-xxxx หรือ 08x-xxx-xxxx',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await ImagePicker().pickImage(
                              source: ImageSource.gallery,
                              maxWidth: 1280,
                              imageQuality: 85,
                            );
                            if (picked != null) {
                              final b = await picked.readAsBytes();
                              setSheetState(() => docBytes = b);
                            }
                          },
                          icon: Icon(
                            docBytes != null
                                ? Icons.check_circle
                                : Icons.upload_file_outlined,
                            size: 18,
                          ),
                          label: Text(docBytes != null
                              ? 'แนบเอกสารใบอนุญาตแล้ว'
                              : 'แนบรูปเอกสารใบอนุญาต (ไม่บังคับ)'),
                        ),
                      ],
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeTrackColor: AppColors.green,
                        title: const Text(
                          'ตรวจสอบแล้วว่ามูลนิธิมีอยู่จริง / ใบอนุญาตผ่าน',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'เมื่อเปิดอนุมัติ บัญชีนี้จะสร้างประกาศหาบ้านในนามมูลนิธินี้ได้ทันที',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        value: approveLicense,
                        onChanged: (v) =>
                            setSheetState(() => approveLicense = v),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: saving
                            ? null
                            : () async {
                                final targetUser = selectedUser;
                                if (targetUser == null) return;

                                Foundation foundationToSave;
                                if (!createNewFoundation) {
                                  final existing = selectedFoundationId != null
                                      ? _store
                                          .foundationById(selectedFoundationId!)
                                      : null;
                                  if (existing == null) {
                                    showSnack(context, 'กรุณาเลือกมูลนิธิ');
                                    return;
                                  }
                                  foundationToSave = existing.copyWith(
                                    approved: approveLicense,
                                    createdByUid: targetUser.id,
                                  );
                                } else {
                                  if (fNameCtrl.text.trim().isEmpty ||
                                      fLicenseCtrl.text.trim().isEmpty ||
                                      fAddressCtrl.text.trim().isEmpty) {
                                    showSnack(context,
                                        'กรุณากรอกชื่อมูลนิธิ เลขที่ใบอนุญาต และที่ตั้ง');
                                    return;
                                  }
                                  foundationToSave = Foundation(
                                    id: _store.newId('f'),
                                    name: fNameCtrl.text.trim(),
                                    licenseNo: fLicenseCtrl.text.trim(),
                                    address: fAddressCtrl.text.trim(),
                                    email: targetUser.email,
                                    phone: fPhoneCtrl.text.trim(),
                                    location: _store.userLocation,
                                    approved: approveLicense,
                                    document: docBytes,
                                    createdByUid: targetUser.id,
                                  );
                                }

                                setSheetState(() => saving = true);
                                final err = await _store.grantFoundationAccess(
                                  user: targetUser,
                                  foundation: foundationToSave,
                                );
                                if (!ctx.mounted) return;
                                setSheetState(() => saving = false);
                                if (err != null) {
                                  showSnack(ctx, err);
                                  return;
                                }
                                Navigator.pop(ctx);
                                if (mounted) {
                                  showSnack(
                                    context,
                                    'ให้สิทธิ์บัญชีมูลนิธิแก่ ${targetUser.name} (${foundationToSave.name}) เรียบร้อยแล้ว',
                                  );
                                }
                              },
                        icon: saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.verified_outlined, size: 18),
                        label: const Text('ยืนยันและให้สิทธิ์บัญชีมูลนิธิ'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      fNameCtrl.dispose();
      fLicenseCtrl.dispose();
      fAddressCtrl.dispose();
      fPhoneCtrl.dispose();
    });
  }

  // ------------------------------------------------ 4. Adoption Management
  Widget _buildAdoptionManagement() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ประกาศหาบ้านทั้งหมด (${_store.adoptions.length} รายการ)',
          style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.brown),
        ),
        const SizedBox(height: 14),
        for (final a in _store.adoptions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Row(
                children: [
                  PhotoBox(
                      bytes: a.image,
                      imageUrl: a.imageUrl,
                      width: 52,
                      height: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${a.name} (${a.type.label} · ${a.breed})',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          '${a.age} · เพศ${a.sex} · ${_store.foundationById(a.foundationId)?.name ?? ''}',
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'ลบประกาศหาบ้าน',
                    icon: const Icon(Icons.delete_outline,
                        color: Color(0xFFD9534F)),
                    onPressed: () {
                      _store.removeAdoption(a.id);
                      showSnack(context, 'ลบประกาศหาบ้าน "${a.name}" แล้ว');
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCard({
    required IconData icon,
    required Color iconBg,
    required String title,
    required bool isDesktop,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEBE5D8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 18, color: AppColors.brown),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.brown,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _formLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Color(0xFF5A4D40),
        ),
      ),
    );
  }
}
