import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/pakar_version.dart';
import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';

/// Full-screen non-dismissible gate displayed whenever a newer mandatory PAKAR
/// version is published on the server. Prevents using the app until upgraded.
class ForceUpdateScreen extends ConsumerStatefulWidget {
  const ForceUpdateScreen({super.key, required this.latest});

  final AppReleaseInfo latest;

  @override
  ConsumerState<ForceUpdateScreen> createState() => _ForceUpdateScreenState();
}

class _ForceUpdateScreenState extends ConsumerState<ForceUpdateScreen> {
  bool _rechecking = false;

  Future<void> _openDownload() async {
    final url = widget.latest.downloadUrl.trim();
    final uri = Uri.tryParse(url);
    if (uri == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('URL unduh APK tidak valid.')),
      );
      return;
    }
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Browser tidak dapat dibuka otomatis. Link APK disalin ke clipboard.',
          ),
        ),
      );
    }
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.latest.downloadUrl));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Link unduh APK disalin ke clipboard.')),
    );
  }

  Future<void> _recheckVersion() async {
    if (_rechecking) return;
    setState(() => _rechecking = true);
    await ref.read(appUpdateProvider.notifier).checkNow(force: true);
    if (!mounted) return;
    setState(() => _rechecking = false);
    final stillOutdated = ref.read(appUpdateProvider).updateRequired;
    if (stillOutdated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Aplikasi masih v${PakarVersion.name}. Silakan install v${widget.latest.versionName} terlebih dahulu.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final latest = widget.latest;
    final subtleText = isDark
        ? PakarColors.darkTextSecondary
        : PakarColors.lightTextSecondary;

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Image.asset(
                              'assets/images/pakar_icon.png',
                              width: 74,
                              height: 74,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            right: -6,
                            bottom: -6,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: const BoxDecoration(
                                color: PakarColors.amber,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.system_update_rounded,
                                size: 16,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: PakarColors.amber.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: PakarColors.amber.withValues(alpha: 0.45),
                          ),
                        ),
                        child: const Text(
                          'UPDATE WAJIB TERSEDIA',
                          style: TextStyle(
                            color: PakarColors.amber,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Upgrade PAKAR ke v${latest.versionName}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Versi aplikasi PAKAR di perangkat ini sudah usang dan tidak dapat digunakan sebelum diperbarui ke versi terbaru.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: subtleText,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? PakarColors.darkSurface
                            : PakarColors.lightSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark
                              ? PakarColors.darkBorder
                              : PakarColors.lightBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  'Versi Terpasang',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: subtleText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'v${PakarVersion.name}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: PakarColors.rose,
                                  ),
                                ),
                                Text(
                                  'Build ${PakarVersion.code}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: subtleText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: subtleText,
                            size: 20,
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  'Versi Terbaru',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: subtleText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'v${latest.versionName}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: PakarColors.emerald,
                                  ),
                                ),
                                Text(
                                  'Build ${latest.versionCode}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: subtleText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (latest.changelog.trim().isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? PakarColors.darkSurface
                              : PakarColors.lightSurface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark
                                ? PakarColors.darkBorder
                                : PakarColors.lightBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Yang Baru di Versi Ini',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: PakarColors.accent,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              latest.changelog.trim(),
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.48,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: PakarColors.emerald,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _openDownload,
                      icon: const Icon(Icons.download_rounded),
                      label: Text(
                        'Unduh & Upgrade ke v${latest.versionName}',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _copyLink,
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Salin Link'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _rechecking ? null : _recheckVersion,
                            icon: _rechecking
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Cek Ulang'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
