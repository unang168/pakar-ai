import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';
import '../cron/cron_schedule_screen.dart';
import '../rich_content/rich_message_view.dart';
import 'private_request_sheet.dart';

class ChatRoomScreen extends ConsumerStatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.initialRoom,
    this.initialPrompt,
  });

  final PakarRoom initialRoom;
  final String? initialPrompt;

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  late PakarRoom _room;
  List<PakarMessage> _messages = [];
  bool _loading = true;
  bool _sending = false;
  PakarMessage? _replyTarget;
  final List<File> _stagedFiles = [];
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  Timer? _pollTimer;
  Timer? _countdownTimer;
  int _approveHours = 24;
  bool _decidingRequest = false;
  bool _showScrollToBottom = false;

  @override
  void initState() {
    super.initState();
    _room = widget.initialRoom;
    _approveHours = _room.pendingRequest?.requestedHours ?? 24;
    if (widget.initialPrompt != null && widget.initialPrompt!.isNotEmpty) {
      _inputCtrl.text = widget.initialPrompt!;
    }
    _scrollCtrl.addListener(_onScrollChanged);
    Future.microtask(() {
      ref.read(notificationServiceProvider).setActiveRoom(_room.id);
      ref.read(roomsProvider.notifier).markRoomReadLocally(_room.id);
      ref.read(apiClientProvider).markRoomRead(_room.id);
    });
    _loadInitial();
    _startPolling();
    _countdownTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _room.isPrivate && _room.state == 'active') {
        setState(() {});
      }
    });
  }

  void _onScrollChanged() {
    if (!_scrollCtrl.hasClients) return;
    final distFromBottom =
        _scrollCtrl.position.maxScrollExtent - _scrollCtrl.position.pixels;
    final shouldShow = distFromBottom > 180;
    if (shouldShow != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  @override
  void dispose() {
    ref.read(notificationServiceProvider).setActiveRoom(null);
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _scrollCtrl.removeListener(_onScrollChanged);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _startPolling() {
    final pollSec = ref.read(settingsProvider).pollIntervalSeconds;
    _pollTimer = Timer.periodic(Duration(seconds: pollSec), (_) {
      _pollUpdates();
    });
  }

  Future<void> _loadInitial() async {
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiClientProvider).fetchMessages(_room.id, limit: 80);
      if (!mounted) return;
      setState(() {
        _room = res.room;
        _messages = res.messages;
        _loading = false;
        if (res.room.pendingRequest != null) {
          _approveHours = res.room.pendingRequest!.requestedHours;
        }
      });
      ref.read(roomsProvider.notifier).markRoomReadLocally(_room.id);
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat pesan: $e')),
      );
    }
  }

  Future<void> _pollUpdates() async {
    if (!mounted || _loading) return;
    try {
      final api = ref.read(apiClientProvider);
      final lastId = _messages.isNotEmpty ? _messages.last.id : 0;
      final res = await api.fetchMessages(_room.id, afterId: lastId, limit: 50);

      var changed = false;
      final updatedList = List<PakarMessage>.from(_messages);

      // Refresh any previously processing agent messages
      for (var i = 0; i < updatedList.length; i++) {
        if (updatedList[i].isProcessing) {
          final fresh = await api.fetchSingleMessage(updatedList[i].id);
          if (fresh.runStatus != updatedList[i].runStatus ||
              fresh.bodyMarkdown != updatedList[i].bodyMarkdown ||
              fresh.statusDetail != updatedList[i].statusDetail) {
            updatedList[i] = fresh;
            changed = true;
          }
        }
      }

      // Append brand-new messages
      final existingIds = updatedList.map((m) => m.id).toSet();
      final newlyArrived = <PakarMessage>[];
      for (final msg in res.messages) {
        if (!existingIds.contains(msg.id)) {
          updatedList.add(msg);
          newlyArrived.add(msg);
          changed = true;
        }
      }

      if (!mounted) return;
      if (changed || res.room.state != _room.state) {
        setState(() {
          _room = res.room;
          _messages = updatedList;
        });
        if (newlyArrived.isNotEmpty) {
          _scrollToBottom();
        }
      }
    } catch (_) {}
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

  Future<void> _sendMessage({String? overrideText, bool forceAgent = false}) async {
    final text = (overrideText ?? _inputCtrl.text).trim();
    if (text.isEmpty && _stagedFiles.isEmpty) return;
    if (_sending || !_room.canSend) return;

    setState(() => _sending = true);
    try {
      final res = await ref.read(apiClientProvider).sendMessage(
            _room.id,
            bodyMarkdown: text,
            replyToId: _replyTarget?.id,
            forceAgent: forceAgent,
            files: List<File>.from(_stagedFiles),
          );
      if (!mounted) return;
      _inputCtrl.clear();
      setState(() {
        _room = res.room;
        _messages = [
          ..._messages,
          res.message,
          if (res.agentMessage != null) res.agentMessage!,
        ];
        _replyTarget = null;
        _stagedFiles.clear();
        _sending = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      await _loadInitial();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _showAttachmentMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.description_outlined, color: PakarColors.emerald),
              title: const Text('Dokumen (PDF, Excel, CSV, Word)'),
              subtitle: const Text('Kirim file untuk dianalisis agent atau dibagikan ke grup'),
              onTap: () => Navigator.pop(ctx, 'doc'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: PakarColors.violet),
              title: const Text('Pilih Foto dari Galeri'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: PakarColors.accent),
              title: const Text('Ambil Foto dengan Kamera'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
          ],
        ),
      ),
    );

    if (choice == 'doc') {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const [
          'pdf',
          'xlsx',
          'xls',
          'csv',
          'docx',
          'txt',
          'png',
          'jpg',
          'jpeg',
        ],
      );
      if (picked != null && picked.path != null && mounted) {
        setState(() {
          _stagedFiles.add(File(picked.path!));
        });
      }
    } else if (choice == 'gallery' || choice == 'camera') {
      final picked = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() => _stagedFiles.add(File(picked.path)));
      }
    }
  }

  Future<void> _openReactivateSheet() async {
    final updated = await showModalBottomSheet<PakarRoom>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PrivateRequestSheet(
        agents: ref.read(roomsProvider).agents,
        existingRoom: _room,
      ),
    );
    if (updated != null && mounted) {
      setState(() => _room = updated);
      await _loadInitial();
      ref.read(roomsProvider.notifier).refresh(silent: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Permintaan aktivasi ulang dikirim ke IT/BOD.'),
          ),
        );
      }
    }
  }

  Future<void> _confirmRevoke() async {
    final reasonCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hentikan Sesi Private?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Sesi akan langsung berubah menjadi Read-Only dan pengguna akan menerima notifikasi.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Alasan Pencabutan',
                hintText: 'Contoh: Di luar lingkup pekerjaan / tugas selesai',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PakarColors.rose),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hentikan Sesi'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      try {
        final updated = await ref
            .read(apiClientProvider)
            .revokePrivateRoom(_room.id, reason: reasonCtrl.text.trim());
        if (!mounted) return;
        setState(() => _room = updated);
        await _loadInitial();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  void _insertMentionTag() {
    final tag = _room.agent?.mentionTag ?? '@agent';
    final current = _inputCtrl.text;
    if (!current.toLowerCase().contains(tag.toLowerCase())) {
      _inputCtrl.text = '$tag $current';
      _inputCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: _inputCtrl.text.length),
      );
    }
  }

  String _formatRemaining(Duration? d) {
    if (d == null) return 'Tanpa Batas';
    if (d.inSeconds <= 0) return 'Berakhir';
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return '${h}j ${m}m tersisa';
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final agentTag = _room.agent?.mentionTag ?? '@agent';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _room.isPrivate && _room.topic.isNotEmpty
                  ? _room.topic
                  : _room.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              _room.isGroup
                  ? '${_room.memberCount} anggota • Tag $agentTag untuk AI'
                  : '${_room.agent?.name ?? "Agent"} • ${_room.isAuditView ? "Audit: ${_room.ownerName}" : "Private AI"}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: isDark
                    ? PakarColors.darkTextSecondary
                    : PakarColors.lightTextSecondary,
              ),
            ),
          ],
        ),
        actions: [
          if (_room.isGroup || (user?.canApprovePrivate ?? false))
            IconButton(
              tooltip: 'Jadwal Otomatis (Cron)',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CronScheduleScreen(initialRoom: _room),
                  ),
                );
              },
              icon: const Icon(Icons.schedule_rounded, size: 20),
            ),
          if (_room.isPrivate &&
              _room.state == 'active' &&
              (user?.canApprovePrivate ?? false))
            IconButton(
              tooltip: 'Hentikan Paksa Sesi (Revoke)',
              onPressed: _confirmRevoke,
              icon: const Icon(Icons.block_rounded, color: PakarColors.rose),
            ),
          IconButton(
            tooltip: 'Segarkan',
            onPressed: _loadInitial,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_room.isPrivate) _buildPrivateStatusBanner(context),
          Expanded(
            child: Stack(
              children: [
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _messages.isEmpty
                        ? _buildEmptyGreeting(context, user)
                        : ListView.builder(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) {
                              final msg = _messages[index];
                              final isMe = msg.senderType == 'user' &&
                                  msg.senderUserId == user?.id;
                              return _MessageBubble(
                                message: msg,
                                roomId: _room.id,
                                isMe: isMe,
                                showAuthorHeader: _room.isGroup && !isMe,
                                onReply: _room.canSend && !msg.isSystem
                                    ? () => setState(() => _replyTarget = msg)
                                    : null,
                                onGitlabMrActionResult:
                                    (userMsg, agentMsg, updatedRoom) {
                                  if (!mounted) return;
                                  setState(() {
                                    _room = updatedRoom;
                                    _messages = [
                                      ..._messages,
                                      userMsg,
                                      ?agentMsg,
                                    ];
                                  });
                                  _scrollToBottom();
                                },
                              );
                            },
                          ),
                if (_showScrollToBottom && !_loading && _messages.isNotEmpty)
                  Positioned(
                    bottom: 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Material(
                        color: isDark
                            ? const Color(0xFF26262E)
                            : Colors.white,
                        elevation: 4,
                        shape: CircleBorder(
                          side: BorderSide(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.14)
                                : PakarColors.lightBorder,
                          ),
                        ),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _scrollToBottom,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              Icons.arrow_downward_rounded,
                              size: 19,
                              color: isDark
                                  ? Colors.white
                                  : PakarColors.lightTextPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _buildBottomComposer(context, agentTag),
        ],
      ),
    );
  }

  Widget _buildPrivateStatusBanner(BuildContext context) {
    final remaining = _room.liveRemaining;
    final (Color bg, Color fg, IconData icon, String label) = switch (_room.state) {
      'active' => (
          PakarColors.emerald.withValues(alpha: 0.12),
          PakarColors.emerald,
          Icons.verified_user_outlined,
          _room.isAuditView
              ? 'Mode Audit Read-Only • Pemilik: ${_room.ownerName} • ${_formatRemaining(remaining)}'
              : 'Sesi aktif (${_formatRemaining(remaining)}) • Termonitor audit IT/BOD',
        ),
      'pending' => (
          PakarColors.amber.withValues(alpha: 0.14),
          PakarColors.amber,
          Icons.hourglass_top_rounded,
          'Menunggu persetujuan IT / BOD sebelum percakapan dibuka.',
        ),
      'expired' => (
          PakarColors.rose.withValues(alpha: 0.12),
          PakarColors.rose,
          Icons.timer_off_outlined,
          'Masa aktif sesi berakhir (Read-Only). Ajukan aktivasi ulang untuk lanjut.',
        ),
      'revoked' => (
          PakarColors.rose.withValues(alpha: 0.12),
          PakarColors.rose,
          Icons.block_rounded,
          'Sesi dihentikan oleh IT/BOD (Read-Only).',
        ),
      _ => (
          PakarColors.rose.withValues(alpha: 0.12),
          PakarColors.rose,
          Icons.cancel_outlined,
          'Pengajuan sesi ditolak.',
        ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: bg,
      child: Row(
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyGreeting(BuildContext context, PakarUser? user) {
    final starters = _room.agent?.promptStarters ?? const [];
    final hour = DateTime.now().hour;
    final greeting = hour < 11
        ? 'Selamat pagi'
        : (hour < 15
            ? 'Selamat siang'
            : (hour < 18 ? 'Selamat sore' : 'Selamat malam'));

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/images/pakar_icon.png',
                width: 60,
                height: 60,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '$greeting, ${user?.name.split(' ').first ?? 'Tim'}!',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              _room.isGroup
                  ? 'Diskusi normal dengan tim ${_room.departmentName}, atau tag ${_room.agent?.mentionTag ?? "@agent"} untuk analisis AI.'
                  : 'Apa agenda analisis kerja bersama ${_room.agent?.name ?? "PAKAR"} hari ini?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.65),
              ),
            ),
            if (starters.isNotEmpty && _room.canSend) ...[
              const SizedBox(height: 22),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final prompt in starters)
                    ActionChip(
                      label: Text(prompt, style: const TextStyle(fontSize: 12.5)),
                      avatar: const Icon(
                        Icons.auto_awesome,
                        size: 15,
                        color: PakarColors.accent,
                      ),
                      onPressed: () {
                        final text = _room.isGroup
                            ? '${_room.agent?.mentionTag ?? "@agent"} $prompt'
                            : prompt;
                        _sendMessage(overrideText: text, forceAgent: true);
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _decidePendingRequestInChat(String decision) async {
    final reqId = _room.pendingRequestId;
    if (reqId == null || _decidingRequest) return;

    var note = '';
    if (decision == 'reject') {
      final ctrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Tolak Pengajuan Private Chat?'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'Alasan penolakan',
              hintText: 'Contoh: Gunakan Group Chat departemen terkait',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: PakarColors.rose),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tolak'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      note = ctrl.text.trim();
    }

    setState(() => _decidingRequest = true);
    try {
      await ref.read(apiClientProvider).decidePrivateRequest(
            reqId,
            decision: decision,
            approvedHours: decision == 'approve' ? _approveHours : null,
            note: note,
          );
      if (!mounted) return;
      setState(() => _decidingRequest = false);
      await _loadInitial();
      ref.read(roomsProvider.notifier).refresh(silent: true);
      ref.read(authProvider.notifier).refreshProfile();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == 'approve'
                ? 'Sesi private disetujui ($_approveHours jam).'
                : 'Pengajuan sesi private ditolak.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _decidingRequest = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Widget _buildBottomComposer(BuildContext context, String agentTag) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ref.watch(authProvider).user;

    if (!_room.canSend) {
      // Allow IT & BOD to Approve/Reject pending private requests directly inside ChatRoomScreen!
      if ((user?.canApprovePrivate ?? false) &&
          _room.hasPendingRequest &&
          _room.pendingRequestId != null) {
        final req = _room.pendingRequest;
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(
              color: isDark ? PakarColors.darkSurface : Colors.white,
              border: Border(
                top: BorderSide(color: PakarColors.amber.withValues(alpha: 0.45)),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: PakarColors.amber,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        req != null
                            ? 'Persetujuan IT/BOD • ${req.requesterName} (${req.requestedHours}j)'
                            : 'Persetujuan Sesi Private (IT/BOD)',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                if (req != null && req.reason.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Alasan: ${req.reason}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      const Text(
                        'Durasi: ',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      for (final h in const [4, 12, 24, 48, 72])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text('${h}j', style: const TextStyle(fontSize: 11.5)),
                            selected: _approveHours == h,
                            onSelected: (_) => setState(() => _approveHours = h),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PakarColors.rose,
                        ),
                        onPressed: _decidingRequest
                            ? null
                            : () => _decidePendingRequestInChat('reject'),
                        child: const Text('Tolak'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: PakarColors.emerald,
                        ),
                        onPressed: _decidingRequest
                            ? null
                            : () => _decidePendingRequestInChat('approve'),
                        icon: _decidingRequest
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_rounded, size: 18),
                        label: Text('Setujui (${_approveHours}j)'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }

      final readOnlyText = _room.state == 'pending'
          ? 'Menunggu persetujuan sesi private dari IT/BOD...'
          : (_room.hasPendingRequest
              ? 'Menunggu persetujuan aktivasi ulang dari IT/BOD...'
              : (_room.isAuditView
                  ? 'Mode Audit IT/BOD — Hanya Baca'
                  : 'Sesi berstatus Read-Only.'));

      return SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(
            color: isDark ? PakarColors.darkSurface : Colors.white,
            border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
          ),
          child: Row(
            children: [
              const Icon(Icons.lock_outline, size: 18, color: PakarColors.amber),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  readOnlyText,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                ),
              ),
              if (_room.canRequestReactivate)
                FilledButton.tonal(
                  onPressed: _openReactivateSheet,
                  child: const Text('Aktifkan Ulang'),
                ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        color: isDark ? PakarColors.darkBg : PakarColors.lightBg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_replyTarget != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? PakarColors.darkCard : PakarColors.lightCard,
                  borderRadius: BorderRadius.circular(10),
                  border: const Border(
                    left: BorderSide(color: PakarColors.accent, width: 3),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Membalas ${_replyTarget!.senderName}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: PakarColors.accent,
                            ),
                          ),
                          Text(
                            _replyTarget!.bodyMarkdown.replaceAll('\n', ' '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() => _replyTarget = null),
                    ),
                  ],
                ),
              ),
            if (_stagedFiles.isNotEmpty)
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _stagedFiles.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, idx) {
                    final f = _stagedFiles[idx];
                    return Chip(
                      label: Text(
                        f.uri.pathSegments.last,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onDeleted: () => setState(() => _stagedFiles.removeAt(idx)),
                    );
                  },
                ),
              ),
            if (_room.isGroup)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(
                        Icons.auto_awesome,
                        size: 14,
                        color: PakarColors.accent,
                      ),
                      label: Text(
                        'Panggil $agentTag',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                      onPressed: _insertMentionTag,
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? PakarColors.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Lampirkan File / Foto',
                    onPressed: _showAttachmentMenu,
                    icon: const Icon(Icons.add_rounded),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText: _room.isGroup
                            ? 'Tulis pesan tim atau $agentTag ...'
                            : 'Tanya ${_room.agent?.name ?? "PAKAR"}...',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kirim',
                    onPressed: _sending ? null : () => _sendMessage(),
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              color: PakarColors.accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.arrow_upward_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.roomId,
    required this.isMe,
    required this.showAuthorHeader,
    this.onReply,
    this.onGitlabMrActionResult,
  });

  final PakarMessage message;
  final int roomId;
  final bool isMe;
  final bool showAuthorHeader;
  final VoidCallback? onReply;
  final void Function(
    PakarMessage userMsg,
    PakarMessage? agentMsg,
    PakarRoom room,
  )? onGitlabMrActionResult;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final timeStr = message.createdAt != null
        ? DateFormat('HH:mm').format(message.createdAt!)
        : '';

    if (message.isSystem) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? PakarColors.darkSurface : PakarColors.lightCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: RichMessageView(markdown: message.bodyMarkdown),
        ),
      );
    }

    if (message.isAgent) {
      return Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    'assets/images/pakar_icon.png',
                    width: 20,
                    height: 20,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  message.senderName.isEmpty ? 'PAKAR Agent' : message.senderName,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: isDark
                        ? PakarColors.darkTextSecondary
                        : PakarColors.lightTextSecondary,
                  ),
                ),
                if (timeStr.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    timeStr,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? PakarColors.darkTextSecondary.withValues(alpha: 0.7)
                          : PakarColors.lightTextSecondary.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            // Full-bleed ChatGPT-style response directly on canvas (no rigid Telegram box)
            if (message.isProcessing)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? PakarColors.darkSurface : PakarColors.lightCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        message.statusDetail.isNotEmpty
                            ? message.statusDetail
                            : 'Agent Hermes sedang menganalisis...',
                        style: const TextStyle(
                          fontStyle: FontStyle.italic,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              RichMessageView(
                markdown: message.bodyMarkdown,
                attachments: message.attachments,
                roomId: roomId,
                onGitlabMrActionResult: onGitlabMrActionResult,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      Clipboard.setData(
                        ClipboardData(text: message.bodyMarkdown),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Jawaban AI disalin.'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 15.5,
                        color: isDark
                            ? PakarColors.darkTextSecondary
                            : PakarColors.lightTextSecondary,
                      ),
                    ),
                  ),
                  if (onReply != null) ...[
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onReply,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Icon(
                          Icons.reply_rounded,
                          size: 16,
                          color: isDark
                              ? PakarColors.darkTextSecondary
                              : PakarColors.lightTextSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      );
    }

    // Human message bubble (ChatGPT sleek dark teal-slate pill for self)
    final selfBubbleColor =
        isDark ? PakarColors.darkUserBubble : PakarColors.lightUserBubble;
    final selfSubtleText =
        isDark ? Colors.white70 : PakarColors.lightTextSecondary;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onReply,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.80,
          ),
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          decoration: BoxDecoration(
            color: isMe
                ? selfBubbleColor
                : (isDark ? PakarColors.darkSurface : PakarColors.lightCard),
            borderRadius: isMe
                ? BorderRadius.circular(20)
                : const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(5),
                    bottomRight: Radius.circular(18),
                  ),
            border: isMe
                ? null
                : Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showAuthorHeader) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      message.senderName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: PakarColors.accent,
                      ),
                    ),
                    if (message.senderJobTitle.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '• ${message.senderJobTitle}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? PakarColors.darkTextSecondary
                                : PakarColors.lightTextSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
              ],
              if (message.replyTo != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                    borderRadius: BorderRadius.circular(8),
                    border: Border(
                      left: BorderSide(
                        color: isMe && isDark
                            ? Colors.white70
                            : PakarColors.accent,
                        width: 2.5,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.replyTo!.senderName,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isMe && isDark
                              ? Colors.white
                              : PakarColors.accent,
                        ),
                      ),
                      Text(
                        message.replyTo!.preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isMe ? selfSubtleText : null,
                        ),
                      ),
                    ],
                  ),
                ),
              RichMessageView(
                markdown: message.bodyMarkdown,
                attachments: message.attachments,
                isUserBubble: isMe,
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  timeStr,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isMe
                        ? selfSubtleText
                        : (isDark
                            ? PakarColors.darkTextSecondary
                            : PakarColors.lightTextSecondary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
