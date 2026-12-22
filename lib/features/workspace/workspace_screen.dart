import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';
import '../chat/chat_room_screen.dart';
import '../chat/private_request_sheet.dart';

class WorkspaceScreen extends ConsumerStatefulWidget {
  const WorkspaceScreen({super.key, this.refreshTick = 0});

  final int refreshTick;

  @override
  ConsumerState<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends ConsumerState<WorkspaceScreen> {
  int _section = 0; // 0: Approvals (if IT/BOD) else Agents, 1: Audit Private, 2: Agents
  bool _loadingApprovals = false;
  List<PakarPrivateRequest> _privateRequests = const [];
  List<PakarUser> _pendingUsers = const [];
  List<DepartmentItem> _allDepartments = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadApprovals);
  }

  @override
  void didUpdateWidget(covariant WorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) {
      _loadApprovals();
      ref.read(roomsProvider.notifier).refresh(silent: true);
    }
  }

  Future<void> _loadApprovals() async {
    final user = ref.read(authProvider).user;
    if (user == null || !user.canApprovePrivate) return;
    setState(() => _loadingApprovals = true);
    try {
      final api = ref.read(apiClientProvider);
      final privFuture = api.fetchPrivateRequestsForApproval(state: 'pending');
      final regFuture = user.canApproveRegistration
          ? api.fetchRegistrations(state: 'pending')
          : Future.value(const <PakarUser>[]);
      final deptFuture = user.canApproveRegistration
          ? api.fetchDepartments()
          : Future.value(const <DepartmentItem>[]);

      final res = await Future.wait([privFuture, regFuture, deptFuture]);
      if (!mounted) return;
      setState(() {
        _privateRequests = res[0] as List<PakarPrivateRequest>;
        _pendingUsers = res[1] as List<PakarUser>;
        _allDepartments = res[2] as List<DepartmentItem>;
        _loadingApprovals = false;
      });
      await ref.read(authProvider.notifier).refreshProfile();
    } catch (_) {
      if (mounted) setState(() => _loadingApprovals = false);
    }
  }

  Future<void> _handlePrivateDecision(PakarPrivateRequest req) async {
    var hours = req.requestedHours;
    final noteCtrl = TextEditingController();

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  req.isReactivate
                      ? 'Keputusan Aktivasi Ulang Sesi'
                      : 'Keputusan Request Private Chat',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Text(
                  '${req.requesterName} (${req.requesterDepartment} • ${req.requesterJobTitle})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text('Agent: ${req.agentName} • Topik: ${req.topic}'),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('Alasan: ${req.reason}'),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Durasi Disetujui (Jam)',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final h in const [4, 12, 24, 48, 72])
                      ChoiceChip(
                        label: Text('${h}j'),
                        selected: hours == h,
                        onSelected: (_) => setModalState(() => hours = h),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan IT/BOD (Opsional / Alasan Tolak)',
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PakarColors.rose,
                        ),
                        onPressed: () => Navigator.pop(ctx, 'reject'),
                        child: const Text('Tolak'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: PakarColors.emerald,
                        ),
                        onPressed: () => Navigator.pop(ctx, 'approve'),
                        child: Text('Setujui (${hours}j)'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (action == null) return;
    try {
      await ref.read(apiClientProvider).decidePrivateRequest(
            req.id,
            decision: action,
            approvedHours: action == 'approve' ? hours : null,
            note: noteCtrl.text.trim(),
          );
      await _loadApprovals();
      await ref.read(roomsProvider.notifier).refresh(silent: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              action == 'approve'
                  ? 'Private chat disetujui ($hours jam).'
                  : 'Pengajuan private chat ditolak.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _handleRegistrationDecision(PakarUser candidate) async {
    final searchCtrl = TextEditingController(text: candidate.name);
    final reasonCtrl = TextEditingController();
    List<EmployeeMatch> matches = [];
    EmployeeMatch? selectedEmp;
    String selectedRole = 'staff';
    final selectedMultiDepts = <int>{};
    bool searching = true;

    Future<void> runSearch(StateSetter setModalState, String q) async {
      setModalState(() => searching = true);
      try {
        final found = await ref.read(apiClientProvider).searchEmployees(q);
        setModalState(() {
          matches = found;
          if (selectedEmp == null && candidate.employeeId != null) {
            selectedEmp = found
                .where((e) => e.id == candidate.employeeId)
                .firstOrNull;
          }
          selectedEmp ??= found.isNotEmpty ? found.first : null;
          searching = false;
        });
      } catch (_) {
        setModalState(() => searching = false);
      }
    }

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        var didInit = false;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            if (!didInit) {
              didInit = true;
              Future.microtask(() => runSearch(setModalState, searchCtrl.text));
            }
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                20 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Verifikasi Registrasi Karyawan (IT)',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${candidate.name} • ${candidate.departmentName} • ${candidate.jobTitle}\nLogin: ${candidate.loginIdentifier}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: searchCtrl,
                      decoration: InputDecoration(
                        labelText: 'Cari & Tautkan hr.employee',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.search),
                          onPressed: () =>
                              runSearch(setModalState, searchCtrl.text),
                        ),
                      ),
                      onSubmitted: (v) => runSearch(setModalState, v),
                    ),
                    const SizedBox(height: 8),
                    if (searching)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else if (matches.isEmpty)
                      const Text(
                        'Tidak ada hr.employee yang cocok. Coba kata kunci lain.',
                        style: TextStyle(color: PakarColors.amber, fontSize: 12),
                      )
                    else
                      DropdownButtonFormField<EmployeeMatch>(
                        initialValue: selectedEmp,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Karyawan Odoo (hr.employee)',
                        ),
                        items: matches
                            .map(
                              (e) => DropdownMenuItem(
                                value: e,
                                child: Text(
                                  '${e.name} (${e.departmentName})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setModalState(() => selectedEmp = v),
                      ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRole,
                      decoration: const InputDecoration(labelText: 'Role Akses'),
                      items: const [
                        DropdownMenuItem(value: 'staff', child: Text('Staff (1 Dept)')),
                        DropdownMenuItem(
                          value: 'gm',
                          child: Text('General Manager (Multi-Dept)'),
                        ),
                        DropdownMenuItem(
                          value: 'bod',
                          child: Text('BOD (All Dept + Approve Private)'),
                        ),
                        DropdownMenuItem(
                          value: 'it',
                          child: Text('IT Admin (All Dept + Full Approval)'),
                        ),
                      ],
                      onChanged: (v) =>
                          setModalState(() => selectedRole = v ?? 'staff'),
                    ),
                    if (selectedRole == 'gm' && _allDepartments.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Departemen yang Dibawahi GM:',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final d in _allDepartments)
                            FilterChip(
                              label: Text(d.shortName),
                              selected: selectedMultiDepts.contains(d.id),
                              onSelected: (sel) => setModalState(() {
                                if (sel) {
                                  selectedMultiDepts.add(d.id);
                                } else {
                                  selectedMultiDepts.remove(d.id);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: reasonCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Alasan Penolakan (jika ditolak)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: PakarColors.rose,
                            ),
                            onPressed: () => Navigator.pop(ctx, 'reject'),
                            child: const Text('Tolak'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: PakarColors.emerald,
                            ),
                            onPressed: selectedEmp == null
                                ? null
                                : () => Navigator.pop(ctx, 'approve'),
                            child: const Text('Setujui & Aktifkan'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (action == null) return;
    try {
      await ref.read(apiClientProvider).decideRegistration(
            candidate.id,
            decision: action,
            employeeId: selectedEmp?.id,
            role: selectedRole,
            allowedDepartmentIds:
                selectedRole == 'gm' ? selectedMultiDepts.toList() : null,
            reason: reasonCtrl.text.trim(),
          );
      await _loadApprovals();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              action == 'approve'
                  ? 'Akun ${candidate.name} berhasil diaktifkan.'
                  : 'Registrasi ${candidate.name} ditolak.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final roomsState = ref.watch(roomsProvider);
    final isApprover = user?.canApprovePrivate ?? false;

    if (!isApprover) {
      return _AgentCatalogList(agents: roomsState.agents);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: SegmentedButton<int>(
            segments: [
              ButtonSegment(
                value: 0,
                label: Text(
                  'Approvals (${_privateRequests.length + _pendingUsers.length})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: 1,
                label: Text('Audit (${roomsState.auditRooms.length})'),
              ),
              const ButtonSegment(value: 2, label: Text('Agents')),
            ],
            selected: {_section},
            onSelectionChanged: (s) => setState(() => _section = s.first),
          ),
        ),
        Expanded(
          child: switch (_section) {
            0 => _buildApprovalsList(context, user!),
            1 => _buildAuditList(context, roomsState.auditRooms),
            _ => _AgentCatalogList(agents: roomsState.agents),
          },
        ),
      ],
    );
  }

  Widget _buildApprovalsList(BuildContext context, PakarUser user) {
    return RefreshIndicator(
      onRefresh: _loadApprovals,
      child: _loadingApprovals
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
              children: [
                if (user.canApproveRegistration) ...[
                  Text(
                    'Registrasi User Baru (Khusus IT • ${_pendingUsers.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: PakarColors.amber,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_pendingUsers.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('Tidak ada antrean registrasi baru.'),
                      ),
                    )
                  else
                    for (final u in _pendingUsers)
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0x22F59E0B),
                            child: Icon(
                              Icons.person_add_alt_1,
                              color: PakarColors.amber,
                            ),
                          ),
                          title: Text(
                            u.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${u.departmentName} • ${u.jobTitle}\n${u.loginIdentifier}',
                          ),
                          isThreeLine: true,
                          trailing: FilledButton.tonal(
                            onPressed: () => _handleRegistrationDecision(u),
                            child: const Text('Proses'),
                          ),
                        ),
                      ),
                  const SizedBox(height: 16),
                ],
                Text(
                  'Request Private Chat (IT / BOD • ${_privateRequests.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: PakarColors.accent,
                  ),
                ),
                const SizedBox(height: 8),
                if (_privateRequests.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('Tidak ada pengajuan Private Chat tertunda.'),
                    ),
                  )
                else
                  for (final req in _privateRequests)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (req.isReactivate
                                            ? PakarColors.violet
                                            : PakarColors.accent)
                                        .withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    req.isReactivate
                                        ? 'AKTIVASI ULANG'
                                        : 'SESI BARU',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: req.isReactivate
                                          ? PakarColors.violet
                                          : PakarColors.accent,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  'Minta ${req.requestedHours} jam',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              req.topic,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Pemohon: ${req.requesterName} (${req.requesterDepartment}) • Agent: ${req.agentName}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Alasan: ${req.reason}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.72),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton(
                                onPressed: () => _handlePrivateDecision(req),
                                child: const Text('Tinjau & Putuskan'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
    );
  }

  Widget _buildAuditList(BuildContext context, List<PakarRoom> auditRooms) {
    return RefreshIndicator(
      onRefresh: () => ref.read(roomsProvider.notifier).refresh(),
      child: auditRooms.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(28),
              children: const [
                SizedBox(height: 60),
                Center(child: Text('Belum ada sesi Private Chat karyawan untuk diaudit.')),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
              itemCount: auditRooms.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final room = auditRooms[i];
                return Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(
                      Icons.policy_outlined,
                      color: room.state == 'active'
                          ? PakarColors.emerald
                          : PakarColors.darkTextSecondary,
                    ),
                    title: Text(
                      '${room.ownerName} — ${room.topic.isNotEmpty ? room.topic : room.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${room.departmentName} • Status: ${room.state.toUpperCase()} • ${room.messageCount} pesan',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ChatRoomScreen(initialRoom: room),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}

class _AgentCatalogList extends ConsumerWidget {
  const _AgentCatalogList({required this.agents});
  final List<PakarAgent> agents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (agents.isEmpty) {
      return const Center(
        child: Text('Belum ada Agent Hermes yang aktif untuk departemen Anda.'),
      );
    }
    final groupRooms = ref.watch(roomsProvider).groupRooms;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      itemCount: agents.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final agent = agents[index];
        final linkedGroup = groupRooms
            .where((r) => r.id == agent.groupRoomId)
            .firstOrNull;
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [PakarColors.accent, PakarColors.violet],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.smart_toy_outlined,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            agent.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '${agent.departmentName} • ${agent.mentionTag} • Profile: ${agent.profileName}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: PakarColors.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (agent.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(agent.description, style: const TextStyle(fontSize: 13)),
                ],
                if (agent.skills.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final skill in agent.skills)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(skill, style: const TextStyle(fontSize: 11.5)),
                        ),
                    ],
                  ),
                ],
                if (agent.promptStarters.isNotEmpty && linkedGroup != null) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Quick Prompt di Grup:',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final starter in agent.promptStarters)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(starter, style: const TextStyle(fontSize: 11.5)),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ChatRoomScreen(
                                  initialRoom: linkedGroup,
                                  initialPrompt: '${agent.mentionTag} $starter',
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (linkedGroup != null)
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ChatRoomScreen(initialRoom: linkedGroup),
                            ),
                          );
                        },
                        icon: const Icon(Icons.forum_outlined, size: 17),
                        label: const Text('Buka Grup'),
                      ),
                    const SizedBox(width: 6),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final created = await showModalBottomSheet<PakarRoom>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => PrivateRequestSheet(
                            agents: agents,
                            initialAgent: agent,
                          ),
                        );
                        if (created != null && context.mounted) {
                          ref.read(roomsProvider.notifier).refresh(silent: true);
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ChatRoomScreen(initialRoom: created),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.lock_outline, size: 16),
                      label: const Text('Private AI'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
