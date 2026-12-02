import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_store.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// หน้าดูคำขอรับเลี้ยงสัตว์จรจัดจากผู้ใช้งาน (สำหรับเจ้าหน้าที่มูลนิธิ / แอดมิน)
/// รองรับขอบเขตการศึกษา บทที่ 1.3
class AdoptionRequestsScreen extends StatelessWidget {
  const AdoptionRequestsScreen({super.key});

  Future<void> _call(BuildContext context, String phone) async {
    final clean = phone.replaceAll(RegExp(r'\D'), '');
    final uri = Uri.parse('tel:$clean');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else if (context.mounted) {
        showSnack(context, 'เบอร์ติดต่อผู้ขอรับเลี้ยง: $phone');
      }
    } catch (_) {
      if (context.mounted) {
        showSnack(context, 'เบอร์ติดต่อผู้ขอรับเลี้ยง: $phone');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('คำขอรับเลี้ยงสัตว์จากผู้ใช้')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final requests = store.adoptionRequests;
          if (requests.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'ยังไม่มีคำขอรับเลี้ยงเข้ามาในระบบ',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            itemCount: requests.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final r = requests[i];
              final f = store.foundationById(r.foundationId);
              final statusColor = switch (r.status) {
                'approved' => AppColors.green,
                'rejected' => AppColors.pink,
                _ => AppColors.yellow,
              };

              return AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'ขอรับเลี้ยง "${r.petName}"',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TagChip(r.statusLabel, color: statusColor),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('ผู้ขอรับเลี้ยง: ${r.requesterName}'),
                    Text('เบอร์โทร: ${r.phone}',
                        style: const TextStyle(color: AppColors.muted)),
                    if (f != null)
                      Text('มูลนิธิ: ${f.name}',
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.muted)),
                    if (r.note.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('ข้อความเพิ่มเติม: ${r.note}',
                          style: const TextStyle(fontSize: 13)),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      'ส่งคำขอเมื่อ ${thaiDate(r.createdAt)}',
                      style:
                          const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _call(context, r.phone),
                          icon: const Icon(Icons.phone_outlined, size: 16),
                          label: const Text('โทรติดต่อ'),
                        ),
                        if (r.status != 'approved')
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(100, 38),
                              backgroundColor: AppColors.green,
                              foregroundColor: AppColors.brown,
                            ),
                            onPressed: () async {
                              final err =
                                  await store.updateAdoptionRequestStatus(
                                      r.id, 'approved');
                              if (context.mounted) {
                                showSnack(context,
                                    err ?? 'อนุมัติคำขอรับเลี้ยงแล้ว');
                              }
                            },
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('อนุมัติ'),
                          ),
                        if (r.status != 'rejected')
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFD9534F),
                            ),
                            onPressed: () async {
                              final err =
                                  await store.updateAdoptionRequestStatus(
                                      r.id, 'rejected');
                              if (context.mounted) {
                                showSnack(context,
                                    err ?? 'ปฏิเสธคำขอรับเลี้ยงแล้ว');
                              }
                            },
                            icon: const Icon(Icons.close, size: 16),
                            label: const Text('ปฏิเสธ'),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
