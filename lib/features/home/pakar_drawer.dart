import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';
import '../cron/cron_schedule_screen.dart';
import '../settings/general_settings_screen.dart';
import '../settings/technical_settings_screen.dart';

class PakarDrawer extends ConsumerWidget {
  const PakarDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final notif = ref.watch(notificationServiceProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Drawer(
      backgroundColor: isDark ? PakarColors.darkSurface : Colors.white,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: PakarColors.accent.withValues(alpha: 0.18),
                        child: Text(
                          (user?.name.isNotEmpty == true
                                  ? user!.name.substring(0, 1)
                                  : 'P')
                              .toUpperCase(),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: PakarColors.accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user?.name ?? 'Pengguna PAKAR',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15.5,
                              ),
                            ),
                            Text(
                              user?.jobTitle.isNotEmpty == true
                                  ? user!.jobTitle
                                  : (user?.departmentName ?? ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? PakarColors.darkTextSecondary
                                    : PakarColors.lightTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _Pill(
                        label: user?.roleLabel ?? 'Staff',
                        color: PakarColors.accent,
                      ),
                      if (user != null && user.departmentName.isNotEmpty)
                        _Pill(
                          label: user.departmentName,
                          color: PakarColors.violet,
                        ),
                      _Pill(
                        label: notif.isFcmActive ? 'FCM Aktif' : 'Push Lokal',
                        color: notif.isFcmActive
                            ? PakarColors.emerald
                            : PakarColors.amber,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.schedule_rounded,
                      color: PakarColors.chartBlue,
                    ),
                    title: const Text('Jadwal & Pengingat (Cron)'),
                    subtitle: const Text('Notifikasi otomatis & sinkron Hermes'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CronScheduleScreen(),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.tune_rounded),
                    title: const Text('Settingan Umum'),
                    subtitle: const Text('Tema, ukuran teks, cache & update APK'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const GeneralSettingsScreen(),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.admin_panel_settings_outlined,
                      color: PakarColors.amber,
                    ),
                    title: const Text('Settingan Teknis (IT)'),
                    subtitle: const Text('Terkunci password khusus Tim IT'),
                    trailing: const Icon(Icons.lock_outline, size: 16),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const TechnicalSettingsScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: PakarColors.rose),
              title: const Text(
                'Keluar',
                style: TextStyle(
                  color: PakarColors.rose,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () async {
                Navigator.pop(context);
                await ref.read(authProvider.notifier).logout();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
