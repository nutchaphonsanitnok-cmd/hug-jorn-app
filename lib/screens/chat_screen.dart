import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/geocoding_service.dart';
import '../services/location_service.dart';
import '../services/map_launcher.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/map_style.dart';
import 'report_screen.dart';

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
  Uint8List? _pendingImage;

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

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _ctrl.text).trim();
    final image = preset == null ? _pendingImage : null;
    if ((text.isEmpty && image == null) || _sending) return;

    setState(() {
      _sending = true;
      if (preset == null) {
        _ctrl.clear();
        _pendingImage = null;
      }
    });
    final err = await _store.sendChatMessage(
      widget.room.id,
      text,
      imageBytes: image,
    );
    if (!mounted) return;
    setState(() => _sending = false);

    if (err != null) {
      if (image != null) {
        setState(() => _pendingImage = image);
      }
      showSnack(context, err);
    } else {
      _scrollToBottom();
    }
  }

  Future<void> _pickImage() async {
    if (_sending) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined,
                  color: AppColors.brown),
              title: const Text('ถ่ายรูป'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.brown),
              title: const Text('เลือกจากคลังภาพ'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null) return;

    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _pendingImage = bytes);
    } catch (_) {
      if (mounted) {
        showSnack(context, 'ไม่สามารถเลือกรูปภาพได้ กรุณาลองใหม่');
      }
    }
  }

  Future<void> _pickAndSendLocation() async {
    if (_sending) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.my_location, color: Color(0xFF1A73E8)),
              title: const Text('ส่งตำแหน่งปัจจุบันของฉัน'),
              subtitle: const Text('ระบุพิกัด GPS ปัจจุบันแล้วส่งทันที'),
              onTap: () => Navigator.pop(ctx, 'current'),
            ),
            ListTile(
              leading:
                  const Icon(Icons.map_outlined, color: Color(0xFF00B14F)),
              title: const Text('เลือกตำแหน่งบนแผนที่'),
              subtitle: const Text('ลากเลื่อนปักหมุดหรือค้นหาชื่อสถานที่'),
              onTap: () => Navigator.pop(ctx, 'pick'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    LatLng? chosenPoint;
    String label = '';

    if (choice == 'current') {
      setState(() => _sending = true);
      final loc = await LocationService.current();
      if (!mounted) return;
      if (loc == null) {
        setState(() => _sending = false);
        showSnack(context,
            'ไม่สามารถระบุพิกัด GPS ได้ ลองเลือก "เลือกตำแหน่งบนแผนที่" แทนครับ');
        return;
      }
      _store.setUserLocation(loc);
      chosenPoint = loc;
      final place = await GeocodingService.reverseGeocode(loc);
      if (!mounted) return;
      if (place != null) {
        label = place.subtitle.isNotEmpty
            ? '${place.title} · ${place.subtitle}'
            : place.title;
      }
    } else if (choice == 'pick') {
      final result = await Navigator.of(context)
          .push<({LatLng pin, PlaceSuggestion? place})>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => FullScreenLocationPickerPage(
            initialPin: _store.userLocation,
          ),
        ),
      );
      if (result == null || !mounted) return;
      chosenPoint = result.pin;
      if (result.place != null) {
        final pl = result.place!;
        label =
            pl.subtitle.isNotEmpty ? '${pl.title} · ${pl.subtitle}' : pl.title;
      } else {
        setState(() => _sending = true);
        final place = await GeocodingService.reverseGeocode(result.pin);
        if (!mounted) return;
        if (place != null) {
          label = place.subtitle.isNotEmpty
              ? '${place.title} · ${place.subtitle}'
              : place.title;
        }
      }
    }

    if (chosenPoint == null || !mounted) {
      setState(() => _sending = false);
      return;
    }

    setState(() => _sending = true);
    final err = await _store.sendChatMessage(
      widget.room.id,
      '',
      location: chosenPoint,
      locationLabel: label,
    );
    if (!mounted) return;
    setState(() => _sending = false);

    if (err != null) {
      showSnack(context, err);
    } else {
      _scrollToBottom();
    }
  }

  void _openImageViewer(String imageUrl) {
    final decoded = decodeDataUri(imageUrl);
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Center(
                child: decoded != null
                    ? Image.memory(decoded, fit: BoxFit.contain)
                    : Image.network(imageUrl, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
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
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  m.senderName,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.berry,
                                  ),
                                ),
                              ),
                            if (m.hasImage) ...[
                              GestureDetector(
                                onTap: () => _openImageViewer(m.imageUrl),
                                child: PhotoBox(
                                  imageUrl: m.imageUrl,
                                  width: 220,
                                  height: 175,
                                  radius: 12,
                                ),
                              ),
                              if (m.displayText.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    m.displayText,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: AppColors.brown,
                                    ),
                                  ),
                                ),
                            ] else if (m.hasLocation) ...[
                              _ChatLocationCard(
                                point: m.locationPoint!,
                                label: m.locationLabel,
                              ),
                            ] else
                              Text(
                                m.displayText,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppColors.brown,
                                ),
                              ),
                            const SizedBox(height: 4),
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
              padding: const EdgeInsets.fromLTRB(8, 8, 10, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_pendingImage != null)
                    Container(
                      margin: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF7F1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              _pendingImage!,
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'แนบรูปภาพแล้ว (พิมพ์ข้อความเพิ่มหรือกดส่งได้เลย)',
                              style: TextStyle(
                                  fontSize: 12, color: AppColors.brown),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close,
                                size: 18, color: AppColors.muted),
                            onPressed: _sending
                                ? null
                                : () => setState(() => _pendingImage = null),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'แนบรูปภาพ',
                        visualDensity: VisualDensity.compact,
                        onPressed: _sending ? null : _pickImage,
                        icon: const Icon(Icons.photo_outlined,
                            color: AppColors.brown),
                      ),
                      IconButton(
                        tooltip: 'ส่งตำแหน่งบนแผนที่',
                        visualDensity: VisualDensity.compact,
                        onPressed: _sending ? null : _pickAndSendLocation,
                        icon: const Icon(Icons.location_on_outlined,
                            color: Color(0xFF00B14F)),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: _pendingImage != null
                                ? 'เพิ่มคำอธิบายรูปภาพ (ไม่บังคับ)...'
                                : 'พิมพ์ข้อความประสานงาน...',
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
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.send_rounded),
                      ),
                    ],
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

/// การ์ดแสดงตำแหน่งที่แชร์ในห้องแชท พร้อมแผนที่ตัวอย่างและปุ่มเปิดนำทาง
class _ChatLocationCard extends StatelessWidget {
  const _ChatLocationCard({
    required this.point,
    required this.label,
  });

  final LatLng point;
  final String label;

  @override
  Widget build(BuildContext context) {
    final coordText =
        '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
    final displayTitle = label.isNotEmpty ? label : 'ตำแหน่งที่แชร์';

    return SizedBox(
      width: 235,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 125,
              child: AbsorbPointer(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: point,
                    initialZoom: 16,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                    backgroundColor: AppMapStyle.friendly.backgroundColor,
                  ),
                  children: [
                    buildAppTileLayer(AppMapStyle.friendly, context: context),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: point,
                          width: 36,
                          height: 36,
                          alignment: Alignment.topCenter,
                          child: const Icon(
                            Icons.location_on,
                            color: Color(0xFFEA4335),
                            size: 36,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.location_on,
                    size: 16, color: Color(0xFFEA4335)),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brown,
                      ),
                    ),
                    Text(
                      coordText,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(34),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                backgroundColor: const Color(0xFF1A73E8),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => MapLauncher.showNavigationSheet(
                context,
                title: displayTitle,
                location: point,
              ),
              icon: const Icon(Icons.directions, size: 16),
              label: const Text(
                'เปิดแผนที่ / นำทาง',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
