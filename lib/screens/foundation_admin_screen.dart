import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// UC4: ผู้ดูแลระบบจัดการข้อมูลมูลนิธิ
class FoundationAdminScreen extends StatelessWidget {
  const FoundationAdminScreen({super.key});

  void _openForm(BuildContext context, [Foundation? f]) {
    Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => FoundationFormScreen(existing: f)));
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('จัดการข้อมูลมูลนิธิ')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.pink,
        foregroundColor: AppColors.brown,
        onPressed: () => _openForm(context),
        icon: const Icon(Icons.add),
        label: const Text('เพิ่มข้อมูลใหม่'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            for (final f in store.foundations)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  onTap: () => _openForm(context, f),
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
                                style: const TextStyle(fontSize: 12)),
                            Text(f.email,
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.muted)),
                            const SizedBox(height: 6),
                            TagChip(
                              f.approved ? 'อนุมัติแล้ว' : 'รอตรวจสอบ',
                              color: f.approved
                                  ? AppColors.green.withValues(alpha: 0.5)
                                  : AppColors.yellow,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'นำทางไปมูลนิธิ',
                        icon: const Icon(Icons.directions_outlined,
                            color: AppColors.brown),
                        onPressed: () => MapLauncher.showNavigationSheet(
                          context,
                          title: f.name,
                          location: f.location,
                        ),
                      ),
                      Switch(
                        value: f.approved,
                        activeTrackColor: AppColors.green,
                        onChanged: (v) async {
                          final err =
                              await store.setFoundationApproved(f.id, v);
                          if (err != null && context.mounted) {
                            showSnack(context, err);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class FoundationFormScreen extends StatefulWidget {
  const FoundationFormScreen({super.key, this.existing});
  final Foundation? existing;

  @override
  State<FoundationFormScreen> createState() => _FoundationFormScreenState();
}

class _FoundationFormScreenState extends State<FoundationFormScreen> {
  final _store = AppStore.instance;
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _address = TextEditingController(text: widget.existing?.address);
  late final _license =
      TextEditingController(text: widget.existing?.licenseNo);
  late final _email = TextEditingController(text: widget.existing?.email);
  late final _lat = TextEditingController(
      text: (widget.existing?.location ?? _store.userLocation)
          .latitude
          .toStringAsFixed(5));
  late final _lng = TextEditingController(
      text: (widget.existing?.location ?? _store.userLocation)
          .longitude
          .toStringAsFixed(5));
  late Uint8List? _document = widget.existing?.document;
  late bool _approved = widget.existing?.approved ?? true;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _address, _license, _email, _lat, _lng]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'กรุณากรอกข้อมูล' : null;

  String? _coord(String? v, double min, double max) {
    final d = double.tryParse(v?.trim() ?? '');
    if (d == null || d < min || d > max) return 'พิกัดไม่ถูกต้อง';
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    final f = Foundation(
      id: widget.existing?.id ?? _store.newId('f'),
      name: _name.text.trim(),
      address: _address.text.trim(),
      licenseNo: _license.text.trim(),
      email: _email.text.trim(),
      location: LatLng(double.parse(_lat.text), double.parse(_lng.text)),
      approved: _approved,
      document: _document,
      documentUrl: widget.existing?.documentUrl,
    );
    final error = await _store.saveFoundation(f);
    if (!mounted) return;
    setState(() => _saving = false);

    if (error != null) {
      showSnack(context, error);
      return;
    }
    showSnack(context, 'บันทึกข้อมูลสำเร็จ');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(
              widget.existing == null ? 'เพิ่มข้อมูลมูลนิธิ' : 'แก้ไขข้อมูลมูลนิธิ')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            const FieldLabel('ชื่อมูลนิธิ *'),
            TextFormField(controller: _name, validator: _required),
            const FieldLabel('ที่อยู่ *'),
            TextFormField(
                controller: _address, validator: _required, maxLines: 2),
            const FieldLabel('เลขที่ใบอนุญาต *'),
            TextFormField(controller: _license, validator: _required),
            const FieldLabel('อีเมล *'),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              validator: (v) {
                final ok = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$')
                    .hasMatch(v?.trim() ?? '');
                return ok ? null : 'รูปแบบอีเมลไม่ถูกต้อง';
              },
            ),
            const FieldLabel('พิกัดที่ตั้ง (ใช้คำนวณมูลนิธิที่ใกล้ที่สุด)'),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _lat,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    decoration: const InputDecoration(labelText: 'ละติจูด'),
                    validator: (v) => _coord(v, -90, 90),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _lng,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    decoration: const InputDecoration(labelText: 'ลองจิจูด'),
                    validator: (v) => _coord(v, -180, 180),
                  ),
                ),
              ],
            ),
            const FieldLabel('แนบเอกสารสำคัญ (เช่น ใบอนุญาต)'),
            ImagePickBox(
              bytes: _document,
              height: 120,
              label: 'แนบรูปเอกสาร',
              onPicked: (b) => setState(() => _document = b),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeTrackColor: AppColors.green,
              title: const Text('อนุมัติให้ใช้งานฟังก์ชันประกาศหาบ้าน'),
              value: _approved,
              onChanged: (v) => setState(() => _approved = v),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  : const Text('บันทึกข้อมูล'),
            ),
          ],
        ),
      ),
    );
  }
}
