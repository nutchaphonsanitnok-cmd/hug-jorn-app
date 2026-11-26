import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// หน้า Admin Web Portal ตรงตามดีไซน์ล่าสุด
class AdminPortalScreen extends StatefulWidget {
  const AdminPortalScreen({super.key});

  @override
  State<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends State<AdminPortalScreen> {
  final _store = AppStore.instance;
  int _selectedMenu = 1; // 1 = จัดการข้อมูลมูลนิธิ
  bool _isAddingFoundation = true; // แสดงหน้าฟอร์มตามรูป

  // Form Controllers
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  Uint8List? _uploadedDoc;
  String? _docFileName;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _licenseCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  void _resetForm() {
    _formKey.currentState?.reset();
    _nameCtrl.clear();
    _addressCtrl.clear();
    _licenseCtrl.clear();
    _emailCtrl.clear();
    setState(() {
      _uploadedDoc = null;
      _docFileName = null;
    });
  }

  void _saveFoundation() {
    if (!_formKey.currentState!.validate()) return;
    if (_uploadedDoc == null) {
      showSnack(context, 'กรุณาแนบเอกสารสำคัญ (ใบอนุญาต)');
      return;
    }

    final f = Foundation(
      id: _store.newId('f'),
      name: _nameCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      licenseNo: _licenseCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      location: _store.userLocation,
      approved: true,
      document: _uploadedDoc,
    );

    final error = _store.saveFoundation(f);
    if (error != null) {
      showSnack(context, error);
      return;
    }

    showSnack(context, 'บันทึกข้อมูลมูลนิธิเรียบร้อยแล้ว');
    _resetForm();
    setState(() => _isAddingFoundation = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFAF6),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopNavbar(),
            const Divider(height: 1, color: Color(0xFFEFE8DC)),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSidebar(),
                  const VerticalDivider(width: 1, color: Color(0xFFEFE8DC)),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 28, vertical: 24),
                      child: _isAddingFoundation
                          ? _buildAddFoundationForm()
                          : _buildFoundationList(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Top Navbar
  Widget _buildTopNavbar() {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      color: Colors.white,
      child: Row(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'กลับไปหน้าแอพ',
                icon: const Icon(Icons.arrow_back, color: AppColors.brown),
                onPressed: () => Navigator.pop(context),
              ),
              const SizedBox(width: 4),
              // HUG JORN Logo
              RichText(
                text: const TextSpan(
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                  children: [
                    TextSpan(
                        text: 'HUG ',
                        style: TextStyle(color: Color(0xFFE5A84B))), // Warm orange
                    TextSpan(
                        text: 'J',
                        style: TextStyle(color: Color(0xFFE5884B))), // Coral orange
                    TextSpan(
                        text: 'O',
                        style: TextStyle(color: Color(0xFF8DA3A6))), // Paw muted teal
                    TextSpan(
                        text: 'RN',
                        style: TextStyle(color: Color(0xFF90B54C))), // Leaf green
                  ],
                ),
              ),
            ],
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.notifications_none_outlined,
                color: AppColors.brown),
            onPressed: () {},
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F3EB),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFFE3A4BD),
                  child: Icon(Icons.person, size: 16, color: Colors.white),
                ),
                SizedBox(width: 8),
                Text('Admin',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.brown,
                        fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- Sidebar
  Widget _buildSidebar() {
    return Container(
      width: 220,
      color: const Color(0xFFFAF7F0),
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              'เมนูหลัก',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF8A7B6C),
              ),
            ),
          ),
          const SizedBox(height: 6),
          _sidebarItem(0, Icons.grid_view_outlined, 'แดชบอร์ด'),
          _sidebarItem(1, Icons.account_balance_outlined, 'จัดการข้อมูลมูลนิธิ',
              onTap: () {
            setState(() {
              _selectedMenu = 1;
              _isAddingFoundation = true;
            });
          }),
          _sidebarItem(2, Icons.pets_outlined, 'จัดการข้อมูลสัตว์'),
          _sidebarItem(3, Icons.people_outline, 'จัดการผู้ใช้งาน'),
          _sidebarItem(4, Icons.home_outlined, 'ประกาศหาบ้าน'),
          const Spacer(),
          const Divider(color: Color(0xFFE8E0D2)),
          ListTile(
            dense: true,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            leading: const Icon(Icons.logout, size: 20, color: Color(0xFF8A7B6C)),
            title: const Text('ออกจากระบบ',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF8A7B6C))),
            onTap: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _sidebarItem(int index, IconData icon, String title,
      {VoidCallback? onTap}) {
    final isSelected = _selectedMenu == index;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFE2EAC7) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListTile(
        dense: true,
        onTap: () {
          setState(() => _selectedMenu = index);
          onTap?.call();
        },
        leading: Icon(icon,
            size: 20,
            color: isSelected ? AppColors.brown : const Color(0xFF6F6052)),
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

  // ------------------------------------------------------- Add Foundation Form
  Widget _buildAddFoundationForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Breadcrumbs
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => _isAddingFoundation = false),
                child: const Text('จัดการข้อมูลมูลนิธิ',
                    style: TextStyle(color: Color(0xFF8A7B6C), fontSize: 13)),
              ),
              const Text(' / เพิ่มข้อมูล',
                  style: TextStyle(
                      color: AppColors.brown,
                      fontWeight: FontWeight.w600,
                      fontSize: 13)),
            ],
          ),
          const SizedBox(height: 12),
          // Title + Back
          Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.arrow_back, size: 20),
                onPressed: () => setState(() => _isAddingFoundation = false),
              ),
              const Text(
                'เพิ่มข้อมูลมูลนิธิสัตว์จรจัด',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.brown),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(left: 40, bottom: 20),
            child: Text(
              'กรอกรายละเอียดเพื่อเพิ่มมูลนิธิเข้าสู่ระบบ',
              style: TextStyle(color: Color(0xFF8A7B6C), fontSize: 13),
            ),
          ),

          // Card 1: ข้อมูลมูลนิธิ
          _buildCard(
            icon: Icons.account_balance_outlined,
            iconBg: const Color(0xFFE2EAC7),
            title: 'ข้อมูลมูลนิธิ',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _formLabel('ชื่อมูลนิธิ *'),
                TextFormField(
                  controller: _nameCtrl,
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'กรุณากรอกชื่อมูลนิธิ' : null,
                  decoration: const InputDecoration(hintText: 'กรอกชื่อมูลนิธิ'),
                ),
                _formLabel('ที่อยู่มูลนิธิ *'),
                TextFormField(
                  controller: _addressCtrl,
                  maxLines: 3,
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'กรุณากรอกที่อยู่มูลนิธิ' : null,
                  decoration: const InputDecoration(hintText: 'กรอกที่อยู่มูลนิธิ'),
                ),
                _formLabel('เลขที่ใบอนุญาต *'),
                TextFormField(
                  controller: _licenseCtrl,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'กรุณากรอกเลขที่ใบอนุญาต'
                      : null,
                  decoration: const InputDecoration(hintText: 'กรอกเลขที่ใบอนุญาต'),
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
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Card 2: เอกสารประกอบ
          _buildCard(
            icon: Icons.description_outlined,
            iconBg: const Color(0xFFD6E8ED),
            title: 'เอกสารประกอบ',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _formLabel('แนบเอกสารสำคัญ *'),
                _buildUploadBox(),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Hint note
          const Row(
            children: [
              Icon(Icons.info_outline, size: 16, color: Color(0xFF8A7B6C)),
              SizedBox(width: 6),
              Text(
                'กรุณากรอกข้อมูลที่มีเครื่องหมาย * ให้ครบถ้วน',
                style: TextStyle(fontSize: 12, color: Color(0xFF8A7B6C)),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Action Buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(110, 46),
                  foregroundColor: AppColors.brown,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFE2DACE)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _resetForm,
                child: const Text('ยกเลิก',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(140, 46),
                  backgroundColor: const Color(0xFFBED37F),
                  foregroundColor: AppColors.brown,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _saveFoundation,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('บันทึกข้อมูล',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- Upload Box UI
  Widget _buildUploadBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FCFD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFAFD7DF),
          width: 1.5,
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFE7F3F6),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.cloud_upload_outlined,
                color: Color(0xFF5BA4B5), size: 32),
          ),
          const SizedBox(height: 12),
          Text(
            _docFileName ?? 'ลากและวางไฟล์ที่นี่ หรือเลือกไฟล์จากอุปกรณ์',
            style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF5C6B73),
                fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(130, 36),
              backgroundColor: const Color(0xFFD9ECF0),
              foregroundColor: const Color(0xFF2C6E7E),
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              // จำลองการเลือกไฟล์เอกสารใบอนุญาต
              setState(() {
                _uploadedDoc = Uint8List.fromList([1, 2, 3, 4]);
                _docFileName = 'ใบอนุญาตมูลนิธิ_2569.pdf';
              });
              showSnack(context, 'เลือกไฟล์: ใบอนุญาตมูลนิธิ_2569.pdf');
            },
            child: const Text('เลือกไฟล์เอกสาร',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          const Text('PDF, JPG, PNG',
              style: TextStyle(fontSize: 12, color: Color(0xFF9AA7AD))),
        ],
      ),
    );
  }

  // -------------------------------------------------------- List Foundations
  Widget _buildFoundationList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'รายชื่อมูลนิธิในระบบ',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.brown),
            ),
            const Spacer(),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFBED37F),
                foregroundColor: AppColors.brown,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => setState(() => _isAddingFoundation = true),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('เพิ่มข้อมูลใหม่',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (final f in _store.foundations)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2EAC7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.account_balance_outlined,
                      color: AppColors.brown),
                ),
                title: Text(f.name,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                    'เลขที่ใบอนุญาต: ${f.licenseNo} · อีเมล: ${f.email}\nที่อยู่: ${f.address}'),
                trailing: TagChip(
                  f.approved ? 'อนุมัติแล้ว' : 'รอตรวจสอบ',
                  color: f.approved ? const Color(0xFFBED37F) : AppColors.yellow,
                ),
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
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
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
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.brown,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _formLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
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
