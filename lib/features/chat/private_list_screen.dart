import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';
import 'chat_room_screen.dart';
import 'private_request_sheet.dart';

class PrivateListScreen extends ConsumerWidget {
  const PrivateListScreen({super.key});

  Future<void> _openNewPrivate(BuildContext context, WidgetRef ref) async {
    final agents = ref.read(roomsProvider).agents;
    if (agents.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada Agent Departemen yang tersedia.')),
      );
      return;
    }
    final created = await showModalBottomSheet<PakarRoom>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PrivateRequestSheet(agents: agents),
    );
    if (created != null && context.mounted) {
      await ref.read(roomsProvider.notifier).refresh(silent: true);
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(initialRoom: created),
        ),
      );
      ref.read(roomsProvider.notifier).refresh(silent: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final roomsState = ref.watch(roomsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isInstant = user?.canAutoApprovePrivate ?? false;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(roomsProvider.notifier).refresh(),
        child: roomsState.loading && roomsState.privateRooms.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : roomsState.privateRooms.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(28),
                    children: [
                      const SizedBox(height: 64),
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: PakarColors.accent.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.auto_awesome_rounded,
                          size: 32,
                          color: PakarColors.accent,
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Private AI Chat',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isInstant
                            ? 'Sebagai ${user?.roleLabel}, Anda bisa langsung memulai sesi Private AI dengan seluruh Agent Departemen.'
                            : 'Butuh analisis data sensitif secara private dengan Agent Hermes? Ajukan sesi ke IT/BOD dengan masa aktif terkontrol.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isDark
                              ? PakarColors.darkTextSecondary
                              : PakarColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Center(
                        child: FilledButton.icon(
                          onPressed: () => _openNewPrivate(context, ref),
                          icon: Icon(isInstant ? Icons.bolt : Icons.add_rounded),
                          label: Text(
                            isInstant
                                ? 'Mulai Private AI Sekarang'
                                : 'Ajukan Private AI Baru',
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 90),
                    itemCount: roomsState.privateRooms.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final room = roomsState.privateRooms[index];
                      return _PrivateRoomCard(room: room);
                    },
                  ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openNewPrivate(context, ref),
        icon: Icon(isInstant ? Icons.bolt_rounded : Icons.add_comment_outlined),
        label: Text(isInstant ? 'Private AI' : 'Request Private'),
      ),
    );
  }
}

class _PrivateRoomCard extends ConsumerWidget {
  const _PrivateRoomCard({required this.room});
  final PakarRoom room;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rem = room.liveRemaining;
    final remLabel = rem == null
        ? (room.isAutoApproved ? 'Tanpa Batas' : '')
        : '${rem.inHours}j ${rem.inMinutes.remainder(60)}m tersisa';

    final (Color badgeColor, String statusText) = switch (room.state) {
      'active' => (
          PakarColors.emerald,
          remLabel.isNotEmpty ? 'Aktif • $remLabel' : 'Aktif',
        ),
      'pending' => (PakarColors.amber, 'Menunggu IT/BOD'),
      'expired' => (PakarColors.rose, 'Expired • Read-Only'),
      'revoked' => (PakarColors.rose, 'Dihentikan • Read-Only'),
      _ => (PakarColors.rose, 'Ditolak'),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ChatRoomScreen(initialRoom: room),
            ),
          );
          ref.read(roomsProvider.notifier).refresh(silent: true);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      room.topic.isNotEmpty ? room.topic : room.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${room.agent?.name ?? "Agent"} • ${room.departmentName}',
                style: const TextStyle(
                  fontSize: 12,
                  color: PakarColors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (room.lastMessagePreview.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        room.lastMessagePreview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: room.unreadCount > 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: room.unreadCount > 0
                              ? (isDark
                                  ? PakarColors.darkTextPrimary
                                  : PakarColors.lightTextPrimary)
                              : (isDark
                                  ? PakarColors.darkTextSecondary
                                  : PakarColors.lightTextSecondary),
                        ),
                      ),
                    ),
                    if (room.unreadCount > 0) ...[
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
                          room.unreadCount > 99 ? '99+' : '${room.unreadCount}',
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
              ],
            ],
          ),
        ),
      ),
    );
  }
}
