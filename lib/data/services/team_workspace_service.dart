import 'package:dio/dio.dart';
import '../../core/security/input_security_guard.dart';
import '../models/team_models.dart';
import 'api_client.dart';

class TeamWorkspaceService {
  final Dio _dio = ApiClient.instance.dio;

  Future<List<TeamWorkspaceSummary>> getMyTeamWorkspaces() async {
    final res = await _dio.get('/team-workspaces');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) =>
            TeamWorkspaceSummary.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<TeamWorkspaceSummary> createTeamWorkspace({
    required String name,
    required String projectKey,
    String? description,
  }) async {
    final res = await _dio.post('/team-workspaces', data: {
      'name': name.trim(),
      'projectKey': projectKey.trim().toUpperCase(),
      if (description != null) 'description': description.trim(),
    });
    return TeamWorkspaceSummary.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<TeamWorkspaceSummary> updateTeamWorkspace(
    int id, {
    String? name,
    String? projectKey,
    String? description,
  }) async {
    final res = await _dio.put('/team-workspaces/$id', data: {
      if (name != null) 'name': name.trim(),
      if (projectKey != null) 'projectKey': projectKey.trim().toUpperCase(),
      if (description != null) 'description': description.trim(),
    });
    return TeamWorkspaceSummary.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> deleteTeamWorkspace(int id) async {
    await _dio.delete('/team-workspaces/$id');
  }

  Future<List<TeamMemberInfo>> getMembers(int workspaceId) async {
    final res = await _dio.get('/team-workspaces/$workspaceId/members');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => TeamMemberInfo.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<TeamMemberInfo> inviteMember(
    int workspaceId, {
    required String email,
    String role = 'MEMBER',
  }) async {
    final res = await _dio.post('/team-workspaces/$workspaceId/members', data: {
      'email': email.trim(),
      'role': role,
    });
    return TeamMemberInfo.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<TeamMemberInfo> updateMemberRole(
      int workspaceId, int memberUserId, String role) async {
    final res = await _dio.put(
      '/team-workspaces/$workspaceId/members/$memberUserId',
      data: {'role': role},
    );
    return TeamMemberInfo.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> removeMember(int workspaceId, int memberUserId) async {
    await _dio.delete('/team-workspaces/$workspaceId/members/$memberUserId');
  }

  Future<TeamWorkspaceSummary> updateAiPermission(
      int workspaceId, bool aiAllowed) async {
    final res = await _dio.put(
      '/team-workspaces/$workspaceId/ai-permission',
      data: {'aiAllowed': aiAllowed},
    );
    return TeamWorkspaceSummary.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<TeamWorkspaceSummary> configureInviteLink(
    int workspaceId, {
    required bool enabled,
    String defaultRole = 'MEMBER',
    bool regenerate = false,
  }) async {
    final res = await _dio.put('/team-workspaces/$workspaceId/invite-link', data: {
      'enabled': enabled,
      'defaultRole': defaultRole,
      'regenerate': regenerate,
    });
    return TeamWorkspaceSummary.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  static String extractInviteCode(String raw) {
    final trimmed = raw.trim();
    final queryMatch =
        RegExp(r'joinTeam=([^&\s]+)', caseSensitive: false).firstMatch(trimmed);
    if (queryMatch != null && queryMatch.group(1) != null) {
      return Uri.decodeComponent(queryMatch.group(1)!).trim();
    }
    final pathMatch =
        RegExp(r'/join/([^/?#\s]+)', caseSensitive: false).firstMatch(trimmed);
    if (pathMatch != null && pathMatch.group(1) != null) {
      return Uri.decodeComponent(pathMatch.group(1)!).trim();
    }
    return trimmed;
  }

  Future<TeamJoinPreview> previewJoinByCode(String inviteCode) async {
    final safeCode =
        InputSecurityGuard.sanitizeCodeToken(extractInviteCode(inviteCode));
    final encoded = Uri.encodeComponent(safeCode);
    final res = await _dio.get('/team-workspaces/join/$encoded');
    return TeamJoinPreview.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<TeamWorkspaceSummary> joinByInviteCode(String inviteCode) async {
    final safeCode =
        InputSecurityGuard.sanitizeCodeToken(extractInviteCode(inviteCode));
    final encoded = Uri.encodeComponent(safeCode);
    final res = await _dio.post('/team-workspaces/join/$encoded');
    return TeamWorkspaceSummary.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<TeamWorkspaceSummary> transferOwnership(
      int workspaceId, int newOwnerUserId) async {
    final res = await _dio.post(
      '/team-workspaces/$workspaceId/transfer-ownership',
      data: {'newOwnerUserId': newOwnerUserId},
    );
    return TeamWorkspaceSummary.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  // Issues
  Future<List<TeamIssueItem>> getIssues(int workspaceId) async {
    final res = await _dio.get('/team-workspaces/$workspaceId/issues');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => TeamIssueItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<TeamIssueItem> createIssue(
      int workspaceId, Map<String, dynamic> payload) async {
    final res =
        await _dio.post('/team-workspaces/$workspaceId/issues', data: payload);
    return TeamIssueItem.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<TeamIssueItem> updateIssue(
      int workspaceId, int issueId, Map<String, dynamic> payload) async {
    final res = await _dio.put(
        '/team-workspaces/$workspaceId/issues/$issueId',
        data: payload);
    return TeamIssueItem.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> deleteIssue(int workspaceId, int issueId) async {
    await _dio.delete('/team-workspaces/$workspaceId/issues/$issueId');
  }

  // Comments
  Future<List<TeamCommentItem>> getIssueComments(
      int workspaceId, int issueId) async {
    final res = await _dio
        .get('/team-workspaces/$workspaceId/issues/$issueId/comments');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => TeamCommentItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<TeamCommentItem> addIssueComment(
      int workspaceId, int issueId, String content) async {
    final res = await _dio.post(
      '/team-workspaces/$workspaceId/issues/$issueId/comments',
      data: {'content': content.trim()},
    );
    return TeamCommentItem.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> deleteIssueComment(
      int workspaceId, int issueId, int commentId) async {
    await _dio.delete(
        '/team-workspaces/$workspaceId/issues/$issueId/comments/$commentId');
  }
}
