import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/similarity_service.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'add_lost_pet_screen.dart';
import 'lost_pet_detail_screen.dart';

/// หน้าตามหาสัตว์หาย: อัปโหลดรูปเพื่อค้นหาจากภาพ
class LostPetScreen extends StatefulWidget {
  const LostPetScreen({super.key});

  @override
  State<LostPetScreen> createState() => _LostPetScreenState();
}

class _Match {
  _Match(this.pet, this.score);
  final LostPet pet;
  final double score;
}

class _LostPetScreenState extends State<LostPetScreen> {
  final _store = AppStore.instance;
  final _signatureCache = <String, ImageSignature?>{};
  Uint8List? _query;
  bool _searching = false;
  List<_Match>? _results;

  Future<ImageSignature?> _signatureOf(LostPet p) async {
    if (_signatureCache.containsKey(p.id)) return _signatureCache[p.id];
    // 1. ใช้ลายเซ็นภาพที่คำนวณและบันทึกไว้ใน Firestore ก่อน (เร็วที่สุดและไม่ติด CORS)
    final fromFirestore = ImageSignature.fromMap(p.signatureData);
    if (fromFirestore != null) {
      return _signatureCache[p.id] = fromFirestore;
    }
    // 2. ใช้ bytes ในเครื่องหรือ decode จาก data URI
    final img = p.primaryImage ?? decodeDataUri(p.primaryImageUrl);
    final sig = img != null
        ? await compute(SimilarityService.fromBytes, img)
        : SimilarityService.fromColor(p.seedColor);
    return _signatureCache[p.id] = sig;
  }

  Future<void> _search() async {
    final q = _query;
    if (q == null) return;
    setState(() => _searching = true);

    final qSig = await compute(SimilarityService.fromBytes, q);
    if (qSig == null) {
      if (mounted) {
        setState(() => _searching = false);
        showSnack(context, 'ไม่สามารถอ่านไฟล์รูปภาพได้');
      }
      return;
    }

    final matches = <_Match>[];
    for (final p in _store.lostPets) {
      final s = await _signatureOf(p);
      if (s != null) matches.add(_Match(p, SimilarityService.compare(qSig, s)));
    }
    matches.sort((a, b) => b.score.compareTo(a.score));

    if (!mounted) return;
    setState(() {
      _results = matches;
      _searching = false;
    });
  }

  void _openLostPetForm() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const AddLostPetScreen(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final showingResults = _results != null;
          final items = showingResults
              ? _results!
              : [for (final p in _store.lostPets) _Match(p, -1)];

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, kNavBarSpace),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: ScreenHeader(
                      title: 'ตามหาสัตว์หาย',
                      subtitle: 'อัปโหลดรูปเพื่อค้นหาจากภาพ',
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'เพิ่มข้อมูลสัตว์หาย',
                    onPressed: _openLostPetForm,
                    icon: const Icon(Icons.campaign_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // แบนเนอร์เพิ่มข้อมูลสัตว์หาย
              AppCard(
                onTap: _openLostPetForm,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF3D0DC),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.campaign, color: AppColors.berry, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('เพิ่มข้อมูลสัตว์หาย / สร้างประกาศ',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          Text('กรอกรายละเอียดเพื่อสร้างประกาศตามหาน้อง',
                              style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.muted),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ImagePickBox(
                bytes: _query,
                height: 110,
                onPicked: (b) => setState(() {
                  _query = b;
                  _results = null;
                }),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _query == null || _searching ? null : _search,
                child: _searching
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text('ค้นหาจากภาพ'),
              ),
              const SizedBox(height: 20),
              Text(showingResults ? 'ผลการค้นหา' : 'ประกาศสัตว์หายล่าสุด',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('ยังไม่มีประกาศ')),
                ),
              for (final m in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _LostPetTile(match: m),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LostPetTile extends StatelessWidget {
  const _LostPetTile({required this.match});
  final _Match match;

  Color _badgeColor(int pct) {
    if (pct >= 85) return AppColors.green;
    if (pct >= 70) return AppColors.yellow;
    return AppColors.pink;
  }

  @override
  Widget build(BuildContext context) {
    final p = match.pet;
    final pct = (match.score * 100).round();
    return AppCard(
      onTap: () => _showDetail(context, p),
      child: Row(
        children: [
          PhotoBox(
              bytes: p.primaryImage,
              imageUrl: p.primaryImageUrl,
              width: 52,
              height: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('พบที่ ${p.lastSeenPlace} · ${thaiDate(p.lostAt)}',
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          if (match.score >= 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _badgeColor(pct),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('$pct%',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13)),
            ),
        ],
      ),
    );
  }

  void _showDetail(BuildContext context, LostPet p) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LostPetDetailScreen(pet: p)),
    );
  }
}
