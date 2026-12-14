import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// เปิดห้องสนทนากับมูลนิธิ (เรียกใช้ได้จากหน้าแผนที่ / หาบ้าน / โปรไฟล์)
Future<void> openChatWithFoundation(
  BuildContext context,
  Foundation foundation, {
  String? contextTitle,
}) async {
  final result = await AppStore.instance.openFoundationChat(
    foundation,
    contextTitle: contextTitle,
  );
  if (!context.mounted) return;
  if (result.error != null || result.room == null) {
    showSnack(context, result.error ?? 'ไม่สามารถเปิดห้องสนทนาได้');
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ChatRoomScreen(room: result.room!)),
  );
}

/// เปิดห้องสนทนาโดยตรงกับผู้ใช้งานคนอื่น (เช่น เจ้าของประกาศสัตว์หาย)
Future<void> openChatWithUser(
  BuildContext context, {
  required String peerUid,
  required String peerName,
  String subtitle = 'สนทนาระหว่างผู้ใช้งาน',
}) async {
  final result = await AppStore.instance.openDirectChat(
    peerUid: peerUid,
    peerName: peerName,
    subtitle: subtitle,
  );
  if (!context.mounted) return;
  if (result.error != null || result.room == null) {
    showSnack(context, result.error ?? 'ไม่สามารถเปิดห้องสนทนาได้');
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ChatRoomScreen(room: result.room!)),
  );
}

/// หน้ากล่องข้อความรวมห้องสนทนา (สื่อสารระหว่างผู้ใช้และมูลนิธิ — สไลด์บทที่ 1)
class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('กล่องข้อความ / แชทประสานงาน')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final rooms = store.chatRooms;
          if (rooms.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chat_bubble_outline,
                        size: 56,
                        color: AppColors.muted.withValues(alpha: 0.45)),
                    const SizedBox(height: 12),
                    const Text(
                      'ยังไม่มีประวัติการสนทนา',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brown,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'คุณสามารถเริ่มแชทประสานงานกับมูลนิธิได้จากหน้าแผนที่ หน้าหาบ้าน หรือหน้าโปรไฟล์',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            itemCount: rooms.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final r = rooms[i];
              final isFoundation = r.roomType == 'foundation';
              return AppCard(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ChatRoomScreen(room: r)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: isFoundation
                          ? const Color(0xFFE3F2FD)
                          : AppColors.pink.withValues(alpha: 0.4),
                      child: Icon(
                        isFoundation
                            ? Icons.home_work_outlined
                            : Icons.person_outline,
                        color: isFoundation
                            ? const Color(0xFF1A73E8)
                            : AppColors.brown,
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
                                  r.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15),
                                ),
                              ),
                              Text(
                                timeAgo(r.lastMessageAt),
                                style: const TextStyle(
                                    fontSize: 11, color: AppColors.muted),
                              ),
                            ],
                          ),
                          if (r.subtitle.isNotEmpty)
                            Text(
                              r.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11.5, color: AppColors.berry),
                            ),
                          const SizedBox(height: 2),
                          Text(
                            r.lastMessage.isEmpty
                                ? 'แตะเพื่อส่งข้อความ'
                                : r.lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.muted),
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

/// หน้าห้องแชทแบบ Real-time
class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({super.key, required this.room});
  final ChatRoom room;

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _store = AppStore.instance;
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _sending = false;

  static const _quickReplies = [
    'ขอประสานงานช่วยเหลือสัตว์จรจัดในพื้นที่ครับ/ค่ะ',
    'สอบถามข้อมูลการรับเลี้ยงเพิ่มเติมครับ/ค่ะ',
    'พบสัตว์ที่มีลักษณะคล้ายประกาศของคุณครับ/ค่ะ',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _ctrl.text).trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    if (preset == null) _ctrl.clear();
    final err = await _store.sendChatMessage(widget.room.id, text);
    if (!mounted) return;
    setState(() => _sending = false);

    if (err != null) {
      showSnack(context, err);
    } else if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final myUid = _store.currentUser?.id ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.room.title, style: const TextStyle(fontSize: 16)),
            if (widget.room.subtitle.isNotEmpty)
              Text(
                widget.room.subtitle,
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: _store.chatMessagesStream(widget.room.id),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'ไม่สามารถโหลดข้อความแชทได้: ${snap.error}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting &&
                    !snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final messages = snap.data ?? const [];
                if (messages.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'เริ่มส่งข้อความประสานงานได้เลย',
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppColors.brown),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final q in _quickReplies)
                                ActionChip(
                                  label: Text(q,
                                      style: const TextStyle(fontSize: 12)),
                                  onPressed: () => _send(q),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[i];
                    final isMe = m.senderUid == myUid;
                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.76,
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isMe
                              ? const Color(0xFFBED37F)
                              : Colors.white,
                          border: isMe
                              ? null
                              : Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(16),
                            topRight: const Radius.circular(16),
                            bottomLeft: Radius.circular(isMe ? 16 : 4),
                            bottomRight: Radius.circular(isMe ? 4 : 16),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: isMe
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            if (!isMe)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  m.senderName,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.berry,
                                  ),
                                ),
                              ),
                            Text(
                              m.text,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.brown,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              timeAgo(m.createdAt),
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'พิมพ์ข้อความประสานงาน...',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.pink,
                      foregroundColor: AppColors.brown,
                    ),
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
