import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'map_screen.dart' show distanceText;

/// หน้าหาบ้าน: สัตว์ที่รอครอบครัวใหม่
class AdoptionScreen extends StatefulWidget {
  const AdoptionScreen({super.key});

  @override
  State<AdoptionScreen> createState() => _AdoptionScreenState();
}

class _AdoptionScreenState extends State<AdoptionScreen> {
  final _store = AppStore.instance;
  AnimalType? _filter; // null = ทั้งหมด

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final pets = _store.adoptions
              .where((p) => _filter == null || p.type == _filter)
              .toList()
            ..sort((a, b) => _store
                .distanceTo(a.location)
                .compareTo(_store.distanceTo(b.location)));

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, kNavBarSpace),
            children: [
              const ScreenHeader(
                  title: 'หาบ้าน', subtitle: 'สัตว์ที่รอครอบครัวใหม่'),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('ทั้งหมด'),
                    selected: _filter == null,
                    onSelected: (_) => setState(() => _filter = null),
                  ),
                  ChoiceChip(
                    label: const Text('สุนัข'),
                    selected: _filter == AnimalType.dog,
                    onSelected: (_) =>
                        setState(() => _filter = AnimalType.dog),
                  ),
                  ChoiceChip(
                    label: const Text('แมว'),
                    selected: _filter == AnimalType.cat,
                    onSelected: (_) =>
                        setState(() => _filter = AnimalType.cat),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (pets.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('ยังไม่มีประกาศหาบ้าน')),
                ),
              for (final p in pets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _AdoptionCard(pet: p),
                ),
            ],
          );
        },
      ),
    );
  }
}

List<Widget> _tags(AdoptionPet p) => [
      TagChip(p.age),
      TagChip(p.sex),
      if (p.vaccinated) const TagChip('ฉีดวัคซีนแล้ว'),
      if (p.sterilized) const TagChip('ทำหมันแล้ว'),
    ];

class _AdoptionCard extends StatelessWidget {
  const _AdoptionCard({required this.pet});
  final AdoptionPet pet;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => _showDetail(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PhotoBox(
              bytes: pet.image,
              imageUrl: pet.imageUrl,
              height: 150,
              width: double.infinity),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(pet.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              Text(distanceText(pet.location),
                  style: const TextStyle(
                      color: AppColors.berry,
                      fontWeight: FontWeight.w600,
                      fontSize: 13)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: _tags(pet)),
        ],
      ),
    );
  }

  void _showDetail(BuildContext context) {
    final store = AppStore.instance;
    final f = store.foundationById(pet.foundationId);
    final requested = store.hasRequestedAdoption(pet.id);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PhotoBox(
                    bytes: pet.image,
                    imageUrl: pet.imageUrl,
                    height: 200,
                    width: double.infinity,
                    radius: 16),
                const SizedBox(height: 14),
                Text(pet.name,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w700)),
                Text('${pet.type.label} · ${pet.breed}',
                    style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: _tags(pet)),
                const SizedBox(height: 12),
                Text('ข้อมูลสุขภาพ: ${pet.health}'),
                if (f != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'ดูแลโดย ${f.name} (ห่าง ${distanceText(f.location)})',
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => MapLauncher.showNavigationSheet(
                          ctx,
                          title: f.name,
                          location: f.location,
                        ),
                        icon: const Icon(Icons.directions_outlined, size: 18),
                        label: const Text('นำทาง'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                if (f != null) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      foregroundColor: AppColors.brown,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => MapLauncher.showNavigationSheet(
                      ctx,
                      title: f.name,
                      location: f.location,
                    ),
                    icon: const Icon(Icons.directions),
                    label: const Text('นำทางไปมูลนิธิ (Google / Apple Maps)'),
                  ),
                  const SizedBox(height: 10),
                ],
                FilledButton.icon(
                  onPressed: requested
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _openAdoptionRequestDialog(context, f);
                        },
                  icon: Icon(requested ? Icons.check_circle : Icons.favorite),
                  label: Text(
                    requested ? 'ส่งคำขอรับเลี้ยงแล้ว' : 'สนใจรับเลี้ยง',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openAdoptionRequestDialog(BuildContext context, Foundation? f) {
    final store = AppStore.instance;
    final user = store.currentUser;
    showDialog<void>(
      context: context,
      builder: (ctx) => _AdoptionInquiryDialog(
        petName: pet.name,
        foundationName: f?.name ?? 'มูลนิธิผู้ดูแล',
        foundationEmail: f?.email ?? '',
        initialName: user?.name ?? '',
        initialPhone: user?.phone ?? '',
        onSubmit: (name, phone, note) async {
          final err = await store.submitAdoptionRequest(
            pet: pet,
            requesterName: name,
            phone: phone,
            note: note,
          );
          if (!context.mounted) return;
          if (err != null) {
            showSnack(context, err);
            return;
          }
          showSnack(
            context,
            'ส่งคำขอรับเลี้ยง "${pet.name}" แล้ว มูลนิธิจะติดต่อกลับ${f != null ? ' (${f.email})' : ''}',
          );
        },
      ),
    );
  }
}

class _AdoptionInquiryDialog extends StatefulWidget {
  const _AdoptionInquiryDialog({
    required this.petName,
    required this.foundationName,
    required this.foundationEmail,
    required this.initialName,
    required this.initialPhone,
    required this.onSubmit,
  });

  final String petName;
  final String foundationName;
  final String foundationEmail;
  final String initialName;
  final String initialPhone;
  final Future<void> Function(String name, String phone, String note) onSubmit;

  @override
  State<_AdoptionInquiryDialog> createState() => _AdoptionInquiryDialogState();
}

class _AdoptionInquiryDialogState extends State<_AdoptionInquiryDialog> {
  late final _nameCtrl = TextEditingController(text: widget.initialName);
  late final _phoneCtrl = TextEditingController(text: widget.initialPhone);
  final _noteCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.cream,
      title: Text('สนใจรับเลี้ยง "${widget.petName}"'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ส่งข้อมูลติดต่อถึง ${widget.foundationName}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'ชื่อผู้ขอรับเลี้ยง *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'เบอร์โทรติดต่อกลับ *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'ข้อความเพิ่มเติม (เช่น สภาพที่อยู่อาศัย)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('ยกเลิก'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(110, 42)),
          onPressed: _submitting
              ? null
              : () async {
                  final digits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                  if (_nameCtrl.text.trim().isEmpty || digits.length < 9) {
                    showSnack(context, 'กรุณากรอกชื่อและเบอร์โทรที่ถูกต้อง');
                    return;
                  }
                  setState(() => _submitting = true);
                  await widget.onSubmit(
                    _nameCtrl.text.trim(),
                    _phoneCtrl.text.trim(),
                    _noteCtrl.text.trim(),
                  );
                  if (context.mounted) Navigator.pop(context);
                },
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('ส่งคำขอ'),
        ),
      ],
    );
  }
}
