import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PakarSettings {
  const PakarSettings({
    this.themeMode = ThemeMode.dark,
    this.fontScale = 1.0,
    this.notificationsEnabled = true,
    this.serverBaseUrl = 'https://pm.stramm.co.id',
    this.odooDatabase = '',
    this.timeoutSeconds = 300,
    this.pollIntervalSeconds = 4,
    this.debugMode = false,
  });

  final ThemeMode themeMode;
  final double fontScale;
  final bool notificationsEnabled;

  // IT Technical Settings
  final String serverBaseUrl;
  final String odooDatabase;
  final int timeoutSeconds;
  final int pollIntervalSeconds;
  final bool debugMode;

  PakarSettings copyWith({
    ThemeMode? themeMode,
    double? fontScale,
    bool? notificationsEnabled,
    String? serverBaseUrl,
    String? odooDatabase,
    int? timeoutSeconds,
    int? pollIntervalSeconds,
    bool? debugMode,
  }) {
    return PakarSettings(
      themeMode: themeMode ?? this.themeMode,
      fontScale: fontScale ?? this.fontScale,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      serverBaseUrl: serverBaseUrl ?? this.serverBaseUrl,
      odooDatabase: odooDatabase ?? this.odooDatabase,
      timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
      pollIntervalSeconds: pollIntervalSeconds ?? this.pollIntervalSeconds,
      debugMode: debugMode ?? this.debugMode,
    );
  }
}

class AppSettingsStore {
  AppSettingsStore({FlutterSecureStorage? secureStorage})
      : _secure = secureStorage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _secure;

  static const String _kTheme = 'pakar_theme_mode';
  static const String _kFontScale = 'pakar_font_scale';
  static const String _kNotif = 'pakar_notif_enabled';
  static const String _kBaseUrl = 'pakar_server_base_url';
  static const String _kOdooDb = 'pakar_odoo_db';
  static const String _kTimeout = 'pakar_timeout_sec';
  static const String _kPoll = 'pakar_poll_sec';
  static const String _kDebug = 'pakar_debug_mode';

  static const String _kAuthToken = 'pakar_bearer_token';
  static const String _kItPassHash = 'pakar_it_offline_pass_hash';

  // SHA-256 of default bootstrap IT passcode ("PAKAR-IT-2026") for offline initial setup
  static String sha256Hex(String value) =>
      sha256.convert(utf8.encode(value.trim())).toString();

  static final String defaultOfflineItHash = sha256Hex('PAKAR-IT-2026');

  Future<PakarSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeStr = prefs.getString(_kTheme) ?? 'dark';
    final themeMode = switch (themeStr) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    return PakarSettings(
      themeMode: themeMode,
      fontScale: (prefs.getDouble(_kFontScale) ?? 1.0).clamp(0.85, 1.3),
      notificationsEnabled: prefs.getBool(_kNotif) ?? true,
      serverBaseUrl: (prefs.getString(_kBaseUrl) ?? 'https://pm.stramm.co.id')
          .trim()
          .replaceAll(RegExp(r'/+$'), ''),
      odooDatabase: (prefs.getString(_kOdooDb) ?? '').trim(),
      timeoutSeconds: (prefs.getInt(_kTimeout) ?? 300).clamp(15, 600),
      pollIntervalSeconds: (prefs.getInt(_kPoll) ?? 4).clamp(2, 30),
      debugMode: prefs.getBool(_kDebug) ?? false,
    );
  }

  Future<void> save(PakarSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    final themeStr = switch (settings.themeMode) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    await prefs.setString(_kTheme, themeStr);
    await prefs.setDouble(_kFontScale, settings.fontScale);
    await prefs.setBool(_kNotif, settings.notificationsEnabled);
    await prefs.setString(
      _kBaseUrl,
      settings.serverBaseUrl.trim().replaceAll(RegExp(r'/+$'), ''),
    );
    await prefs.setString(_kOdooDb, settings.odooDatabase.trim());
    await prefs.setInt(_kTimeout, settings.timeoutSeconds);
    await prefs.setInt(_kPoll, settings.pollIntervalSeconds);
    await prefs.setBool(_kDebug, settings.debugMode);
  }

  Future<String?> readToken() async {
    try {
      return await _secure.read(key: _kAuthToken);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_kAuthToken);
    }
  }

  Future<void> writeToken(String? token) async {
    try {
      if (token == null || token.isEmpty) {
        await _secure.delete(key: _kAuthToken);
      } else {
        await _secure.write(key: _kAuthToken, value: token);
      }
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      if (token == null || token.isEmpty) {
        await prefs.remove(_kAuthToken);
      } else {
        await prefs.setString(_kAuthToken, token);
      }
    }
  }

  Future<bool> verifyOfflineItPasscode(String candidate) async {
    String? stored;
    try {
      stored = await _secure.read(key: _kItPassHash);
    } catch (_) {
      stored = null;
    }
    final expected = (stored != null && stored.isNotEmpty)
        ? stored
        : defaultOfflineItHash;
    return sha256Hex(candidate) == expected;
  }

  Future<void> cacheVerifiedItPasscode(String passcode) async {
    try {
      await _secure.write(key: _kItPassHash, value: sha256Hex(passcode));
    } catch (_) {}
  }

  /// Parse QR / JSON provisioning payload generated by Odoo Settings.
  static Map<String, dynamic>? parseProvisioningPayload(String raw) {
    try {
      final decoded = jsonDecode(raw.trim());
      if (decoded is Map<String, dynamic> &&
          decoded['app'] == 'pakar' &&
          (decoded['base_url'] ?? '').toString().isNotEmpty) {
        return decoded;
      }
    } catch (_) {}
    return null;
  }
}
