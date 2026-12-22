import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';
import 'chat_room_screen.dart';

class GroupListScreen extends ConsumerWidget {
  const GroupListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomsState = ref.watch(roomsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RefreshIndicator(
      onRefresh: () => ref.read(roomsProvider.notifier).refresh(),
      child: roomsState.loading && roomsState.groupRooms.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : roomsState.groupRooms.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(28),
                  children: [
                    const SizedBox(height: 80),
                    Icon(
                      Icons.groups_2_outlined,
                      size: 56,
                      color: isDark
                          ? PakarColors.darkTextSecondary
                          : PakarColors.lightTextSecondary,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Belum Ada Group Departemen',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tarik ke bawah untuk menyegarkan, atau hubungi Tim IT untuk mengaktifkan Agent Hermes departemen Anda di Odoo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark
                            ? PakarColors.darkTextSecondary
                            : PakarColors.lightTextSecondary,
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                  itemCount: roomsState.groupRooms.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final room = roomsState.groupRooms[index];
                    return _GroupRoomTile(room: room);
                  },
                ),
    );
  }
}

class _GroupRoomTile extends ConsumerWidget {
  const _GroupRoomTile({required this.room});
  final PakarRoom room;

  String _formatChatTime(DateTime? dt) {
    if (dt == null) return '';
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return DateFormat('HH.mm').format(dt);
    }
    return DateFormat('dd/MM').format(dt);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasUnread = room.unreadCount > 0;
    final timeStr = _formatChatTime(room.lastMessageAt);
    final previewLine = room.lastMessagePreview.isNotEmpty
        ? (room.lastSenderName.isNotEmpty
            ? '${room.lastSenderName}: ${room.lastMessagePreview}'
            : room.lastMessagePreview)
        : 'Belum ada pesan • Ketuk untuk mulai koordinasi tim';

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: hasUnread
              ? PakarColors.emerald.withValues(alpha: 0.55)
              : Theme.of(context).dividerColor,
          width: hasUnread ? 1.2 : 1.0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          ref.read(roomsProvider.notifier).markRoomReadLocally(room.id);
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ChatRoomScreen(initialRoom: room),
            ),
          );
          ref.read(roomsProvider.notifier).refresh(silent: true);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: (hasUnread ? PakarColors.emerald : PakarColors.accent)
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.forum_rounded,
                      color: hasUnread ? PakarColors.emerald : PakarColors.accent,
                    ),
                  ),
                  if (hasUnread)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: PakarColors.emerald,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? PakarColors.darkSurface : Colors.white,
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),
                ],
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
                            room.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight:
                                  hasUnread ? FontWeight.w800 : FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (timeStr.isNotEmpty)
                          Text(
                            timeStr,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  hasUnread ? FontWeight.w700 : FontWeight.w400,
                              color: hasUnread
                                  ? PakarColors.emerald
                                  : (isDark
                                      ? PakarColors.darkTextSecondary
                                      : PakarColors.lightTextSecondary),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            previewLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  hasUnread ? FontWeight.w600 : FontWeight.w400,
                              color: hasUnread
                                  ? (isDark
                                      ? PakarColors.darkTextPrimary
                                      : PakarColors.lightTextPrimary)
                                  : (isDark
                                      ? PakarColors.darkTextSecondary
                                      : PakarColors.lightTextSecondary),
                            ),
                          ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 22),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: PakarColors.emerald,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              room.unreadCount > 99
                                  ? '99+'
                                  : '${room.unreadCount}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: PakarColors.violet.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            room.agent?.mentionTag ?? '@agent',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: PakarColors.violet,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${room.memberCount} anggota',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? PakarColors.darkTextSecondary
                                : PakarColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
