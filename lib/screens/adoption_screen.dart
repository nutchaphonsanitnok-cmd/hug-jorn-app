import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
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
              bytes: pet.image, height: 150, width: double.infinity),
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
    final f = AppStore.instance.foundationById(pet.foundationId);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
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
              PhotoBox(
                  bytes: pet.image,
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
                const SizedBox(height: 4),
                Text('ดูแลโดย ${f.name} (ห่าง ${distanceText(f.location)})'),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  showSnack(context,
                      'ส่งความสนใจแล้ว มูลนิธิจะติดต่อกลับ${f != null ? ' (${f.email})' : ''}');
                },
                icon: const Icon(Icons.favorite),
                label: const Text('สนใจรับเลี้ยง'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
