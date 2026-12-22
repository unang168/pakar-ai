import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';

class CronScheduleScreen extends ConsumerStatefulWidget {
  const CronScheduleScreen({super.key, this.initialRoom});

  final PakarRoom? initialRoom;

  @override
  ConsumerState<CronScheduleScreen> createState() => _CronScheduleScreenState();
}

class _CronScheduleScreenState extends ConsumerState<CronScheduleScreen> {
  bool _loading = true;
  bool _canCreatePrivate = false;
  List<PakarScheduledJob> _jobs = const [];
  List<PakarScheduledJob> _hermesJobs = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(apiClientProvider)
          .fetchCrons(roomId: widget.initialRoom?.id);
      if (!mounted) return;
      setState(() {
        _canCreatePrivate = res.canCreatePrivateCron;
        _jobs = res.jobs;
        _hermesJobs = res.hermesNativeJobs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _openCreateSheet() async {
    final roomsState = ref.read(roomsProvider);
    final allowedRooms = <PakarRoom>[
      ...roomsState.groupRooms,
      if (_canCreatePrivate)
        ...roomsState.privateRooms.where((r) => r.state == 'active'),
    ];
    if (allowedRooms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada ruang chat tujuan yang aktif.')),
      );
      return;
    }

    final created = await showModalBottomSheet<PakarScheduledJob>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CreateCronSheet(
        allowedRooms: allowedRooms,
        initialRoom: widget.initialRoom,
        canCreatePrivate: _canCreatePrivate,
      ),
    );
    if (created != null && mounted) {
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Jadwal "${created.name}" aktif (${created.scheduleLabel}).'),
        ),
      );
    }
  }

  Future<void> _toggleJob(PakarScheduledJob job) async {
    try {
      await ref.read(apiClientProvider).toggleCron(job.id);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _runNow(PakarScheduledJob job) async {
    try {
      await ref.read(apiClientProvider).runCronNow(job.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Menjalankan "${job.name}" sekarang — hasil akan muncul di ${job.roomName}.',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _deleteJob(PakarScheduledJob job) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Jadwal Cron?'),
        content: Text('Jadwal "${job.name}" (${job.scheduleLabel}) akan dihapus permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PakarColors.rose),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ref.read(apiClientProvider).deleteCron(job.id);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Jadwal & Pengingat (Cron)',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
            ),
            if (widget.initialRoom != null)
              Text(
                widget.initialRoom!.name,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark
                      ? PakarColors.darkTextSecondary
                      : PakarColors.lightTextSecondary,
                ),
              ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PakarColors.accent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: PakarColors.accent.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          _canCreatePrivate
                              ? 'Sebagai ${user?.roleLabel}, Anda dapat membuat jadwal otomatis di Group Departemen maupun Private AI pribadi. Sistem otomatis mengecek agar tidak ada jadwal ganda.'
                              : 'Anda dapat membuat jadwal otomatis untuk Group Departemen (langsung aktif dengan pengecekan anti-duplikat). Anda juga bisa meminta langsung lewat chat ke @agent.',
                          style: const TextStyle(fontSize: 12.5, height: 1.4),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Jadwal PAKAR (${_jobs.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_jobs.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'Belum ada jadwal cron custom dari PAKAR. Ketuk "+ Buat Jadwal" atau minta langsung di chat ke @agent.',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        )
                      else
                        for (final job in _jobs)
                          _CronJobCard(
                            job: job,
                            canManage: (user?.canApprovePrivate ?? false) ||
                                job.ownerUserId == user?.id,
                            onToggle: () => _toggleJob(job),
                            onRunNow: () => _runNow(job),
                            onDelete: () => _deleteJob(job),
                          ),
                      if (_hermesJobs.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Text(
                          'Cron Otomatis dari Server Hermes (${_hermesJobs.length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: PakarColors.emerald,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Semua cron aktif di server Hermes otomatis diteruskan ke Group Chat & Push Notification PAKAR.',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? PakarColors.darkTextSecondary
                                : PakarColors.lightTextSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final hj in _hermesJobs)
                          Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: const Icon(
                                Icons.sync_rounded,
                                color: PakarColors.emerald,
                              ),
                              title: Text(
                                hj.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                '${hj.roomName} • ${hj.cronExpression} WIB\nOtomatis tersinkron dari Hermes',
                                style: const TextStyle(fontSize: 12),
                              ),
                              isThreeLine: true,
                            ),
                          ),
                      ],
                    ],
                  ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateSheet,
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('Buat Jadwal'),
      ),
    );
  }
}

class _CronJobCard extends StatelessWidget {
  const _CronJobCard({
    required this.job,
    required this.canManage,
    required this.onToggle,
    required this.onRunNow,
    required this.onDelete,
  });

  final PakarScheduledJob job;
  final bool canManage;
  final VoidCallback onToggle;
  final VoidCallback onRunNow;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final nextStr = job.nextRunAt != null
        ? DateFormat('dd/MM HH:mm').format(job.nextRunAt!)
        : '-';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    job.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                Switch(
                  value: job.active,
                  onChanged: canManage ? (_) => onToggle() : null,
                ),
              ],
            ),
            Text(
              '${job.scheduleLabel} • ${job.roomName}${job.roomType == "private_ai" ? " (Pribadi)" : ""}',
              style: const TextStyle(
                fontSize: 12.5,
                color: PakarColors.chartBlue,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              job.prompt,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Berikutnya: $nextStr • ${job.runCount}x jalan',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PakarColors.darkTextSecondary,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: onRunNow,
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: const Text('Tes'),
                ),
                if (canManage)
                  IconButton(
                    tooltip: 'Hapus',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 19,
                      color: PakarColors.rose,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateCronSheet extends ConsumerStatefulWidget {
  const _CreateCronSheet({
    required this.allowedRooms,
    this.initialRoom,
    required this.canCreatePrivate,
  });

  final List<PakarRoom> allowedRooms;
  final PakarRoom? initialRoom;
  final bool canCreatePrivate;

  @override
  ConsumerState<_CreateCronSheet> createState() => _CreateCronSheetState();
}

class _CreateCronSheetState extends ConsumerState<_CreateCronSheet> {
  final _formKey = GlobalKey<FormState>();
  late PakarRoom _selectedRoom;
  final _nameCtrl = TextEditingController();
  final _promptCtrl = TextEditingController();
  final _customCronCtrl = TextEditingController(text: '30 8 * * 1-5');

  String _freq = 'weekdays'; // weekdays | daily | weekly | monthly | custom
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 30);
  int _weekday = 1; // 1=Sen .. 6=Sab, 0=Min
  int _monthDay = 1;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedRoom = widget.allowedRooms
            .where((r) => r.id == widget.initialRoom?.id)
            .firstOrNull ??
        widget.allowedRooms.first;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _promptCtrl.dispose();
    _customCronCtrl.dispose();
    super.dispose();
  }

  String _buildCronExpression() {
    final m = _time.minute;
    final h = _time.hour;
    return switch (_freq) {
      'daily' => '$m $h * * *',
      'weekdays' => '$m $h * * 1-5',
      'weekly' => '$m $h * * $_weekday',
      'monthly' => '$m $h $_monthDay * *',
      _ => _customCronCtrl.text.trim(),
    };
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final job = await ref.read(apiClientProvider).createCron(
            roomId: _selectedRoom.id,
            name: _nameCtrl.text.trim(),
            prompt: _promptCtrl.text.trim(),
            cronExpression: _buildCronExpression(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(job);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Buat Jadwal Notifikasi Otomatis',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PakarColors.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: PakarColors.amber.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: PakarColors.amber, fontSize: 12.5),
                  ),
                ),
              DropdownButtonFormField<PakarRoom>(
                initialValue: _selectedRoom,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ruang Tujuan'),
                items: widget.allowedRooms
                    .map(
                      (r) => DropdownMenuItem(
                        value: r,
                        child: Text(
                          r.isPrivate
                              ? '🔒 Pribadi: ${r.topic.isNotEmpty ? r.topic : r.name}'
                              : '👥 ${r.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedRoom = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Jadwal',
                  hintText: 'Contoh: Rekap TDL Jatuh Tempo',
                ),
                validator: (v) => (v == null || v.trim().length < 3)
                    ? 'Nama jadwal wajib diisi'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _promptCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Instruksi untuk Agent Hermes',
                  hintText:
                      'Contoh: Rekap semua priority task yang mendekati deadline bulan ini dalam bentuk tabel dan grafik.',
                ),
                validator: (v) => (v == null || v.trim().length < 5)
                    ? 'Instruksi prompt wajib diisi'
                    : null,
              ),
              const SizedBox(height: 14),
              const Text(
                'Frekuensi Jadwal (WIB)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in const [
                    ('weekdays', 'Sen–Jum'),
                    ('daily', 'Setiap Hari'),
                    ('weekly', 'Mingguan'),
                    ('monthly', 'Bulanan'),
                    ('custom', 'Custom Cron'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _freq == entry.$1,
                      onSelected: (_) => setState(() => _freq = entry.$1),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_freq != 'custom') ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.access_time_rounded),
                  title: const Text('Jam Eksekusi (WIB)'),
                  trailing: FilledButton.tonal(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: _time,
                      );
                      if (picked != null) setState(() => _time = picked);
                    },
                    child: Text(
                      '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')} WIB',
                    ),
                  ),
                ),
                if (_freq == 'weekly')
                  DropdownButtonFormField<int>(
                    initialValue: _weekday,
                    decoration: const InputDecoration(labelText: 'Hari'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('Senin')),
                      DropdownMenuItem(value: 2, child: Text('Selasa')),
                      DropdownMenuItem(value: 3, child: Text('Rabu')),
                      DropdownMenuItem(value: 4, child: Text('Kamis')),
                      DropdownMenuItem(value: 5, child: Text('Jumat')),
                      DropdownMenuItem(value: 6, child: Text('Sabtu')),
                      DropdownMenuItem(value: 0, child: Text('Minggu')),
                    ],
                    onChanged: (v) => setState(() => _weekday = v ?? 1),
                  ),
                if (_freq == 'monthly')
                  DropdownButtonFormField<int>(
                    initialValue: _monthDay,
                    decoration: const InputDecoration(labelText: 'Tanggal Tiap Bulan'),
                    items: [
                      for (var d = 1; d <= 28; d++)
                        DropdownMenuItem(value: d, child: Text('Tanggal $d')),
                    ],
                    onChanged: (v) => setState(() => _monthDay = v ?? 1),
                  ),
              ] else
                TextFormField(
                  controller: _customCronCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Cron 5-field (WIB)',
                    hintText: '30 8 * * 1-5',
                  ),
                ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Aktifkan Jadwal Sekarang',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
