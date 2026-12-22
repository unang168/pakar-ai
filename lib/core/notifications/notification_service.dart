import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Top-level background handler required by firebase_messaging.
/// Renders WhatsApp-style grouped Android notifications even when app is killed/backgrounded.
@pragma('vm:entry-point')
Future<void> pakarFirebaseBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}

  final service = PakarNotificationService();
  await service.initializeLocalOnly();
  await service.handleIncomingRemoteMessage(message);
}

class PakarNotificationService {
  PakarNotificationService({FlutterLocalNotificationsPlugin? localPlugin})
      : _local = localPlugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _local;

  static const String channelId = 'pakar_high_importance';
  static const String channelName = 'Notifikasi PAKAR';
  static const String channelDesc =
      'Notifikasi pesan Grup Departemen, balasan Agent Hermes, dan Approval IT/BOD.';

  static const String chatGroupKey = 'id.pakar.ai.CHAT_GROUP';
  static const int summaryNotificationId = 1;
  static const String _inboxPrefsKey = 'pakar_notif_grouped_inbox_v1';

  bool _localInitialized = false;
  bool _initialized = false;
  bool _fcmActive = false;
  String? _fcmToken;
  int? _activeRoomId;
  void Function(Map<String, dynamic> data)? _onNotificationTap;
  Map<String, dynamic>? _pendingTapPayload;

  bool get isFcmActive => _fcmActive;
  String? get fcmToken => _fcmToken;
  int? get activeRoomId => _activeRoomId;

  void setOnNotificationTap(void Function(Map<String, dynamic> data)? handler) {
    _onNotificationTap = handler;
    if (handler != null && _pendingTapPayload != null) {
      final pending = _pendingTapPayload!;
      _pendingTapPayload = null;
      handler(pending);
    }
  }

  void dispatchNotificationTap(Map<String, dynamic> data) => _dispatchTap(data);

  void _dispatchTap(Map<String, dynamic> data) {
    if (data.isEmpty) return;
    final handler = _onNotificationTap;
    if (handler != null) {
      handler(data);
    } else {
      _pendingTapPayload = Map<String, dynamic>.from(data);
    }
  }

  void setActiveRoom(int? roomId) {
    _activeRoomId = roomId;
    if (roomId != null) {
      clearRoomNotifications(roomId);
    }
  }

  Future<void> initializeLocalOnly({
    void Function(Map<String, dynamic> data)? onTap,
  }) async {
    if (onTap != null) setOnNotificationTap(onTap);
    if (_localInitialized) return;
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
                _dispatchTap(map);
              }
            } catch (_) {}
          }
        },
      );

      // Capture cold-start tap when the app was launched from a local notification
      final launchDetails = await _local.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        final payload = launchDetails?.notificationResponse?.payload;
        if (payload != null && payload.isNotEmpty) {
          try {
            final map = jsonDecode(payload);
            if (map is Map<String, dynamic>) {
              _dispatchTap(map);
            }
          } catch (_) {}
        }
      }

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
      _localInitialized = true;
    } on MissingPluginException {
      // Safe inside unit/widget tests
    } catch (_) {}
  }

  Future<void> initialize({
    void Function(Map<String, dynamic> data)? onTap,
    void Function(String newToken)? onFcmTokenRefresh,
  }) async {
    await initializeLocalOnly(onTap: onTap);
    if (_initialized) return;

    // Lapis 2: Firebase FCM (Spark Plan Rp 0)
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
        handleIncomingRemoteMessage(remote);
      });

      FirebaseMessaging.onMessageOpenedApp.listen((remote) {
        _dispatchTap(Map<String, dynamic>.from(remote.data));
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        _dispatchTap(Map<String, dynamic>.from(initialMsg.data));
      }
    } catch (_) {
      _fcmActive = false;
    }

    _initialized = true;
  }

  Future<void> handleIncomingRemoteMessage(RemoteMessage remote) async {
    final data = Map<String, dynamic>.from(remote.data);
    final type = (data['type'] ?? '').toString();
    final title = (data['title'] ?? remote.notification?.title ?? 'PAKAR').toString();
    final body = (data['body'] ?? remote.notification?.body ?? '').toString();
    final roomId = int.tryParse((data['room_id'] ?? '').toString());

    // Suppress notification if user is already viewing this exact room in foreground
    if (roomId != null && _activeRoomId == roomId) {
      return;
    }

    if ((type == 'chat_message' || type == 'hermes_cron') && roomId != null) {
      final roomName = (data['room_name'] ?? title).toString();
      final roomType = (data['room_type'] ?? 'department_group').toString();
      final senderName = (data['sender_name'] ?? 'PAKAR').toString();
      final msgId = (data['message_id'] ?? '').toString();
      final tsMs = int.tryParse((data['timestamp_ms'] ?? '').toString()) ??
          DateTime.now().millisecondsSinceEpoch;
      await showGroupedChatNotification(
        roomId: roomId,
        roomName: roomName,
        roomType: roomType,
        senderName: senderName,
        body: body,
        messageId: msgId,
        timestampMs: tsMs,
        payloadData: data,
      );
      return;
    }

    if (title.isNotEmpty || body.isNotEmpty) {
      await showLocalNotification(title: title, body: body, data: data);
    }
  }

  /// Renders WhatsApp-style grouped notifications:
  /// - Messages from the same room stack cleanly inside one expandable MessagingStyle notification
  /// - Multiple rooms collapse under one PAKAR summary header ("X pesan dari Y chat")
  Future<void> showGroupedChatNotification({
    required int roomId,
    required String roomName,
    required String roomType,
    required String senderName,
    required String body,
    String messageId = '',
    int? timestampMs,
    Map<String, dynamic> payloadData = const {},
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final inbox = _loadInboxMap(prefs);
      final key = '$roomId';
      final existing = (inbox[key] is Map<String, dynamic>)
          ? Map<String, dynamic>.from(inbox[key] as Map<String, dynamic>)
          : <String, dynamic>{
              'room_name': roomName,
              'room_type': roomType,
              'messages': <dynamic>[],
            };

      final msgList = List<Map<String, dynamic>>.from(
        (existing['messages'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>(),
      );

      if (messageId.isEmpty || !msgList.any((m) => m['id'] == messageId)) {
        msgList.add({
          'id': messageId,
          'sender': senderName,
          'body': body,
          'ts': timestampMs ?? DateTime.now().millisecondsSinceEpoch,
        });
      }
      if (msgList.length > 8) {
        msgList.removeRange(0, msgList.length - 8);
      }

      final effectivePayload = <String, dynamic>{
        'type': 'chat_message',
        'room_id': '$roomId',
        'room_name': roomName,
        'room_type': roomType,
        ...payloadData,
      };

      existing['room_name'] = roomName;
      existing['room_type'] = roomType;
      existing['messages'] = msgList;
      existing['payload'] = effectivePayload;
      inbox[key] = existing;
      await prefs.setString(_inboxPrefsKey, jsonEncode(inbox));

      final androidMessages = msgList.map((m) {
        final ts = DateTime.fromMillisecondsSinceEpoch(
          (m['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        );
        return Message(
          (m['body'] ?? '').toString(),
          ts,
          Person(
            name: (m['sender'] ?? 'Pengguna').toString(),
            key: (m['sender'] ?? 'user').toString(),
          ),
        );
      }).toList();

      final style = MessagingStyleInformation(
        const Person(name: 'Saya', key: 'me'),
        groupConversation: roomType == 'department_group',
        conversationTitle: roomName,
        messages: androidMessages,
      );

      final roomNotifDetails = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDesc,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          groupKey: chatGroupKey,
          styleInformation: style,
          playSound: true,
          enableVibration: true,
          autoCancel: true,
        ),
      );

      await _local.show(
        id: 10000 + roomId,
        title: roomName,
        body: '$senderName: $body',
        notificationDetails: roomNotifDetails,
        payload: jsonEncode(effectivePayload),
      );

      await _updateGroupSummary(inbox);
    } catch (_) {}
  }

  Future<void> _updateGroupSummary(Map<String, dynamic> inbox) async {
    var totalMsgs = 0;
    final summaryLines = <String>[];
    Map<String, dynamic>? singleRoomPayload;
    for (final entry in inbox.values) {
      if (entry is! Map<String, dynamic>) continue;
      final rName = (entry['room_name'] ?? 'PAKAR').toString();
      final msgs = (entry['messages'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();
      if (msgs.isEmpty) continue;
      totalMsgs += msgs.length;
      final last = msgs.last;
      summaryLines.add('$rName • ${last['sender']}: ${last['body']}');
      if (entry['payload'] is Map<String, dynamic>) {
        singleRoomPayload = Map<String, dynamic>.from(
          entry['payload'] as Map<String, dynamic>,
        );
      }
    }

    if (totalMsgs == 0) {
      await _local.cancel(id: summaryNotificationId);
      return;
    }

    final chatCount = summaryLines.length;
    final summaryText = chatCount == 1
        ? '$totalMsgs pesan baru'
        : '$totalMsgs pesan dari $chatCount chat';

    final summaryDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        groupKey: chatGroupKey,
        setAsGroupSummary: true,
        groupAlertBehavior: GroupAlertBehavior.children,
        styleInformation: InboxStyleInformation(
          summaryLines.take(6).toList(),
          contentTitle: 'PAKAR',
          summaryText: summaryText,
        ),
        autoCancel: true,
      ),
    );

    // If notifications come from a single room, tapping the summary opens that room directly.
    final summaryPayload = chatCount == 1 && singleRoomPayload != null
        ? jsonEncode(singleRoomPayload)
        : jsonEncode({'type': 'chat_summary'});

    await _local.show(
      id: summaryNotificationId,
      title: 'PAKAR',
      body: summaryText,
      notificationDetails: summaryDetails,
      payload: summaryPayload,
    );
  }

  Future<void> clearRoomNotifications(int roomId) async {
    try {
      await _local.cancel(id: 10000 + roomId);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final inbox = _loadInboxMap(prefs);
      if (inbox.remove('$roomId') != null) {
        await prefs.setString(_inboxPrefsKey, jsonEncode(inbox));
        await _updateGroupSummary(inbox);
      }
    } catch (_) {}
  }

  Map<String, dynamic> _loadInboxMap(SharedPreferences prefs) {
    final raw = prefs.getString(_inboxPrefsKey);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return <String, dynamic>{};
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
