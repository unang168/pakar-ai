import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../config/pakar_version.dart';
import '../models/pakar_models.dart';
import '../storage/app_settings_store.dart';

class PakarApiException implements Exception {
  const PakarApiException(
    this.message, {
    this.statusCode,
    this.errorCode,
    this.payload,
  });

  final String message;
  final int? statusCode;
  final String? errorCode;
  final Map<String, dynamic>? payload;

  @override
  String toString() => message;
}

class PakarApiClient {
  PakarApiClient({required this._settings, this._bearerToken}) {
    _dio = _buildDio();
  }

  PakarSettings _settings;
  String? _bearerToken;
  late Dio _dio;
  final List<String> _debugLogs = [];
  void Function(AppReleaseInfo latest)? onUpdateRequired;

  List<String> get debugLogs => List.unmodifiable(_debugLogs);

  void updateConfig({PakarSettings? settings, String? bearerToken}) {
    if (settings != null) _settings = settings;
    if (bearerToken != null) _bearerToken = bearerToken.isEmpty ? null : bearerToken;
    _dio = _buildDio();
  }

  void clearToken() {
    _bearerToken = null;
    _dio = _buildDio();
  }

  void _log(String line) {
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    _debugLogs.insert(0, '[$ts] $line');
    if (_debugLogs.length > 120) {
      _debugLogs.removeRange(120, _debugLogs.length);
    }
  }

  void clearLogs() => _debugLogs.clear();

  Dio _buildDio() {
    final base = _settings.serverBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final headers = <String, dynamic>{
      'Accept': 'application/json',
      'X-Pakar-Version-Code': '${PakarVersion.code}',
      'X-Pakar-Version-Name': PakarVersion.name,
    };
    if (_bearerToken != null && _bearerToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_bearerToken';
    }
    if (_settings.odooDatabase.isNotEmpty) {
      headers['X-Odoo-Database'] = _settings.odooDatabase;
    }
    return Dio(
      BaseOptions(
        baseUrl: '$base/api/pakar/v1',
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: Duration(seconds: _settings.timeoutSeconds),
        sendTimeout: Duration(seconds: _settings.timeoutSeconds),
        headers: headers,
        validateStatus: (status) => status != null && status < 600,
      ),
    );
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? data,
    Options? options,
  }) async {
    try {
      _log('$method $path');
      final response = await _dio.request<dynamic>(
        path,
        queryParameters: query,
        data: data,
        options: (options ?? Options()).copyWith(method: method),
      );
      final status = response.statusCode ?? 0;
      _log('← $status $path');
      final raw = response.data;
      final map = raw is Map<String, dynamic>
          ? raw
          : <String, dynamic>{'ok': status >= 200 && status < 300};

      if (status >= 200 && status < 300 && map['ok'] != false) {
        return map;
      }
      if (status == 426 || map['error_code'] == 'UPDATE_REQUIRED') {
        final latestJson = map['latest'];
        if (latestJson is Map<String, dynamic>) {
          onUpdateRequired?.call(AppReleaseInfo.fromJson(latestJson));
        }
      }
      throw PakarApiException(
        (map['error'] ?? 'Permintaan gagal (HTTP $status)').toString(),
        statusCode: status,
        errorCode: map['error_code']?.toString(),
        payload: map,
      );
    } on PakarApiException {
      rethrow;
    } on DioException catch (e) {
      final msg = e.type == DioExceptionType.connectionTimeout ||
              e.type == DioExceptionType.connectionError
          ? 'Tidak dapat terhubung ke server PAKAR (${_settings.serverBaseUrl}). Periksa jaringan atau Setting Teknis IT.'
          : (e.message ?? 'Kesalahan jaringan.');
      _log('ERR $path -> $msg');
      throw PakarApiException(msg, errorCode: 'NETWORK_ERROR');
    }
  }

  // ------------------------------------------------------------------
  // Public & IT Health
  // ------------------------------------------------------------------
  Future<Map<String, dynamic>> ping() => _request('GET', '/ping');

  Future<Map<String, dynamic>> checkItHealth() => _request('GET', '/it/health');

  Future<Map<String, dynamic>> verifyItPasscode(String passcode) =>
      _request('POST', '/it/verify-passcode', data: {'passcode': passcode});

  Future<List<DepartmentItem>> fetchDepartments() async {
    final res = await _request('GET', '/departments');
    return (res['departments'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(DepartmentItem.fromJson)
        .toList();
  }

  Future<({bool hasUpdate, bool forceUpdate, AppReleaseInfo? latest})>
      checkAppVersion(
    int currentVersionCode, {
    String? currentVersionName,
  }) async {
    final res = await _request(
      'GET',
      '/app/version',
      query: {
        'version_code': currentVersionCode,
        if (currentVersionName != null && currentVersionName.isNotEmpty)
          'version_name': currentVersionName,
      },
    );
    final latestJson = res['latest'];
    final hasUpdate = res['has_update'] == true;
    return (
      hasUpdate: hasUpdate,
      forceUpdate: res['force_update'] == true || hasUpdate,
      latest: latestJson is Map<String, dynamic>
          ? AppReleaseInfo.fromJson(latestJson)
          : null,
    );
  }

  // ------------------------------------------------------------------
  // Auth & Profile
  // ------------------------------------------------------------------
  Future<({String token, PakarUser user})> register({
    required String name,
    required int departmentId,
    required String jobTitle,
    required String loginIdentifier,
    required String password,
    String phone = '',
    String? fcmToken,
  }) async {
    final res = await _request('POST', '/auth/register', data: {
      'name': name,
      'department_id': departmentId,
      'job_title': jobTitle,
      'login_identifier': loginIdentifier,
      'password': password,
      'phone': phone,
      'platform': Platform.isAndroid ? 'android' : 'ios',
      'device_name': Platform.operatingSystem,
      'app_version': PakarVersion.name,
      'fcm_token': fcmToken,
    });
    return (
      token: (res['token'] ?? '').toString(),
      user: PakarUser.fromJson(res['user'] as Map<String, dynamic>),
    );
  }

  Future<({String token, PakarUser user})> login({
    required String loginIdentifier,
    required String password,
    String? fcmToken,
  }) async {
    final res = await _request('POST', '/auth/login', data: {
      'login_identifier': loginIdentifier,
      'password': password,
      'platform': Platform.isAndroid ? 'android' : 'ios',
      'device_name': Platform.operatingSystem,
      'app_version': PakarVersion.name,
      'fcm_token': fcmToken,
    });
    return (
      token: (res['token'] ?? '').toString(),
      user: PakarUser.fromJson(res['user'] as Map<String, dynamic>),
    );
  }

  Future<void> logout() async {
    try {
      await _request('POST', '/auth/logout');
    } catch (_) {}
  }

  Future<({PakarUser user, ApprovalsSummary approvalsSummary})> fetchMe() async {
    final res = await _request('GET', '/me');
    return (
      user: PakarUser.fromJson(res['user'] as Map<String, dynamic>),
      approvalsSummary: res['approvals_summary'] is Map<String, dynamic>
          ? ApprovalsSummary.fromJson(
              res['approvals_summary'] as Map<String, dynamic>,
            )
          : const ApprovalsSummary(),
    );
  }

  Future<void> syncFcmToken(String fcmToken) async {
    await _request('POST', '/devices/fcm-token', data: {
      'fcm_token': fcmToken,
      'app_version': PakarVersion.name,
    });
  }

  // ------------------------------------------------------------------
  // Agents & Rooms & Messages
  // ------------------------------------------------------------------
  Future<List<PakarAgent>> fetchAgents() async {
    final res = await _request('GET', '/agents');
    return (res['agents'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(PakarAgent.fromJson)
        .toList();
  }

  Future<
      ({
        List<PakarRoom> groupRooms,
        List<PakarRoom> privateRooms,
        List<PakarRoom> auditRooms,
      })> fetchRooms({bool includeAudit = false}) async {
    final res = await _request(
      'GET',
      '/rooms',
      query: includeAudit ? {'include_audit': 1} : null,
    );
    return (
      groupRooms: (res['group_rooms'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PakarRoom.fromJson)
          .toList(),
      privateRooms: (res['private_rooms'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PakarRoom.fromJson)
          .toList(),
      auditRooms: (res['audit_private_rooms'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PakarRoom.fromJson)
          .toList(),
    );
  }

  Future<
      ({
        PakarRoom room,
        List<PakarMessage> messages,
        List<int> processingIds,
      })> fetchMessages(int roomId, {int? afterId, int limit = 60}) async {
    final res = await _request(
      'GET',
      '/rooms/$roomId/messages',
      query: {
        if (afterId != null && afterId > 0) 'after_id': afterId,
        'limit': limit,
      },
    );
    return (
      room: PakarRoom.fromJson(res['room'] as Map<String, dynamic>),
      messages: (res['messages'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PakarMessage.fromJson)
          .toList(),
      processingIds: (res['processing_ids'] as List<dynamic>? ?? [])
          .map((e) => (e as num).toInt())
          .toList(),
    );
  }

  Future<void> markRoomRead(int roomId, {int? lastMessageId}) async {
    try {
      await _request(
        'POST',
        '/rooms/$roomId/read',
        data: {'last_message_id': ?lastMessageId},
      );
    } catch (_) {}
  }

  Future<PakarMessage> fetchSingleMessage(int messageId) async {
    final res = await _request('GET', '/messages/$messageId');
    return PakarMessage.fromJson(res['message'] as Map<String, dynamic>);
  }

  Future<
      ({
        PakarRoom room,
        PakarMessage message,
        PakarMessage? agentMessage,
      })> sendMessage(
    int roomId, {
    required String bodyMarkdown,
    int? replyToId,
    bool forceAgent = false,
    List<File> files = const [],
  }) async {
    Map<String, dynamic> res;
    if (files.isNotEmpty) {
      final formData = FormData.fromMap({
        'body_markdown': bodyMarkdown,
        'reply_to_id': ?replyToId,
        if (forceAgent) 'force_agent': 'true',
        'files': [
          for (final file in files)
            await MultipartFile.fromFile(
              file.path,
              filename: file.uri.pathSegments.last,
            ),
        ],
      });
      res = await _request('POST', '/rooms/$roomId/messages', data: formData);
    } else {
      res = await _request('POST', '/rooms/$roomId/messages', data: {
        'body_markdown': bodyMarkdown,
        'reply_to_id': ?replyToId,
        'force_agent': forceAgent,
      });
    }
    return (
      room: PakarRoom.fromJson(res['room'] as Map<String, dynamic>),
      message: PakarMessage.fromJson(res['message'] as Map<String, dynamic>),
      agentMessage: res['agent_message'] is Map<String, dynamic>
          ? PakarMessage.fromJson(res['agent_message'] as Map<String, dynamic>)
          : null,
    );
  }

  Future<Uint8List> downloadAttachmentBytes(PakarAttachment attachment) async {
    final base = _settings.serverBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final fullUrl = attachment.downloadPath.startsWith('http')
        ? attachment.downloadPath
        : '$base${attachment.downloadPath}';
    final response = await _dio.get<List<int>>(
      fullUrl,
      options: Options(responseType: ResponseType.bytes),
    );
    if ((response.statusCode ?? 0) >= 400 || response.data == null) {
      throw const PakarApiException('Gagal mengunduh lampiran file.');
    }
    return Uint8List.fromList(response.data!);
  }

  // ------------------------------------------------------------------
  // Private Chat Requests & Reactivation
  // ------------------------------------------------------------------
  Future<({bool autoApproved, PakarRoom room})> requestPrivateSession({
    required int agentId,
    required String topic,
    required String reason,
    int requestedHours = 24,
  }) async {
    final res = await _request('POST', '/private/requests', data: {
      'agent_id': agentId,
      'topic': topic,
      'reason': reason,
      'requested_hours': requestedHours,
    });
    return (
      autoApproved: res['auto_approved'] == true,
      room: PakarRoom.fromJson(res['room'] as Map<String, dynamic>),
    );
  }

  Future<PakarRoom> requestReactivateRoom(
    int roomId, {
    required String reason,
    int requestedHours = 24,
  }) async {
    final res = await _request('POST', '/rooms/$roomId/reactivate', data: {
      'reason': reason,
      'requested_hours': requestedHours,
    });
    return PakarRoom.fromJson(res['room'] as Map<String, dynamic>);
  }

  // ------------------------------------------------------------------
  // Approvals (IT & BOD)
  // ------------------------------------------------------------------
  Future<ApprovalsSummary> fetchApprovalsSummary() async {
    final res = await _request('GET', '/approvals/summary');
    return ApprovalsSummary.fromJson(res);
  }

  Future<List<PakarUser>> fetchRegistrations({String state = 'pending'}) async {
    final res = await _request(
      'GET',
      '/approvals/registrations',
      query: {'state': state},
    );
    return (res['registrations'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(PakarUser.fromJson)
        .toList();
  }

  Future<List<EmployeeMatch>> searchEmployees(String query) async {
    final res = await _request('GET', '/employees/search', query: {'q': query});
    return (res['employees'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(EmployeeMatch.fromJson)
        .toList();
  }

  Future<PakarUser> decideRegistration(
    int userId, {
    required String decision,
    int? employeeId,
    String role = 'staff',
    int? departmentId,
    List<int>? allowedDepartmentIds,
    String reason = '',
  }) async {
    final res = await _request(
      'POST',
      '/approvals/registrations/$userId/decide',
      data: {
        'decision': decision,
        'employee_id': ?employeeId,
        'role': role,
        'department_id': ?departmentId,
        'allowed_department_ids': ?allowedDepartmentIds,
        if (reason.isNotEmpty) 'reason': reason,
      },
    );
    return PakarUser.fromJson(res['user'] as Map<String, dynamic>);
  }

  Future<List<PakarPrivateRequest>> fetchPrivateRequestsForApproval({
    String state = 'pending',
  }) async {
    final res = await _request(
      'GET',
      '/approvals/private-requests',
      query: {'state': state},
    );
    return (res['requests'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(PakarPrivateRequest.fromJson)
        .toList();
  }

  Future<PakarPrivateRequest> decidePrivateRequest(
    int requestId, {
    required String decision,
    int? approvedHours,
    String note = '',
  }) async {
    final res = await _request(
      'POST',
      '/approvals/private-requests/$requestId/decide',
      data: {
        'decision': decision,
        'approved_hours': ?approvedHours,
        'note': note,
      },
    );
    return PakarPrivateRequest.fromJson(res['request'] as Map<String, dynamic>);
  }

  Future<PakarRoom> revokePrivateRoom(int roomId, {String reason = ''}) async {
    final res = await _request('POST', '/rooms/$roomId/revoke', data: {
      'reason': reason,
    });
    return PakarRoom.fromJson(res['room'] as Map<String, dynamic>);
  }

  // ------------------------------------------------------------------
  // Scheduled Notification Jobs (Cron)
  // ------------------------------------------------------------------
  Future<
      ({
        bool canCreatePrivateCron,
        List<PakarScheduledJob> jobs,
        List<PakarScheduledJob> hermesNativeJobs,
      })> fetchCrons({int? roomId}) async {
    final res = await _request(
      'GET',
      '/crons',
      query: roomId != null ? {'room_id': roomId} : null,
    );
    return (
      canCreatePrivateCron: res['can_create_private_cron'] == true,
      jobs: (res['jobs'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PakarScheduledJob.fromJson)
          .toList(),
      hermesNativeJobs: (res['hermes_native_jobs'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PakarScheduledJob.fromJson)
          .toList(),
    );
  }

  Future<PakarScheduledJob> createCron({
    required int roomId,
    required String name,
    required String prompt,
    required String cronExpression,
  }) async {
    final res = await _request('POST', '/crons', data: {
      'room_id': roomId,
      'name': name,
      'prompt': prompt,
      'cron_expression': cronExpression,
    });
    return PakarScheduledJob.fromJson(res['job'] as Map<String, dynamic>);
  }

  Future<PakarScheduledJob> toggleCron(int jobId) async {
    final res = await _request('POST', '/crons/$jobId/toggle');
    return PakarScheduledJob.fromJson(res['job'] as Map<String, dynamic>);
  }

  Future<void> runCronNow(int jobId) async {
    await _request('POST', '/crons/$jobId/run-now');
  }

  Future<void> deleteCron(int jobId) async {
    await _request('POST', '/crons/$jobId/delete');
  }

  // ------------------------------------------------------------------
  // GitLab MR Approval Action (Manager MIS Only)
  // ------------------------------------------------------------------
  Future<({PakarMessage message, PakarMessage? agentMessage, PakarRoom room})>
      executeGitlabMrAction({
    required int roomId,
    required int mrIid,
    required String action,
    bool acceptHighRisk = false,
    bool whenPipelineSucceeds = false,
  }) async {
    final res = await _request(
      'POST',
      '/rooms/$roomId/gitlab-mr/$mrIid/action',
      data: {
        'action': action,
        'accept_high_risk': acceptHighRisk,
        'when_pipeline_succeeds': whenPipelineSucceeds,
      },
    );
    return (
      message: PakarMessage.fromJson(res['message'] as Map<String, dynamic>),
      agentMessage: res['agent_message'] is Map<String, dynamic>
          ? PakarMessage.fromJson(res['agent_message'] as Map<String, dynamic>)
          : null,
      room: PakarRoom.fromJson(res['room'] as Map<String, dynamic>),
    );
  }
}
