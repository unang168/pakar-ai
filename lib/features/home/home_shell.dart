import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';
import '../chat/chat_room_screen.dart';
import '../chat/group_list_screen.dart';
import '../chat/private_list_screen.dart';
import '../workspace/workspace_screen.dart';
import 'pakar_drawer.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tabIndex = 0;
  int _approvalsRefreshTick = 0;
  Timer? _bgRefreshTimer;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  bool _openingNotificationRoom = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(roomsProvider.notifier).refresh();
      await ref.read(authProvider.notifier).refreshProfile();
      if (!mounted) return;
      ref
          .read(notificationServiceProvider)
          .setOnNotificationTap(_handleNotificationTap);
    });
    _bgRefreshTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      ref.read(roomsProvider.notifier).refresh(silent: true);
      ref.read(authProvider.notifier).refreshProfile();
    });
  }

  @override
  void dispose() {
    ref.read(notificationServiceProvider).setOnNotificationTap(null);
    _bgRefreshTimer?.cancel();
    super.dispose();
  }

  PakarRoom? _findRoomInMemory(int roomId) {
    final rooms = ref.read(roomsProvider);
    for (final list in [rooms.groupRooms, rooms.privateRooms, rooms.auditRooms]) {
      for (final r in list) {
        if (r.id == roomId) return r;
      }
    }
    return null;
  }

  Future<PakarRoom?> _resolveRoomById(int roomId) async {
    final cached = _findRoomInMemory(roomId);
    if (cached != null) return cached;

    await ref.read(roomsProvider.notifier).refresh(silent: true);
    final refreshed = _findRoomInMemory(roomId);
    if (refreshed != null) return refreshed;

    try {
      final res =
          await ref.read(apiClientProvider).fetchMessages(roomId, limit: 1);
      return res.room;
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleNotificationTap(Map<String, dynamic> data) async {
    if (!mounted) return;
    final type = (data['type'] ?? '').toString();
    final roomId = int.tryParse((data['room_id'] ?? '').toString());
    final roomType = (data['room_type'] ?? '').toString();

    if (type == 'app_update') {
      await ref.read(appUpdateProvider.notifier).checkNow(force: true);
      return;
    }

    ref.read(authProvider.notifier).refreshProfile();

    if (type == 'approval_registration') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() {
        _tabIndex = 2;
        _approvalsRefreshTick++;
      });
      return;
    }

    // Open the exact chat room directly whenever notification carries a room_id
    if (roomId != null) {
      if (type.startsWith('approval_')) {
        setState(() {
          _tabIndex = 2;
          _approvalsRefreshTick++;
        });
      } else {
        setState(() {
          _tabIndex =
              (roomType == 'private_ai' || type.startsWith('private_')) ? 1 : 0;
        });
      }

      if (ref.read(notificationServiceProvider).activeRoomId == roomId) {
        return;
      }
      if (_openingNotificationRoom) return;
      _openingNotificationRoom = true;
      try {
        final targetRoom = await _resolveRoomById(roomId);
        if (!mounted) return;
        if (targetRoom != null) {
          Navigator.of(context).popUntil((r) => r.isFirst);
          unawaited(
            Navigator.of(context)
                .push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChatRoomScreen(initialRoom: targetRoom),
                  ),
                )
                .then((_) {
                  if (mounted) {
                    ref.read(roomsProvider.notifier).refresh(silent: true);
                    ref.read(authProvider.notifier).refreshProfile();
                  }
                }),
          );
          return;
        }
      } finally {
        _openingNotificationRoom = false;
      }
    }

    // Fallback (e.g. multi-chat summary header with no single room_id)
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (type.startsWith('approval_')) {
      setState(() {
        _tabIndex = 2;
        _approvalsRefreshTick++;
      });
    } else if (type.startsWith('private_')) {
      setState(() => _tabIndex = 1);
    } else if (type == 'chat_message' || type == 'hermes_cron') {
      setState(() => _tabIndex = roomType == 'private_ai' ? 1 : 0);
    }
    ref.read(roomsProvider.notifier).refresh(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final roomsState = ref.watch(roomsProvider);
    final user = auth.user;
    final pendingCount = auth.approvalsSummary.totalPending;
    final groupUnread = roomsState.totalGroupUnread;
    final privateUnread = roomsState.totalPrivateUnread;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final titles = [
      'Grup Departemen',
      'Private AI',
      (user?.canApprovePrivate ?? false) ? 'Approvals & Agent' : 'Katalog Agent',
    ];

    return Scaffold(
      key: _scaffoldKey,
      drawer: const PakarDrawer(),
      appBar: AppBar(
        leadingWidth: 58,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _scaffoldKey.currentState?.openDrawer(),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isDark ? PakarColors.darkCard : PakarColors.lightCard,
                  shape: BoxShape.circle,
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: const Icon(Icons.menu_rounded, size: 20),
              ),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titles[_tabIndex],
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (user != null)
              Text(
                'PAKAR • ${user.roleLabel}${user.departmentName.isNotEmpty ? " • ${user.departmentName}" : ""}',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark
                      ? PakarColors.darkTextSecondary
                      : PakarColors.lightTextSecondary,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Segarkan',
            onPressed: () {
              ref.read(roomsProvider.notifier).refresh();
              ref.read(authProvider.notifier).refreshProfile();
            },
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          const GroupListScreen(),
          const PrivateListScreen(),
          WorkspaceScreen(refreshTick: _approvalsRefreshTick),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? PakarColors.darkBg : Colors.white,
            border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavPill(
                icon: Icons.home_rounded,
                label: 'Grup Dept',
                selected: _tabIndex == 0,
                badgeCount: groupUnread,
                badgeColor: PakarColors.emerald,
                onTap: () {
                  setState(() => _tabIndex = 0);
                  ref.read(roomsProvider.notifier).refresh(silent: true);
                },
              ),
              _NavPill(
                icon: Icons.auto_awesome_rounded,
                label: 'Private AI',
                selected: _tabIndex == 1,
                badgeCount: privateUnread,
                badgeColor: PakarColors.emerald,
                onTap: () {
                  setState(() => _tabIndex = 1);
                  ref.read(roomsProvider.notifier).refresh(silent: true);
                },
              ),
              _NavPill(
                icon: Icons.grid_view_rounded,
                label: (user?.canApprovePrivate ?? false) ? 'Approvals' : 'Agents',
                selected: _tabIndex == 2,
                badgeCount: (user?.canApprovePrivate ?? false) ? pendingCount : 0,
                badgeColor: PakarColors.rose,
                onTap: () {
                  setState(() {
                    _tabIndex = 2;
                    _approvalsRefreshTick++;
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
    this.badgeColor = PakarColors.rose,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? PakarColors.darkCard : PakarColors.accent.withValues(alpha: 0.12))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: selected
                      ? (isDark ? Colors.white : PakarColors.accent)
                      : (isDark
                          ? PakarColors.darkTextSecondary
                          : PakarColors.lightTextSecondary),
                ),
                if (badgeCount > 0)
                  Positioned(
                    right: -6,
                    top: -5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badgeCount > 99 ? '99+' : '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (selected) ...[
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : PakarColors.accent,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
