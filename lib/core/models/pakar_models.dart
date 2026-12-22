class DepartmentItem {
  const DepartmentItem({
    required this.id,
    required this.name,
    this.shortName = '',
    this.hasAgent = false,
  });

  final int id;
  final String name;
  final String shortName;
  final bool hasAgent;

  factory DepartmentItem.fromJson(Map<String, dynamic> json) {
    return DepartmentItem(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      shortName: (json['short_name'] ?? json['name'] ?? '').toString(),
      hasAgent: json['has_agent'] == true,
    );
  }
}

class PakarUser {
  const PakarUser({
    required this.id,
    required this.name,
    required this.loginIdentifier,
    this.workEmail = '',
    this.phone = '',
    this.employeeId,
    this.employeeName = '',
    this.departmentId,
    this.departmentName = '',
    this.jobTitle = '',
    this.allowedDepartments = const [],
    this.accessibleDepartments = const [],
    required this.role,
    required this.state,
    this.rejectionReason = '',
    this.canApproveRegistration = false,
    this.canApprovePrivate = false,
    this.canAutoApprovePrivate = false,
    this.canApproveGitlabMerge = false,
    this.createdAt,
  });

  final int id;
  final String name;
  final String loginIdentifier;
  final String workEmail;
  final String phone;
  final int? employeeId;
  final String employeeName;
  final int? departmentId;
  final String departmentName;
  final String jobTitle;
  final List<DepartmentItem> allowedDepartments;
  final List<DepartmentItem> accessibleDepartments;
  final String role; // staff | gm | bod | it
  final String state; // pending | approved | rejected | suspended
  final String rejectionReason;
  final bool canApproveRegistration;
  final bool canApprovePrivate;
  final bool canAutoApprovePrivate;
  final bool canApproveGitlabMerge;
  final DateTime? createdAt;

  bool get isApproved => state == 'approved';
  bool get isPending => state == 'pending';
  bool get isIt => role == 'it';
  bool get isBod => role == 'bod';
  bool get isGm => role == 'gm';

  String get roleLabel {
    switch (role) {
      case 'it':
        return 'IT Admin';
      case 'bod':
        return 'BOD';
      case 'gm':
        return 'General Manager';
      default:
        return 'Staff';
    }
  }

  factory PakarUser.fromJson(Map<String, dynamic> json) {
    return PakarUser(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      loginIdentifier: (json['login_identifier'] ?? '').toString(),
      workEmail: (json['work_email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      employeeId: (json['employee_id'] as num?)?.toInt(),
      employeeName: (json['employee_name'] ?? '').toString(),
      departmentId: (json['department_id'] as num?)?.toInt(),
      departmentName: (json['department_name'] ?? '').toString(),
      jobTitle: (json['job_title'] ?? '').toString(),
      allowedDepartments: (json['allowed_departments'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(DepartmentItem.fromJson)
          .toList(),
      accessibleDepartments:
          (json['accessible_departments'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .map(DepartmentItem.fromJson)
              .toList(),
      role: (json['role'] ?? 'staff').toString(),
      state: (json['state'] ?? 'pending').toString(),
      rejectionReason: (json['rejection_reason'] ?? '').toString(),
      canApproveRegistration: json['can_approve_registration'] == true,
      canApprovePrivate: json['can_approve_private'] == true,
      canAutoApprovePrivate: json['can_auto_approve_private'] == true,
      canApproveGitlabMerge: json['can_approve_gitlab_merge'] == true,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
    );
  }
}

class PakarAgent {
  const PakarAgent({
    required this.id,
    required this.name,
    required this.departmentId,
    required this.departmentName,
    required this.profileName,
    required this.mentionHandle,
    required this.mentionTag,
    this.description = '',
    this.skills = const [],
    this.promptStarters = const [],
    this.groupRoomId,
  });

  final int id;
  final String name;
  final int departmentId;
  final String departmentName;
  final String profileName;
  final String mentionHandle;
  final String mentionTag;
  final String description;
  final List<String> skills;
  final List<String> promptStarters;
  final int? groupRoomId;

  factory PakarAgent.fromJson(Map<String, dynamic> json) {
    return PakarAgent(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      departmentId: (json['department_id'] as num?)?.toInt() ?? 0,
      departmentName: (json['department_name'] ?? '').toString(),
      profileName: (json['profile_name'] ?? '').toString(),
      mentionHandle: (json['mention_handle'] ?? 'agent').toString(),
      mentionTag: (json['mention_tag'] ?? '@agent').toString(),
      description: (json['description'] ?? '').toString(),
      skills: (json['skills'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      promptStarters: (json['prompt_starters'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      groupRoomId: (json['group_room_id'] as num?)?.toInt(),
    );
  }
}

class PakarRoom {
  const PakarRoom({
    required this.id,
    required this.name,
    required this.roomType,
    this.departmentId,
    this.departmentName = '',
    this.agent,
    this.ownerUserId,
    this.ownerName = '',
    this.ownerDepartment = '',
    this.memberCount = 0,
    required this.state,
    this.topic = '',
    this.purpose = '',
    this.isAutoApproved = false,
    this.expiresAt,
    this.remainingSeconds,
    this.isReadOnly = false,
    this.canSend = true,
    this.sendBlockReason = '',
    this.canRequestReactivate = false,
    this.hasPendingRequest = false,
    this.pendingRequestId,
    this.pendingRequest,
    this.messageCount = 0,
    this.unreadCount = 0,
    this.lastMessageAt,
    this.lastMessagePreview = '',
    this.lastSenderName = '',
    this.isAuditView = false,
  });

  final int id;
  final String name;
  final String roomType; // department_group | private_ai
  final int? departmentId;
  final String departmentName;
  final PakarAgent? agent;
  final int? ownerUserId;
  final String ownerName;
  final String ownerDepartment;
  final int memberCount;
  final String state; // pending | active | expired | rejected | revoked
  final String topic;
  final String purpose;
  final bool isAutoApproved;
  final DateTime? expiresAt;
  final int? remainingSeconds;
  final bool isReadOnly;
  final bool canSend;
  final String sendBlockReason;
  final bool canRequestReactivate;
  final bool hasPendingRequest;
  final int? pendingRequestId;
  final PakarPrivateRequest? pendingRequest;
  final int messageCount;
  final int unreadCount;
  final DateTime? lastMessageAt;
  final String lastMessagePreview;
  final String lastSenderName;
  final bool isAuditView;

  bool get isGroup => roomType == 'department_group';
  bool get isPrivate => roomType == 'private_ai';

  PakarRoom copyWith({int? unreadCount, String? state}) {
    return PakarRoom(
      id: id,
      name: name,
      roomType: roomType,
      departmentId: departmentId,
      departmentName: departmentName,
      agent: agent,
      ownerUserId: ownerUserId,
      ownerName: ownerName,
      ownerDepartment: ownerDepartment,
      memberCount: memberCount,
      state: state ?? this.state,
      topic: topic,
      purpose: purpose,
      isAutoApproved: isAutoApproved,
      expiresAt: expiresAt,
      remainingSeconds: remainingSeconds,
      isReadOnly: isReadOnly,
      canSend: canSend,
      sendBlockReason: sendBlockReason,
      canRequestReactivate: canRequestReactivate,
      hasPendingRequest: hasPendingRequest,
      pendingRequestId: pendingRequestId,
      pendingRequest: pendingRequest,
      messageCount: messageCount,
      unreadCount: unreadCount ?? this.unreadCount,
      lastMessageAt: lastMessageAt,
      lastMessagePreview: lastMessagePreview,
      lastSenderName: lastSenderName,
      isAuditView: isAuditView,
    );
  }

  Duration? get liveRemaining {
    if (expiresAt == null || state != 'active') return null;
    final diff = expiresAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  factory PakarRoom.fromJson(Map<String, dynamic> json) {
    return PakarRoom(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      roomType: (json['room_type'] ?? 'department_group').toString(),
      departmentId: (json['department_id'] as num?)?.toInt(),
      departmentName: (json['department_name'] ?? '').toString(),
      agent: json['agent'] is Map<String, dynamic>
          ? PakarAgent.fromJson(json['agent'] as Map<String, dynamic>)
          : null,
      ownerUserId: (json['owner_user_id'] as num?)?.toInt(),
      ownerName: (json['owner_name'] ?? '').toString(),
      ownerDepartment: (json['owner_department'] ?? '').toString(),
      memberCount: (json['member_count'] as num?)?.toInt() ?? 0,
      state: (json['state'] ?? 'active').toString(),
      topic: (json['topic'] ?? '').toString(),
      purpose: (json['purpose'] ?? '').toString(),
      isAutoApproved: json['is_auto_approved'] == true,
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'].toString())?.toLocal()
          : null,
      remainingSeconds: (json['remaining_seconds'] as num?)?.toInt(),
      isReadOnly: json['is_read_only'] == true,
      canSend: json['can_send'] != false,
      sendBlockReason: (json['send_block_reason'] ?? '').toString(),
      canRequestReactivate: json['can_request_reactivate'] == true,
      hasPendingRequest: json['has_pending_request'] == true,
      pendingRequestId: (json['pending_request_id'] as num?)?.toInt(),
      pendingRequest: json['pending_request'] is Map<String, dynamic>
          ? PakarPrivateRequest.fromJson(
              json['pending_request'] as Map<String, dynamic>,
            )
          : null,
      messageCount: (json['message_count'] as num?)?.toInt() ?? 0,
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      lastMessageAt: json['last_message_at'] != null
          ? DateTime.tryParse(json['last_message_at'].toString())?.toLocal()
          : null,
      lastMessagePreview: (json['last_message_preview'] ?? '').toString(),
      lastSenderName: (json['last_sender_name'] ?? '').toString(),
      isAuditView: json['is_audit_view'] == true,
    );
  }
}

class PakarAttachment {
  const PakarAttachment({
    required this.id,
    required this.filename,
    required this.mimetype,
    required this.fileSize,
    required this.downloadPath,
  });

  final int id;
  final String filename;
  final String mimetype;
  final int fileSize;
  final String downloadPath;

  String get extension => filename.contains('.')
      ? filename.split('.').last.toLowerCase()
      : '';

  bool get isPdf => mimetype.contains('pdf') || extension == 'pdf';
  bool get isExcel =>
      mimetype.contains('spreadsheet') ||
      mimetype.contains('excel') ||
      extension == 'xlsx' ||
      extension == 'xls';
  bool get isCsv => mimetype.contains('csv') || extension == 'csv';
  bool get isImage =>
      mimetype.startsWith('image/') ||
      ['png', 'jpg', 'jpeg', 'webp', 'gif'].contains(extension);

  factory PakarAttachment.fromJson(Map<String, dynamic> json) {
    return PakarAttachment(
      id: (json['id'] as num).toInt(),
      filename: (json['filename'] ?? 'file').toString(),
      mimetype: (json['mimetype'] ?? 'application/octet-stream').toString(),
      fileSize: (json['file_size'] as num?)?.toInt() ?? 0,
      downloadPath: (json['download_path'] ?? '').toString(),
    );
  }
}

class PakarReplyInfo {
  const PakarReplyInfo({
    required this.id,
    required this.senderName,
    required this.preview,
  });

  final int id;
  final String senderName;
  final String preview;

  factory PakarReplyInfo.fromJson(Map<String, dynamic> json) {
    return PakarReplyInfo(
      id: (json['id'] as num).toInt(),
      senderName: (json['sender_name'] ?? '').toString(),
      preview: (json['preview'] ?? '').toString(),
    );
  }
}

class PakarMessage {
  const PakarMessage({
    required this.id,
    required this.roomId,
    required this.senderType,
    this.senderUserId,
    this.senderName = '',
    this.senderJobTitle = '',
    this.senderRole = '',
    this.replyTo,
    this.bodyMarkdown = '',
    this.attachments = const [],
    this.isAgentTrigger = false,
    this.runStatus = 'done',
    this.statusDetail = '',
    this.errorMessage = '',
    this.createdAt,
  });

  final int id;
  final int roomId;
  final String senderType; // user | agent | system
  final int? senderUserId;
  final String senderName;
  final String senderJobTitle;
  final String senderRole;
  final PakarReplyInfo? replyTo;
  final String bodyMarkdown;
  final List<PakarAttachment> attachments;
  final bool isAgentTrigger;
  final String runStatus; // done | processing | error
  final String statusDetail;
  final String errorMessage;
  final DateTime? createdAt;

  bool get isProcessing => runStatus == 'processing';
  bool get isAgent => senderType == 'agent';
  bool get isSystem => senderType == 'system';

  factory PakarMessage.fromJson(Map<String, dynamic> json) {
    return PakarMessage(
      id: (json['id'] as num).toInt(),
      roomId: (json['room_id'] as num).toInt(),
      senderType: (json['sender_type'] ?? 'user').toString(),
      senderUserId: (json['sender_user_id'] as num?)?.toInt(),
      senderName: (json['sender_name'] ?? '').toString(),
      senderJobTitle: (json['sender_job_title'] ?? '').toString(),
      senderRole: (json['sender_role'] ?? '').toString(),
      replyTo: json['reply_to'] is Map<String, dynamic>
          ? PakarReplyInfo.fromJson(json['reply_to'] as Map<String, dynamic>)
          : null,
      bodyMarkdown: (json['body_markdown'] ?? '').toString(),
      attachments: (json['attachments'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PakarAttachment.fromJson)
          .toList(),
      isAgentTrigger: json['is_agent_trigger'] == true,
      runStatus: (json['run_status'] ?? 'done').toString(),
      statusDetail: (json['status_detail'] ?? '').toString(),
      errorMessage: (json['error_message'] ?? '').toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
    );
  }
}

class PakarPrivateRequest {
  const PakarPrivateRequest({
    required this.id,
    required this.requestType,
    required this.roomId,
    required this.requesterId,
    required this.requesterName,
    this.requesterDepartment = '',
    this.requesterJobTitle = '',
    this.requesterRole = 'staff',
    required this.agentId,
    required this.agentName,
    this.departmentName = '',
    required this.topic,
    required this.reason,
    required this.requestedHours,
    required this.approvedHours,
    required this.state,
    this.approverName = '',
    this.approverNote = '',
    this.createdAt,
    this.decidedAt,
  });

  final int id;
  final String requestType; // new | reactivate
  final int roomId;
  final int requesterId;
  final String requesterName;
  final String requesterDepartment;
  final String requesterJobTitle;
  final String requesterRole;
  final int agentId;
  final String agentName;
  final String departmentName;
  final String topic;
  final String reason;
  final int requestedHours;
  final int approvedHours;
  final String state;
  final String approverName;
  final String approverNote;
  final DateTime? createdAt;
  final DateTime? decidedAt;

  bool get isReactivate => requestType == 'reactivate';

  factory PakarPrivateRequest.fromJson(Map<String, dynamic> json) {
    return PakarPrivateRequest(
      id: (json['id'] as num).toInt(),
      requestType: (json['request_type'] ?? 'new').toString(),
      roomId: (json['room_id'] as num).toInt(),
      requesterId: (json['requester_id'] as num).toInt(),
      requesterName: (json['requester_name'] ?? '').toString(),
      requesterDepartment: (json['requester_department'] ?? '').toString(),
      requesterJobTitle: (json['requester_job_title'] ?? '').toString(),
      requesterRole: (json['requester_role'] ?? 'staff').toString(),
      agentId: (json['agent_id'] as num).toInt(),
      agentName: (json['agent_name'] ?? '').toString(),
      departmentName: (json['department_name'] ?? '').toString(),
      topic: (json['topic'] ?? '').toString(),
      reason: (json['reason'] ?? '').toString(),
      requestedHours: (json['requested_hours'] as num?)?.toInt() ?? 24,
      approvedHours: (json['approved_hours'] as num?)?.toInt() ?? 24,
      state: (json['state'] ?? 'pending').toString(),
      approverName: (json['approver_name'] ?? '').toString(),
      approverNote: (json['approver_note'] ?? '').toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
      decidedAt: json['decided_at'] != null
          ? DateTime.tryParse(json['decided_at'].toString())?.toLocal()
          : null,
    );
  }
}

class EmployeeMatch {
  const EmployeeMatch({
    required this.id,
    required this.name,
    this.workEmail = '',
    this.departmentId,
    this.departmentName = '',
    this.jobTitle = '',
  });

  final int id;
  final String name;
  final String workEmail;
  final int? departmentId;
  final String departmentName;
  final String jobTitle;

  factory EmployeeMatch.fromJson(Map<String, dynamic> json) {
    return EmployeeMatch(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      workEmail: (json['work_email'] ?? '').toString(),
      departmentId: (json['department_id'] as num?)?.toInt(),
      departmentName: (json['department_name'] ?? '').toString(),
      jobTitle: (json['job_title'] ?? '').toString(),
    );
  }
}

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.versionName,
    required this.versionCode,
    required this.downloadUrl,
    this.changelog = '',
    this.isMandatory = false,
  });

  final String versionName;
  final int versionCode;
  final String downloadUrl;
  final String changelog;
  final bool isMandatory;

  factory AppReleaseInfo.fromJson(Map<String, dynamic> json) {
    return AppReleaseInfo(
      versionName: (json['version_name'] ?? '').toString(),
      versionCode: (json['version_code'] as num?)?.toInt() ?? 0,
      downloadUrl: (json['download_url'] ?? '').toString(),
      changelog: (json['changelog'] ?? '').toString(),
      isMandatory: json['is_mandatory'] == true,
    );
  }
}

class ApprovalsSummary {
  const ApprovalsSummary({
    this.pendingRegistrations = 0,
    this.pendingPrivateRequests = 0,
  });

  final int pendingRegistrations;
  final int pendingPrivateRequests;

  int get totalPending => pendingRegistrations + pendingPrivateRequests;

  factory ApprovalsSummary.fromJson(Map<String, dynamic> json) {
    return ApprovalsSummary(
      pendingRegistrations:
          (json['pending_registrations'] as num?)?.toInt() ?? 0,
      pendingPrivateRequests:
          (json['pending_private_requests'] as num?)?.toInt() ?? 0,
    );
  }
}

class PakarScheduledJob {
  const PakarScheduledJob({
    required this.id,
    required this.source,
    required this.name,
    required this.roomId,
    this.roomName = '',
    this.roomType = 'department_group',
    this.departmentName = '',
    this.agentName = '',
    this.ownerUserId,
    this.ownerName = '',
    this.prompt = '',
    required this.cronExpression,
    this.scheduleLabel = '',
    this.nextRunAt,
    this.lastRunAt,
    this.lastStatus = 'never',
    this.runCount = 0,
    this.active = true,
  });

  final int id;
  final String source; // pakar | hermes_native
  final String name;
  final int roomId;
  final String roomName;
  final String roomType;
  final String departmentName;
  final String agentName;
  final int? ownerUserId;
  final String ownerName;
  final String prompt;
  final String cronExpression;
  final String scheduleLabel;
  final DateTime? nextRunAt;
  final DateTime? lastRunAt;
  final String lastStatus;
  final int runCount;
  final bool active;

  bool get isNativeHermes => source == 'hermes_native';

  factory PakarScheduledJob.fromJson(Map<String, dynamic> json) {
    return PakarScheduledJob(
      id: (json['id'] as num?)?.toInt() ?? 0,
      source: (json['source'] ?? 'pakar').toString(),
      name: (json['name'] ?? '').toString(),
      roomId: (json['room_id'] as num?)?.toInt() ?? 0,
      roomName: (json['room_name'] ?? '').toString(),
      roomType: (json['room_type'] ?? 'department_group').toString(),
      departmentName: (json['department_name'] ?? '').toString(),
      agentName: (json['agent_name'] ?? '').toString(),
      ownerUserId: (json['owner_user_id'] as num?)?.toInt(),
      ownerName: (json['owner_name'] ?? '').toString(),
      prompt: (json['prompt'] ?? '').toString(),
      cronExpression: (json['cron_expression'] ?? '').toString(),
      scheduleLabel: (json['schedule_label'] ?? '').toString(),
      nextRunAt: json['next_run_at'] != null
          ? DateTime.tryParse(json['next_run_at'].toString())?.toLocal()
          : null,
      lastRunAt: json['last_run_at'] != null
          ? DateTime.tryParse(json['last_run_at'].toString())?.toLocal()
          : null,
      lastStatus: (json['last_status'] ?? 'never').toString(),
      runCount: (json['run_count'] as num?)?.toInt() ?? 0,
      active: json['active'] != false,
    );
  }
}
