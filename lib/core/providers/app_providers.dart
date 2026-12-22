import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/pakar_version.dart';
import '../models/pakar_models.dart';
import '../network/pakar_api_client.dart';
import '../notifications/notification_service.dart';
import '../storage/app_settings_store.dart';

final settingsStoreProvider = Provider<AppSettingsStore>(
  (ref) => AppSettingsStore(),
);

final notificationServiceProvider = Provider<PakarNotificationService>(
  (ref) => PakarNotificationService(),
);

class SettingsNotifier extends Notifier<PakarSettings> {
  @override
  PakarSettings build() {
    _loadAsync();
    return const PakarSettings();
  }

  Future<void> _loadAsync() async {
    final loaded = await ref.read(settingsStoreProvider).load();
    state = loaded;
  }

  Future<void> update(PakarSettings next) async {
    state = next;
    await ref.read(settingsStoreProvider).save(next);
    ref.read(apiClientProvider).updateConfig(settings: next);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, PakarSettings>(
  SettingsNotifier.new,
);

final apiClientProvider = Provider<PakarApiClient>((ref) {
  final settings = ref.read(settingsProvider);
  return PakarApiClient(settings: settings);
});

class AppUpdateState {
  const AppUpdateState({
    this.checking = false,
    this.updateRequired = false,
    this.latest,
    this.lastCheckedAt,
    this.notifiedVersionCode,
  });

  final bool checking;
  final bool updateRequired;
  final AppReleaseInfo? latest;
  final DateTime? lastCheckedAt;
  final int? notifiedVersionCode;

  AppUpdateState copyWith({
    bool? checking,
    bool? updateRequired,
    AppReleaseInfo? latest,
    bool clearLatest = false,
    DateTime? lastCheckedAt,
    int? notifiedVersionCode,
  }) {
    return AppUpdateState(
      checking: checking ?? this.checking,
      updateRequired: updateRequired ?? this.updateRequired,
      latest: clearLatest ? null : (latest ?? this.latest),
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      notifiedVersionCode: notifiedVersionCode ?? this.notifiedVersionCode,
    );
  }
}

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  @override
  AppUpdateState build() => const AppUpdateState();

  Future<void> checkNow({bool force = false}) async {
    if (state.checking) return;
    final now = DateTime.now();
    if (!force &&
        state.lastCheckedAt != null &&
        now.difference(state.lastCheckedAt!) < const Duration(seconds: 20)) {
      return;
    }

    state = state.copyWith(checking: true);
    try {
      final res = await ref.read(apiClientProvider).checkAppVersion(
            PakarVersion.code,
            currentVersionName: PakarVersion.name,
          );
      if (res.hasUpdate && res.latest != null) {
        markUpdateRequired(res.latest!);
        state = state.copyWith(checking: false, lastCheckedAt: now);
      } else {
        state = state.copyWith(
          checking: false,
          updateRequired: false,
          clearLatest: true,
          lastCheckedAt: now,
        );
      }
    } catch (_) {
      state = state.copyWith(checking: false, lastCheckedAt: now);
    }
  }

  void markUpdateRequired(AppReleaseInfo latest) {
    final alreadyNotified = state.notifiedVersionCode == latest.versionCode;
    state = state.copyWith(
      updateRequired: true,
      latest: latest,
      notifiedVersionCode: latest.versionCode,
    );
    if (!alreadyNotified) {
      unawaited(
        ref.read(notificationServiceProvider).showLocalNotification(
          title: 'Update Wajib PAKAR v${latest.versionName}',
          body:
              'Versi baru PAKAR tersedia (v${latest.versionName}). Aplikasi wajib diperbarui sebelum digunakan.',
          data: {
            'type': 'app_update',
            'version_name': latest.versionName,
            'version_code': '${latest.versionCode}',
            'download_url': latest.downloadUrl,
          },
        ),
      );
    }
  }
}

final appUpdateProvider = NotifierProvider<AppUpdateNotifier, AppUpdateState>(
  AppUpdateNotifier.new,
);

class AuthState {
  const AuthState({
    this.initialized = false,
    this.loading = false,
    this.token,
    this.user,
    this.approvalsSummary = const ApprovalsSummary(),
    this.error,
  });

  final bool initialized;
  final bool loading;
  final String? token;
  final PakarUser? user;
  final ApprovalsSummary approvalsSummary;
  final String? error;

  bool get isAuthenticated => token != null && token!.isNotEmpty && user != null;

  AuthState copyWith({
    bool? initialized,
    bool? loading,
    String? token,
    bool clearToken = false,
    PakarUser? user,
    bool clearUser = false,
    ApprovalsSummary? approvalsSummary,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      initialized: initialized ?? this.initialized,
      loading: loading ?? this.loading,
      token: clearToken ? null : (token ?? this.token),
      user: clearUser ? null : (user ?? this.user),
      approvalsSummary: approvalsSummary ?? this.approvalsSummary,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    _bootstrap();
    return const AuthState();
  }

  Future<void> _bootstrap() async {
    final store = ref.read(settingsStoreProvider);
    final loadedSettings = await store.load();
    await ref.read(settingsProvider.notifier).update(loadedSettings);

    final notif = ref.read(notificationServiceProvider);
    await notif.initialize();

    final api = ref.read(apiClientProvider);
    api.onUpdateRequired = (latest) {
      ref.read(appUpdateProvider.notifier).markUpdateRequired(latest);
    };

    // Auto-detect mandatory app upgrade immediately upon launch
    await ref.read(appUpdateProvider.notifier).checkNow(force: true);

    final savedToken = await store.readToken();
    if (ref.read(appUpdateProvider).updateRequired) {
      state = state.copyWith(initialized: true, token: savedToken);
      return;
    }
    if (savedToken == null || savedToken.isEmpty) {
      state = state.copyWith(initialized: true);
      return;
    }

    api.updateConfig(settings: loadedSettings, bearerToken: savedToken);
    try {
      final me = await api.fetchMe();
      state = state.copyWith(
        initialized: true,
        token: savedToken,
        user: me.user,
        approvalsSummary: me.approvalsSummary,
        clearError: true,
      );
      unawaited(_syncFcmToken());
    } on PakarApiException catch (e) {
      if (e.statusCode == 401) {
        await store.writeToken(null);
        api.clearToken();
        state = state.copyWith(initialized: true, clearToken: true, clearUser: true);
      } else {
        state = state.copyWith(initialized: true, token: savedToken, error: e.message);
      }
    } catch (e) {
      state = state.copyWith(initialized: true, token: savedToken, error: e.toString());
    }
  }

  Future<void> _syncFcmToken() async {
    final fcmToken = ref.read(notificationServiceProvider).fcmToken;
    if (fcmToken != null && fcmToken.isNotEmpty) {
      try {
        await ref.read(apiClientProvider).syncFcmToken(fcmToken);
      } catch (_) {}
    }
  }

  Future<bool> login({
    required String loginIdentifier,
    required String password,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final api = ref.read(apiClientProvider);
      final notif = ref.read(notificationServiceProvider);
      final res = await api.login(
        loginIdentifier: loginIdentifier,
        password: password,
        fcmToken: notif.fcmToken,
      );
      await ref.read(settingsStoreProvider).writeToken(res.token);
      api.updateConfig(bearerToken: res.token);
      state = state.copyWith(
        initialized: true,
        loading: false,
        token: res.token,
        user: res.user,
        clearError: true,
      );
      if (res.user.isApproved) {
        unawaited(refreshProfile());
        unawaited(ref.read(roomsProvider.notifier).refresh());
      }
      return true;
    } on PakarApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> register({
    required String name,
    required int departmentId,
    required String jobTitle,
    required String loginIdentifier,
    required String password,
    String phone = '',
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final api = ref.read(apiClientProvider);
      final notif = ref.read(notificationServiceProvider);
      final res = await api.register(
        name: name,
        departmentId: departmentId,
        jobTitle: jobTitle,
        loginIdentifier: loginIdentifier,
        password: password,
        phone: phone,
        fcmToken: notif.fcmToken,
      );
      await ref.read(settingsStoreProvider).writeToken(res.token);
      api.updateConfig(bearerToken: res.token);
      state = state.copyWith(
        initialized: true,
        loading: false,
        token: res.token,
        user: res.user,
        clearError: true,
      );
      return true;
    } on PakarApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
      return false;
    }
  }

  Future<void> refreshProfile() async {
    if (state.token == null || state.token!.isEmpty) return;
    try {
      final me = await ref.read(apiClientProvider).fetchMe();
      state = state.copyWith(
        user: me.user,
        approvalsSummary: me.approvalsSummary,
        clearError: true,
      );
      unawaited(_syncFcmToken());
    } on PakarApiException catch (e) {
      if (e.statusCode == 401) {
        await logout();
      }
    } catch (_) {}
  }

  Future<void> logout() async {
    await ref.read(apiClientProvider).logout();
    await ref.read(settingsStoreProvider).writeToken(null);
    ref.read(apiClientProvider).clearToken();
    state = const AuthState(initialized: true);
    ref.read(roomsProvider.notifier).clear();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

class RoomsState {
  const RoomsState({
    this.loading = false,
    this.groupRooms = const [],
    this.privateRooms = const [],
    this.auditRooms = const [],
    this.agents = const [],
    this.error,
  });

  final bool loading;
  final List<PakarRoom> groupRooms;
  final List<PakarRoom> privateRooms;
  final List<PakarRoom> auditRooms;
  final List<PakarAgent> agents;
  final String? error;

  int get totalGroupUnread =>
      groupRooms.fold<int>(0, (sum, r) => sum + r.unreadCount);

  int get totalPrivateUnread =>
      privateRooms.fold<int>(0, (sum, r) => sum + r.unreadCount);

  RoomsState copyWith({
    bool? loading,
    List<PakarRoom>? groupRooms,
    List<PakarRoom>? privateRooms,
    List<PakarRoom>? auditRooms,
    List<PakarAgent>? agents,
    String? error,
    bool clearError = false,
  }) {
    return RoomsState(
      loading: loading ?? this.loading,
      groupRooms: groupRooms ?? this.groupRooms,
      privateRooms: privateRooms ?? this.privateRooms,
      auditRooms: auditRooms ?? this.auditRooms,
      agents: agents ?? this.agents,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class RoomsNotifier extends Notifier<RoomsState> {
  @override
  RoomsState build() => const RoomsState();

  Future<void> refresh({bool silent = false}) async {
    final user = ref.read(authProvider).user;
    if (user == null || !user.isApproved) return;
    if (!silent) {
      state = state.copyWith(loading: true, clearError: true);
    }
    try {
      final api = ref.read(apiClientProvider);
      final includeAudit = user.canApprovePrivate;
      final results = await Future.wait([
        api.fetchRooms(includeAudit: includeAudit),
        api.fetchAgents(),
      ]);
      final roomsData = results[0]
          as ({
            List<PakarRoom> groupRooms,
            List<PakarRoom> privateRooms,
            List<PakarRoom> auditRooms,
          });
      final agents = results[1] as List<PakarAgent>;
      state = state.copyWith(
        loading: false,
        groupRooms: roomsData.groupRooms,
        privateRooms: roomsData.privateRooms,
        auditRooms: roomsData.auditRooms,
        agents: agents,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
    }
  }

  void markRoomReadLocally(int roomId) {
    state = state.copyWith(
      groupRooms: [
        for (final r in state.groupRooms)
          r.id == roomId ? r.copyWith(unreadCount: 0) : r,
      ],
      privateRooms: [
        for (final r in state.privateRooms)
          r.id == roomId ? r.copyWith(unreadCount: 0) : r,
      ],
    );
  }

  void clear() {
    state = const RoomsState();
  }
}

final roomsProvider = NotifierProvider<RoomsNotifier, RoomsState>(
  RoomsNotifier.new,
);
