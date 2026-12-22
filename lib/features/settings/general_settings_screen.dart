import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/pakar_version.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';

class GeneralSettingsScreen extends ConsumerStatefulWidget {
  const GeneralSettingsScreen({super.key});

  @override
  ConsumerState<GeneralSettingsScreen> createState() =>
      _GeneralSettingsScreenState();
}

class _GeneralSettingsScreenState extends ConsumerState<GeneralSettingsScreen> {
  static const int currentVersionCode = PakarVersion.code;
  static const String currentVersionName = PakarVersion.name;

  bool _checkingUpdate = false;

  Future<void> _clearCache() async {
    try {
      final dir = await getTemporaryDirectory();
      final cacheDir = Directory(p.join(dir.path, 'pakar_cache'));
      if (await cacheDir.exists()) {
        await cacheDir.delete(recursive: true);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cache preview PDF & Excel dibersihkan.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membersihkan cache: $e')),
      );
    }
  }

  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    try {
      final res =
          await ref.read(apiClientProvider).checkAppVersion(currentVersionCode);
      if (!mounted) return;
      setState(() => _checkingUpdate = false);
      if (!res.hasUpdate || res.latest == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PAKAR Anda sudah versi terbaru ($currentVersionName).')),
        );
        return;
      }
      final latest = res.latest!;
      if (res.forceUpdate || latest.isMandatory) {
        ref.read(appUpdateProvider.notifier).markUpdateRequired(latest);
        return;
      }
      final download = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Update PAKAR v${latest.versionName} Tersedia'),
          content: Text(
            latest.changelog.isNotEmpty
                ? latest.changelog
                : 'Versi terbaru APK PAKAR siap diunduh.',
          ),
          actions: [
            if (!latest.isMandatory)
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Nanti'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Unduh APK'),
            ),
          ],
        ),
      );
      if (download == true) {
        final uri = Uri.tryParse(latest.downloadUrl);
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _checkingUpdate = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memeriksa update: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final user = ref.watch(authProvider).user;

    return Scaffold(
      appBar: AppBar(title: const Text('Settingan Umum')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (user != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Profil Karyawan (Tersinkron Odoo HR)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: PakarColors.accent,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _ProfileRow(label: 'Nama', value: user.name),
                    _ProfileRow(label: 'Departemen', value: user.departmentName),
                    _ProfileRow(label: 'Jabatan', value: user.jobTitle),
                    _ProfileRow(label: 'Role PAKAR', value: user.roleLabel),
                    if (user.accessibleDepartments.length > 1)
                      _ProfileRow(
                        label: 'Akses Dept',
                        value: user.accessibleDepartments
                            .map((d) => d.shortName)
                            .join(', '),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tampilan & Kenyamanan',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Gelap'),
                        icon: Icon(Icons.dark_mode_outlined, size: 16),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Terang'),
                        icon: Icon(Icons.light_mode_outlined, size: 16),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('Sistem'),
                        icon: Icon(Icons.brightness_auto_outlined, size: 16),
                      ),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (sel) {
                      ref
                          .read(settingsProvider.notifier)
                          .update(settings.copyWith(themeMode: sel.first));
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Ukuran Teks Chat'),
                      Text(
                        '${(settings.fontScale * 100).round()}%',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.fontScale,
                    min: 0.85,
                    max: 1.25,
                    divisions: 8,
                    onChanged: (v) {
                      ref
                          .read(settingsProvider.notifier)
                          .update(settings.copyWith(fontScale: v));
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Notifikasi Pesan & Approval'),
                    subtitle: const Text('Tampilkan notifikasi lokal & FCM'),
                    value: settings.notificationsEnabled,
                    onChanged: (val) {
                      ref.read(settingsProvider.notifier).update(
                            settings.copyWith(notificationsEnabled: val),
                          );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.cleaning_services_outlined),
                  title: const Text('Bersihkan Cache Dokumen'),
                  subtitle: const Text('Hapus salinan sementara preview PDF/Excel'),
                  onTap: _clearCache,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.system_update_outlined),
                  title: const Text('Cek Update APK PAKAR'),
                  subtitle: const Text('Versi terpasang: $currentVersionName (Build $currentVersionCode)'),
                  trailing: _checkingUpdate
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _checkingUpdate ? null : _checkUpdate,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: PakarColors.darkTextSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
