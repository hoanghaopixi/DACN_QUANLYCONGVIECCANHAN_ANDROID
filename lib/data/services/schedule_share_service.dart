import 'package:dio/dio.dart';
import '../../core/security/input_security_guard.dart';
import '../models/share_models.dart';
import 'api_client.dart';

class ScheduleShareService {
  final Dio _dio = ApiClient.instance.dio;

  Future<TaskShareDetails> getTaskShareDetails(int taskId) async {
    final res = await _dio.get('/schedule-shares/tasks/$taskId');
    return TaskShareDetails.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<ScheduleParticipant> inviteByEmail(
    int taskId, {
    required String email,
    String permission = 'VIEWER',
    String? message,
  }) async {
    final res = await _dio.post('/schedule-shares/tasks/$taskId/invite', data: {
      'email': email.trim(),
      'permission': permission,
      if (message != null && message.trim().isNotEmpty)
        'message': message.trim(),
    });
    return ScheduleParticipant.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<ScheduleParticipant> updatePermission(
    int taskId,
    int shareId,
    String permission,
  ) async {
    final res = await _dio.put(
      '/schedule-shares/tasks/$taskId/participants/$shareId',
      data: {'permission': permission},
    );
    return ScheduleParticipant.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> removeParticipant(int taskId, int shareId) async {
    await _dio.delete('/schedule-shares/tasks/$taskId/participants/$shareId');
  }

  Future<void> leaveSharedTask(int taskId) async {
    await _dio.post('/schedule-shares/tasks/$taskId/leave');
  }

  Future<TaskShareDetails> configureShareLink(
    int taskId, {
    required bool enabled,
    String permission = 'VIEWER',
    bool regenerate = false,
  }) async {
    final res = await _dio.put('/schedule-shares/tasks/$taskId/link', data: {
      'enabled': enabled,
      'permission': permission,
      'regenerate': regenerate,
    });
    return TaskShareDetails.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  static String extractShareCode(String raw) {
    final trimmed = raw.trim();
    final queryMatch = RegExp(r'(?:shareCode|share|code)=([^&\s]+)',
            caseSensitive: false)
        .firstMatch(trimmed);
    if (queryMatch != null && queryMatch.group(1) != null) {
      return Uri.decodeComponent(queryMatch.group(1)!).trim();
    }
    final pathMatch =
        RegExp(r'/link/([^/?#\s]+)', caseSensitive: false).firstMatch(trimmed);
    if (pathMatch != null && pathMatch.group(1) != null) {
      return Uri.decodeComponent(pathMatch.group(1)!).trim();
    }
    return trimmed;
  }

  Future<ScheduleShareLinkPreview> previewShareLink(String shareCode) async {
    final safeCode =
        InputSecurityGuard.sanitizeCodeToken(extractShareCode(shareCode));
    final encoded = Uri.encodeComponent(safeCode);
    final res = await _dio.get('/schedule-shares/link/$encoded');
    return ScheduleShareLinkPreview.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<ScheduleInvitationItem> joinByShareLink(String shareCode) async {
    final safeCode =
        InputSecurityGuard.sanitizeCodeToken(extractShareCode(shareCode));
    final encoded = Uri.encodeComponent(safeCode);
    final res = await _dio.post('/schedule-shares/link/$encoded/join');
    return ScheduleInvitationItem.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<List<ScheduleInvitationItem>> getIncomingInvitations(
      {String? status}) async {
    final res = await _dio.get(
      '/schedule-shares/invitations',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
      },
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) =>
            ScheduleInvitationItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<int> getPendingInvitationCount() async {
    final res = await _dio.get('/schedule-shares/invitations/pending-count');
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['pendingCount'] as num?)?.toInt() ?? 0;
  }

  Future<ScheduleInvitationItem> acceptInvitation(int shareId) async {
    final res =
        await _dio.post('/schedule-shares/invitations/$shareId/accept');
    return ScheduleInvitationItem.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<ScheduleInvitationItem> declineInvitation(int shareId) async {
    final res =
        await _dio.post('/schedule-shares/invitations/$shareId/decline');
    return ScheduleInvitationItem.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }
}
