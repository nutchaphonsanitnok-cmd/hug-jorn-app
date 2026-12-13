import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/attribute_matching_service.dart';
import '../services/map_launcher.dart';
import '../services/phone_launcher.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';
import 'home_shell.dart';
import 'map_screen.dart' show distanceText;

/// หน้าหาบ้าน: สัตว์ที่รอครอบครัวใหม่ + Faceted Search (AND / OR / NOT ตามสไลด์บทที่ 2.5)
class AdoptionScreen extends StatefulWidget {
  const AdoptionScreen({super.key});

  @override
  State<AdoptionScreen> createState() => _AdoptionScreenState();
}

class _AdoptionScreenState extends State<AdoptionScreen> {
  final _store = AppStore.instance;
  AnimalType? _quickType; // null = ทั้งหมด
  bool _isGrid = true; // true = รูปใหญ่ (Grid), false = รายการ (List)
  AttributeFilter _advancedFilter = const AttributeFilter();

  void _openFacetedFilterSheet() {
    var sexChip =
        SexSelector.normalize(_advancedFilter.sex, defaultEmpty: true);
    var bodySize = _advancedFilter.bodySize;
    final coatColorCtrl = TextEditingController(
      text: _advancedFilter.coatColors.isNotEmpty
          ? _advancedFilter.coatColors.first
          : '',
    );
    var vaccinatedOnly = _advancedFilter.vaccinatedOnly;
    var sterilizedOnly = _advancedFilter.sterilizedOnly;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.82),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'ตัวกรองค้นหาน้อง',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _quickType = null;
                            _advancedFilter = const AttributeFilter();
                          });
                          Navigator.pop(ctx);
                        },
                        child: const Text('ล้างทั้งหมด'),
                      ),
                    ],
                  ),
                  const FieldLabel('เพศ'),
                  SexSelector(
                    selected: sexChip,
                    allowDeselect: true,
                    onChanged: (v) => setSheetState(() => sexChip = v),
                  ),
                  const FieldLabel('ขนาดลำตัว'),
                  BodySizeSelector(
                    selected: bodySize,
                    allowDeselect: true,
                    onChanged: (v) => setSheetState(() => bodySize = v),
                  ),
                  const FieldLabel('สีขน'),
                  TextField(
                    controller: coatColorCtrl,
                    decoration: const InputDecoration(
                      hintText: 'พิมพ์สีขนที่ต้องการ เช่น น้ำตาล, ขาว-ดำ, ส้ม',
                      isDense: true,
                    ),
                  ),
                  const FieldLabel('สุขภาพ'),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('ฉีดวัคซีนแล้ว'),
                        selected: vaccinatedOnly,
                        onSelected: (v) =>
                            setSheetState(() => vaccinatedOnly = v),
                      ),
                      FilterChip(
                        label: const Text('ทำหมันแล้ว'),
                        selected: sterilizedOnly,
                        onSelected: (v) =>
                            setSheetState(() => sterilizedOnly = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () {
                      final color = coatColorCtrl.text.trim();
                      setState(() {
                        _advancedFilter = AttributeFilter(
                          sex: SexSelector.resolve(sexChip),
                          bodySize: bodySize,
                          coatColors: color.isNotEmpty ? {color} : const {},
                          vaccinatedOnly: vaccinatedOnly,
                          sterilizedOnly: sterilizedOnly,
                          allowIncompleteData: true,
                        );
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('ใช้ตัวกรอง'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      coatColorCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final effectiveFilter = AttributeFilter(
            types: _quickType != null ? {_quickType!} : const {},
            sex: _advancedFilter.sex,
            bodySize: _advancedFilter.bodySize,
            coatColors: _advancedFilter.coatColors,
            vaccinatedOnly: _advancedFilter.vaccinatedOnly,
            sterilizedOnly: _advancedFilter.sterilizedOnly,
            allowIncompleteData: true,
          );

          final pets = _store.adoptions
              .where((p) => effectiveFilter.matches(
                    AnimalAttributes.fromAdoptionPet(p),
                    vaccinated: p.vaccinated,
                    sterilized: p.sterilized,
                  ))
              .toList()
            ..sort((a, b) => _store
                .distanceTo(a.location)
                .compareTo(_store.distanceTo(b.location)));

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, kNavBarSpace),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: ScreenHeader(
                        title: 'หาบ้าน', subtitle: 'สัตว์ที่รอครอบครัวใหม่'),
                  ),
                  ViewModeTogglePill(
                    isGrid: _isGrid,
                    onChanged: (v) => setState(() => _isGrid = v),
                  ),
                  const SizedBox(width: 6),
                  Badge(
                    isLabelVisible: _advancedFilter.activeFilterCount > 0,
                    label: Text('${_advancedFilter.activeFilterCount}'),
                    child: IconButton.filledTonal(
                      tooltip: 'ตัวกรองเพิ่มเติม',
                      onPressed: _openFacetedFilterSheet,
                      icon: const Icon(Icons.tune),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('ทั้งหมด'),
                    selected: _quickType == null,
                    onSelected: (_) => setState(() => _quickType = null),
                  ),
                  ChoiceChip(
                    label: const Text('สุนัข'),
                    selected: _quickType == AnimalType.dog,
                    onSelected: (_) =>
                        setState(() => _quickType = AnimalType.dog),
                  ),
                  ChoiceChip(
                    label: const Text('แมว'),
                    selected: _quickType == AnimalType.cat,
                    onSelected: (_) =>
                        setState(() => _quickType = AnimalType.cat),
                  ),
                  if (_advancedFilter.activeFilterCount > 0)
                    ActionChip(
                      avatar: const Icon(Icons.close, size: 15),
                      label: Text(
                          'ล้างตัวกรอง (${_advancedFilter.activeFilterCount})'),
                      onPressed: () => setState(
                          () => _advancedFilter = const AttributeFilter()),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (pets.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('ไม่พบประกาศหาบ้านตามเงื่อนไข')),
                )
              else if (_isGrid)
                for (final p in pets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _AdoptionCard(pet: p, isList: false),
                  )
              else
                for (final p in pets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _AdoptionCard(pet: p, isList: true),
                  ),
            ],
          );
        },
      ),
    );
  }
}

String _sexLabel(String raw) {
  final v = raw.trim();
  if (v == 'ผู้') return 'เพศผู้';
  if (v == 'เมีย') return 'เพศเมีย';
  return v;
}

List<Widget> _tags(AdoptionPet p) => [
      TagChip(p.age),
      if (p.sex.trim().isNotEmpty) TagChip(_sexLabel(p.sex)),
      if (p.bodySize.isNotEmpty)
        TagChip('ขนาด${p.bodySize}', color: const Color(0xFFD6E8ED)),
      if (p.coatColor.isNotEmpty)
        TagChip('สี${p.coatColor}', color: AppColors.yellow),
      if (p.vaccinated) const TagChip('ฉีดวัคซีนแล้ว'),
      if (p.sterilized) const TagChip('ทำหมันแล้ว'),
    ];

class _AdoptionCard extends StatelessWidget {
  const _AdoptionCard({required this.pet, this.isList = false});
  final AdoptionPet pet;
  final bool isList;

  void _openGallery(BuildContext context) {
    final f = AppStore.instance.foundationById(pet.foundationId);
    showFullScreenGallery(
      context,
      bytesList: pet.allImages,
      imageUrls: pet.allImageUrls,
      title: pet.name,
      subtitle:
          '${pet.typeLabel} · ${pet.breed} · ห่าง ${distanceText(pet.location)}',
      badges: [
        pet.age,
        if (pet.sex.trim().isNotEmpty) _sexLabel(pet.sex),
        if (pet.coatColor.isNotEmpty) 'สี${pet.coatColor}',
        if (pet.vaccinated) 'ฉีดวัคซีนแล้ว',
        if (pet.sterilized) 'ทำหมันแล้ว',
      ],
      description:
          'สุขภาพ: ${pet.health}${f != null ? ' · ดูแลโดย ${f.name}' : ''}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final photoCount = pet.allImages.isNotEmpty
        ? pet.allImages.length
        : pet.allImageUrls.length;

    if (isList) {
      return AppCard(
        onTap: () => _showDetail(context),
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            GestureDetector(
              onTap: photoCount > 0 ? () => _openGallery(context) : null,
              child: Stack(
                children: [
                  PhotoBox(
                    bytes: pet.primaryImage,
                    imageUrl: pet.primaryImageUrl,
                    width: 72,
                    height: 72,
                    radius: 12,
                  ),
                  if (photoCount > 1)
                    Positioned(
                      right: 4,
                      bottom: 4,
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          pet.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        distanceText(pet.location),
                        style: const TextStyle(
                          color: AppColors.berry,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '${pet.typeLabel} · ${pet.breed} · ${pet.age}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: _tags(pet).take(3).toList(),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return AppCard(
      onTap: () => _showDetail(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              GestureDetector(
                onTap: photoCount > 0 ? () => _openGallery(context) : null,
                child: PhotoBox(
                    bytes: pet.primaryImage,
                    imageUrl: pet.primaryImageUrl,
                    height: 180,
                    width: double.infinity),
              ),
              if (photoCount > 0)
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: GestureDetector(
                    onTap: () => _openGallery(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.fullscreen,
                              color: Colors.white, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            photoCount > 1 ? '$photoCount รูป · ดูเต็มจอ' : 'ดูเต็มจอ',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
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
                MultiPhotoCarousel(
                  bytesList: pet.allImages,
                  imageUrls: pet.allImageUrls,
                  height: 210,
                  radius: 16,
                  title: pet.name,
                  subtitle:
                      '${pet.typeLabel} · ${pet.breed} · ห่าง ${distanceText(pet.location)}',
                  badges: [
                    pet.age,
                    if (pet.sex.trim().isNotEmpty) _sexLabel(pet.sex),
                    if (pet.coatColor.isNotEmpty) 'สี${pet.coatColor}',
                    if (pet.vaccinated) 'ฉีดวัคซีนแล้ว',
                    if (pet.sterilized) 'ทำหมันแล้ว',
                  ],
                  description:
                      'ข้อมูลสุขภาพ: ${pet.health}${f != null ? ' · ดูแลโดย ${f.name}' : ''}',
                ),
                const SizedBox(height: 14),
                Text(pet.name,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w700)),
                Text('${pet.typeLabel} · ${pet.breed}',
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
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            foregroundColor: AppColors.brown,
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            openChatWithFoundation(
                              context,
                              f,
                              contextTitle: 'สอบถามรับเลี้ยง "${pet.name}"',
                            );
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
                            padding: const EdgeInsets.symmetric(horizontal: 8),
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
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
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
                          icon: const Icon(Icons.directions, size: 17),
                          label: const Text('นำทาง'),
                        ),
                      ),
                    ],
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
