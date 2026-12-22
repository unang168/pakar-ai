import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';

class PrivateRequestSheet extends ConsumerStatefulWidget {
  const PrivateRequestSheet({
    super.key,
    required this.agents,
    this.existingRoom,
    this.initialAgent,
  });

  final List<PakarAgent> agents;
  final PakarRoom? existingRoom;
  final PakarAgent? initialAgent;

  bool get isReactivate => existingRoom != null;

  @override
  ConsumerState<PrivateRequestSheet> createState() =>
      _PrivateRequestSheetState();
}

class _PrivateRequestSheetState extends ConsumerState<PrivateRequestSheet> {
  final _formKey = GlobalKey<FormState>();
  late PakarAgent? _selectedAgent;
  final _topicCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  int _selectedHours = 24;
  bool _submitting = false;
  String? _error;

  static const List<int> _hourPresets = [4, 12, 24, 48, 72];

  @override
  void initState() {
    super.initState();
    _selectedAgent = widget.initialAgent ??
        widget.existingRoom?.agent ??
        (widget.agents.isNotEmpty ? widget.agents.first : null);
    if (widget.existingRoom != null) {
      _topicCtrl.text = widget.existingRoom!.topic;
    }
  }

  @override
  void dispose() {
    _topicCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final user = ref.read(authProvider).user;
    final isInstant = !widget.isReactivate && (user?.canAutoApprovePrivate ?? false);

    if (!isInstant && !_formKey.currentState!.validate()) return;
    if (_selectedAgent == null && !widget.isReactivate) {
      setState(() => _error = 'Pilih agent departemen terlebih dahulu.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final api = ref.read(apiClientProvider);
      if (widget.isReactivate) {
        final updatedRoom = await api.requestReactivateRoom(
          widget.existingRoom!.id,
          reason: _reasonCtrl.text.trim(),
          requestedHours: _selectedHours,
        );
        if (!mounted) return;
        Navigator.of(context).pop(updatedRoom);
      } else {
        final result = await api.requestPrivateSession(
          agentId: _selectedAgent!.id,
          topic: _topicCtrl.text.trim(),
          reason: _reasonCtrl.text.trim(),
          requestedHours: _selectedHours,
        );
        if (!mounted) return;
        Navigator.of(context).pop(result.room);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final isInstant =
        !widget.isReactivate && (user?.canAutoApprovePrivate ?? false);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    widget.isReactivate
                        ? Icons.lock_open_rounded
                        : (isInstant
                            ? Icons.bolt_rounded
                            : Icons.lock_clock_outlined),
                    color: isInstant ? PakarColors.emerald : PakarColors.accent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.isReactivate
                          ? 'Aktivasi Ulang Sesi Private'
                          : (isInstant
                              ? 'Mulai Private AI (Auto-Approved)'
                              : 'Ajukan Sesi Private AI'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.isReactivate
                    ? 'Sesi "${widget.existingRoom!.topic}" akan dibuka kembali dengan riwayat percakapan yang sama setelah disetujui IT/BOD.'
                    : (isInstant
                        ? 'Sebagai ${user!.roleLabel}, Anda dapat langsung memulai Private AI Chat dengan agent departemen mana pun.'
                        : 'Sesi Private AI memerlukan persetujuan IT/BOD, memiliki masa aktif terbatas, dan terekam pada audit log middleware.'),
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 16),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PakarColors.rose.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: PakarColors.rose, fontSize: 12.5),
                  ),
                ),
              if (!widget.isReactivate) ...[
                DropdownButtonFormField<PakarAgent>(
                  initialValue: _selectedAgent,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Agent Departemen',
                    prefixIcon: Icon(Icons.smart_toy_outlined),
                  ),
                  items: widget.agents
                      .map(
                        (a) => DropdownMenuItem(
                          value: a,
                          child: Text(
                            '${a.name} (${a.departmentName})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedAgent = v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _topicCtrl,
                  decoration: InputDecoration(
                    labelText: isInstant
                        ? 'Topik / Judul Sesi (Opsional)'
                        : 'Topik Pekerjaan',
                    hintText: 'Contoh: Analisis Rekap Budget Q4',
                  ),
                  validator: isInstant
                      ? null
                      : (v) => (v == null || v.trim().length < 3)
                          ? 'Topik pekerjaan wajib diisi'
                          : null,
                ),
                const SizedBox(height: 12),
              ],
              if (!isInstant) ...[
                TextFormField(
                  controller: _reasonCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: widget.isReactivate
                        ? 'Alasan Aktivasi Ulang'
                        : 'Alasan Kebutuhan Private Chat',
                    hintText:
                        'Jelaskan kebutuhan pekerjaan sehingga tidak dibahas di Group Chat...',
                  ),
                  validator: (v) => (v == null || v.trim().length < 5)
                      ? 'Mohon jelaskan alasan kebutuhan pekerjaan'
                      : null,
                ),
                const SizedBox(height: 14),
                const Text(
                  'Durasi Aktif yang Diminta',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final h in _hourPresets)
                      ChoiceChip(
                        label: Text(h >= 24 ? '${h ~/ 24} Hari ($h jam)' : '$h Jam'),
                        selected: _selectedHours == h,
                        onSelected: (_) => setState(() => _selectedHours = h),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.isReactivate
                            ? 'Kirim Request Aktivasi Ulang'
                            : (isInstant
                                ? 'Buka Private AI Sekarang'
                                : 'Kirim Pengajuan ke IT / BOD'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
