import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Top-level background handler required by firebase_messaging when FCM Lapis 2 is active.
@pragma('vm:entry-point')
Future<void> pakarFirebaseBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

class PakarNotificationService {
  PakarNotificationService({FlutterLocalNotificationsPlugin? localPlugin})
      : _local = localPlugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _local;

  static const String channelId = 'pakar_high_importance';
  static const String channelName = 'Notifikasi PAKAR';
  static const String channelDesc =
      'Notifikasi pesan Grup Departemen, balasan Agent Hermes, dan Approval IT/BOD.';

  bool _initialized = false;
  bool _fcmActive = false;
  String? _fcmToken;
  void Function(Map<String, dynamic> data)? onNotificationTap;

  bool get isFcmActive => _fcmActive;
  String? get fcmToken => _fcmToken;

  Future<void> initialize({
    void Function(Map<String, dynamic> data)? onTap,
    void Function(String newToken)? onFcmTokenRefresh,
  }) async {
    if (onTap != null) onNotificationTap = onTap;
    if (_initialized) return;

    // Lapis 1: Local Notifications (works 100% locally without Firebase)
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _local.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (resp) {
          if (resp.payload != null && resp.payload!.isNotEmpty) {
            try {
              final map = jsonDecode(resp.payload!);
              if (map is Map<String, dynamic>) {
                onNotificationTap?.call(map);
              }
            } catch (_) {}
          }
        },
      );

      final androidImpl = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDesc,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
    } on MissingPluginException {
      // Safe inside unit/widget tests
    } catch (_) {}

    // Lapis 2: Firebase FCM (Spark Plan Rp 0) — graceful fallback if google-services.json not yet added
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      FirebaseMessaging.onBackgroundMessage(pakarFirebaseBackgroundHandler);
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      _fcmToken = await messaging.getToken();
      _fcmActive = true;

      messaging.onTokenRefresh.listen((token) {
        _fcmToken = token;
        onFcmTokenRefresh?.call(token);
      });

      FirebaseMessaging.onMessage.listen((remote) {
        final notif = remote.notification;
        if (notif != null) {
          showLocalNotification(
            title: notif.title ?? 'PAKAR',
            body: notif.body ?? '',
            data: remote.data,
          );
        }
      });

      FirebaseMessaging.onMessageOpenedApp.listen((remote) {
        onNotificationTap?.call(remote.data);
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        onNotificationTap?.call(initialMsg.data);
      }
    } catch (_) {
      // Gracefully fall back to Lapis 1 when Firebase isn't configured yet
      _fcmActive = false;
    }

    _initialized = true;
  }

  Future<void> showLocalNotification({
    required String title,
    required String body,
    Map<String, dynamic> data = const {},
  }) async {
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDesc,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          playSound: true,
          enableVibration: true,
        ),
      );
      await _local.show(
        id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title: title,
        body: body,
        notificationDetails: details,
        payload: jsonEncode(data),
      );
    } catch (_) {}
  }
}
