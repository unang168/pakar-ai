import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/storage/app_settings_store.dart';
import '../../core/theme/pakar_theme.dart';

class TechnicalSettingsScreen extends ConsumerStatefulWidget {
  const TechnicalSettingsScreen({super.key, this.initialUnlocked = false});

  final bool initialUnlocked;

  @override
  ConsumerState<TechnicalSettingsScreen> createState() =>
      _TechnicalSettingsScreenState();
}

class _TechnicalSettingsScreenState
    extends ConsumerState<TechnicalSettingsScreen> {
  late bool _unlocked;
  bool _verifying = false;
  bool _obscurePass = true;
  String? _gateError;
  final _passCtrl = TextEditingController();

  late TextEditingController _urlCtrl;
  late TextEditingController _dbCtrl;
  late TextEditingController _timeoutCtrl;
  late TextEditingController _pollCtrl;
  bool _testing = false;
  String? _healthResult;
  bool _healthOk = false;

  @override
  void initState() {
    super.initState();
    _unlocked = widget.initialUnlocked;
    final s = ref.read(settingsProvider);
    _urlCtrl = TextEditingController(text: s.serverBaseUrl);
    _dbCtrl = TextEditingController(text: s.odooDatabase);
    _timeoutCtrl = TextEditingController(text: '${s.timeoutSeconds}');
    _pollCtrl = TextEditingController(text: '${s.pollIntervalSeconds}');
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    _urlCtrl.dispose();
    _dbCtrl.dispose();
    _timeoutCtrl.dispose();
    _pollCtrl.dispose();
    super.dispose();
  }

  Future<void> _verifyItPasscode() async {
    final code = _passCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _gateError = 'Masukkan password setting teknis IT.');
      return;
    }
    setState(() {
      _verifying = true;
      _gateError = null;
    });

    final store = ref.read(settingsStoreProvider);
    final api = ref.read(apiClientProvider);

    // 1. Try online verification against Odoo server first
    try {
      await api.verifyItPasscode(code);
      await store.cacheVerifiedItPasscode(code);
      if (!mounted) return;
      setState(() {
        _unlocked = true;
        _verifying = false;
      });
      return;
    } catch (_) {
      // 2. Fallback to offline SHA-256 verification (for initial server setup before network is configured)
      final offlineOk = await store.verifyOfflineItPasscode(code);
      if (!mounted) return;
      if (offlineOk) {
        setState(() {
          _unlocked = true;
          _verifying = false;
        });
      } else {
        setState(() {
          _verifying = false;
          _gateError = 'Password IT salah (verifikasi server & offline gagal).';
        });
      }
    }
  }

  Future<void> _saveTechnicalConfig() async {
    final current = ref.read(settingsProvider);
    final next = current.copyWith(
      serverBaseUrl: _urlCtrl.text.trim().replaceAll(RegExp(r'/+$'), ''),
      odooDatabase: _dbCtrl.text.trim(),
      timeoutSeconds: (int.tryParse(_timeoutCtrl.text.trim()) ?? 90).clamp(15, 300),
      pollIntervalSeconds: (int.tryParse(_pollCtrl.text.trim()) ?? 4).clamp(2, 30),
    );
    await ref.read(settingsProvider.notifier).update(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Konfigurasi teknis IT disimpan.')),
    );
  }

  Future<void> _testConnection() async {
    await _saveTechnicalConfig();
    setState(() {
      _testing = true;
      _healthResult = null;
    });
    try {
      final health = await ref.read(apiClientProvider).checkItHealth();
      if (!mounted) return;
      final hermesOk = health['hermes_ok'] == true;
      final fcm = health['fcm_enabled'] == true ? 'Aktif' : 'Belum diaktifkan';
      final agents = health['agent_count'] ?? 0;
      setState(() {
        _testing = false;
        _healthOk = hermesOk;
        _healthResult =
            'Odoo: OK • Hermes: ${hermesOk ? "OK" : "Gagal"} ($agents agent aktif) • FCM: $fcm\n${health['hermes_message'] ?? ''}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _healthOk = false;
        _healthResult = 'Gagal terhubung ke Odoo: $e';
      });
    }
  }

  Future<void> _importProvisioningJson() async {
    final pasteCtrl = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Provisioning JSON / QR'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Tempel JSON dari Odoo (Pengaturan PAKAR -> QR Provisioning) untuk auto-isi URL server & timeout.',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pasteCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: '{"app":"pakar","version":1,"base_url":"https://..."}',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, pasteCtrl.text.trim()),
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
    if (raw == null || raw.isEmpty) return;
    final parsed = AppSettingsStore.parseProvisioningPayload(raw);
    if (parsed == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Format payload provisioning PAKAR tidak valid.')),
      );
      return;
    }
    setState(() {
      _urlCtrl.text = (parsed['base_url'] ?? '').toString();
      if (parsed['timeout_seconds'] != null) {
        _timeoutCtrl.text = parsed['timeout_seconds'].toString();
      }
    });
    await _saveTechnicalConfig();
  }

  @override
  Widget build(BuildContext context) {
    if (!_unlocked) {
      return _buildPasscodeGate(context);
    }

    final settings = ref.watch(settingsProvider);
    final notif = ref.watch(notificationServiceProvider);
    final logs = ref.watch(apiClientProvider).debugLogs;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settingan Teknis (IT)'),
        actions: [
          IconButton(
            tooltip: 'Import Provisioning JSON',
            onPressed: _importProvisioningJson,
            icon: const Icon(Icons.qr_code_scanner_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Koneksi Middleware Odoo 18 ⇄ Hermes',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: PakarColors.amber,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _urlCtrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Server Base URL (Odoo HTTPS)',
                      hintText: 'https://pakar.kantoranda.com',
                      prefixIcon: Icon(Icons.dns_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _dbCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Odoo Database Name (Opsional)',
                      hintText: 'Kosongkan jika pakai dbfilter tunggal',
                      prefixIcon: Icon(Icons.storage_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _timeoutCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Timeout (detik)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _pollCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Sync Poll (detik)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _testing ? null : _testConnection,
                          icon: _testing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.wifi_tethering_rounded),
                          label: const Text('Test Koneksi'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _saveTechnicalConfig,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Simpan'),
                        ),
                      ),
                    ],
                  ),
                  if (_healthResult != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (_healthOk ? PakarColors.emerald : PakarColors.rose)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _healthResult!,
                        style: TextStyle(
                          fontSize: 12,
                          color: _healthOk ? PakarColors.emerald : PakarColors.rose,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Status Push Notification (2 Lapis — Rp 0)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    notif.isFcmActive
                        ? 'Lapis 2 Firebase FCM: AKTIF\nToken: ${(notif.fcmToken ?? "").length > 26 ? "${notif.fcmToken!.substring(0, 26)}..." : (notif.fcmToken ?? "-")}'
                        : 'Lapis 1 Lokal Aktif • Lapis 2 Firebase FCM belum terpasang (tambahkan android/app/google-services.json).',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tampilkan Log Jaringan (Debug)'),
                    value: settings.debugMode,
                    onChanged: (v) {
                      ref
                          .read(settingsProvider.notifier)
                          .update(settings.copyWith(debugMode: v));
                    },
                  ),
                ],
              ),
            ),
          ),
          if (settings.debugMode) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Log Jaringan (${logs.length})',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextButton(
                          onPressed: () {
                            ref.read(apiClientProvider).clearLogs();
                            setState(() {});
                          },
                          child: const Text('Bersihkan'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final line in logs.take(25))
                      Text(
                        line,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: PakarColors.rose),
            onPressed: () async {
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) Navigator.of(context).pop();
            },
            icon: const Icon(Icons.phonelink_erase_rounded),
            label: const Text('Unbind Perangkat / Reset Sesi Login'),
          ),
        ],
      ),
    );
  }

  Widget _buildPasscodeGate(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kunci Setting Teknis IT')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.admin_panel_settings_rounded,
                  size: 54,
                  color: PakarColors.amber,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Area Khusus Tim IT',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Masukkan Password Setting Teknis IT untuk mengatur URL server Odoo, provisioning QR, koneksi Hermes, dan log diagnostik.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscurePass,
                  onSubmitted: (_) => _verifyItPasscode(),
                  decoration: InputDecoration(
                    labelText: 'Password IT',
                    prefixIcon: const Icon(Icons.vpn_key_outlined),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePass = !_obscurePass),
                      icon: Icon(
                        _obscurePass
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                ),
                if (_gateError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _gateError!,
                    style: const TextStyle(color: PakarColors.rose, fontSize: 12.5),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _verifying ? null : _verifyItPasscode,
                  child: _verifying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Buka Settingan Teknis'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
