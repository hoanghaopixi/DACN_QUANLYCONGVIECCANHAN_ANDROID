import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../core/utils/api_error_parser.dart';
import '../core/utils/lookup_maps.dart';
import '../data/models/team_models.dart';
import '../data/services/team_workspace_service.dart';

class TeamProvider extends ChangeNotifier {
  final TeamWorkspaceService _service = TeamWorkspaceService();

  bool _isLoading = false;
  bool _isLoadingIssues = false;
  String? _errorMessage;
  int _sessionEpoch = 0;
  int _issuesFetchSeq = 0;

  bool _isTeamMode = false;
  List<TeamWorkspaceSummary> _teamWorkspaces = [];
  HashMap<int, TeamWorkspaceSummary> _workspaceById =
      HashMap<int, TeamWorkspaceSummary>();
  int? _activeTeamWorkspaceId;
  List<TeamIssueItem> _issues = [];

  bool get isLoading => _isLoading;
  bool get isLoadingIssues => _isLoadingIssues;
  String? get errorMessage => _errorMessage;
  bool get isTeamMode => _isTeamMode;
  List<TeamWorkspaceSummary> get teamWorkspaces => _teamWorkspaces;
  int? get activeTeamWorkspaceId => _activeTeamWorkspaceId;
  List<TeamIssueItem> get issues => _issues;

  void _rebuildWorkspaceIndex() {
    _workspaceById = LookupMaps.indexBy(_teamWorkspaces, (w) => w.id);
  }

  TeamWorkspaceSummary? findWorkspaceById(int? id) =>
      id == null ? null : _workspaceById[id];

  TeamWorkspaceSummary? get activeWorkspace {
    if (_teamWorkspaces.isEmpty) return null;
    if (_activeTeamWorkspaceId == null) return _teamWorkspaces.first;
    return _workspaceById[_activeTeamWorkspaceId] ?? _teamWorkspaces.first;
  }

  void setTeamMode(bool enabled) {
    _isTeamMode = enabled;
    if (enabled && _teamWorkspaces.isEmpty) {
      fetchTeamWorkspaces();
    } else if (enabled && activeWorkspace != null && _issues.isEmpty) {
      fetchIssues(activeWorkspace!.id);
    }
    notifyListeners();
  }

  Future<void> fetchTeamWorkspaces({bool silent = false}) async {
    final epoch = _sessionEpoch;
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }
    try {
      final fetched = await _service.getMyTeamWorkspaces();
      if (epoch != _sessionEpoch) return;
      _teamWorkspaces = fetched;
      _rebuildWorkspaceIndex();
      if (_teamWorkspaces.isNotEmpty) {
        if (_activeTeamWorkspaceId == null ||
            !_workspaceById.containsKey(_activeTeamWorkspaceId)) {
          _activeTeamWorkspaceId = _teamWorkspaces.first.id;
        }
        await fetchIssues(_activeTeamWorkspaceId!, silent: true);
      } else {
        _activeTeamWorkspaceId = null;
        _issues = [];
      }
    } catch (e) {
      if (epoch == _sessionEpoch && !silent) {
        _errorMessage = ApiErrorParser.parse(e);
      }
    } finally {
      if (epoch == _sessionEpoch) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> selectTeamWorkspace(int workspaceId) async {
    _activeTeamWorkspaceId = workspaceId;
    notifyListeners();
    await fetchIssues(workspaceId);
  }

  Future<void> fetchIssues(int workspaceId, {bool silent = false}) async {
    final epoch = _sessionEpoch;
    final fetchSeq = ++_issuesFetchSeq;
    if (!silent) {
      _isLoadingIssues = true;
      notifyListeners();
    }
    try {
      final fetched = await _service.getIssues(workspaceId);
      if (epoch != _sessionEpoch || fetchSeq != _issuesFetchSeq) return;
      if (_activeTeamWorkspaceId == null ||
          _activeTeamWorkspaceId == workspaceId) {
        _issues = fetched;
      }
    } catch (e) {
      if (epoch == _sessionEpoch && fetchSeq == _issuesFetchSeq && !silent) {
        _errorMessage = ApiErrorParser.parse(e);
      }
    } finally {
      if (epoch == _sessionEpoch && fetchSeq == _issuesFetchSeq) {
        _isLoadingIssues = false;
        notifyListeners();
      }
    }
  }

  Future<TeamWorkspaceSummary> createTeamWorkspace({
    required String name,
    required String projectKey,
    String? description,
  }) async {
    final created = await _service.createTeamWorkspace(
      name: name,
      projectKey: projectKey,
      description: description,
    );
    _teamWorkspaces.add(created);
    _rebuildWorkspaceIndex();
    _activeTeamWorkspaceId = created.id;
    _issues = [];
    notifyListeners();
    return created;
  }

  Future<void> updateTeamWorkspace(int id,
      {String? name, String? projectKey, String? description}) async {
    final updated = await _service.updateTeamWorkspace(
      id,
      name: name,
      projectKey: projectKey,
      description: description,
    );
    final idx = _teamWorkspaces.indexWhere((w) => w.id == id);
    if (idx != -1) _teamWorkspaces[idx] = updated;
    _rebuildWorkspaceIndex();
    notifyListeners();
  }

  Future<void> deleteTeamWorkspace(int id) async {
    await _service.deleteTeamWorkspace(id);
    _teamWorkspaces.removeWhere((w) => w.id == id);
    _rebuildWorkspaceIndex();
    if (_activeTeamWorkspaceId == id) {
      _activeTeamWorkspaceId =
          _teamWorkspaces.isNotEmpty ? _teamWorkspaces.first.id : null;
      if (_activeTeamWorkspaceId != null) {
        await fetchIssues(_activeTeamWorkspaceId!);
      } else {
        _issues = [];
      }
    }
    notifyListeners();
  }

  Future<TeamWorkspaceSummary> updateAiPermission(
      int workspaceId, bool aiAllowed) async {
    final updated = await _service.updateAiPermission(workspaceId, aiAllowed);
    final idx = _teamWorkspaces.indexWhere((w) => w.id == workspaceId);
    if (idx != -1) {
      _teamWorkspaces[idx] = updated;
      _rebuildWorkspaceIndex();
    }
    notifyListeners();
    return updated;
  }

  Future<TeamIssueItem> createIssue(
      int workspaceId, Map<String, dynamic> payload) async {
    final created = await _service.createIssue(workspaceId, payload);
    _issues.insert(0, created);
    notifyListeners();
    unawaited(fetchTeamWorkspaces(silent: true));
    return created;
  }

  Future<TeamIssueItem> updateIssue(
      int workspaceId, int issueId, Map<String, dynamic> payload) async {
    final updated = await _service.updateIssue(workspaceId, issueId, payload);
    final idx = _issues.indexWhere((i) => i.id == issueId);
    if (idx != -1) {
      _issues[idx] = updated;
    }
    notifyListeners();
    unawaited(fetchTeamWorkspaces(silent: true));
    return updated;
  }

  Future<void> deleteIssue(int workspaceId, int issueId) async {
    await _service.deleteIssue(workspaceId, issueId);
    _issues.removeWhere((i) => i.id == issueId);
    notifyListeners();
    unawaited(fetchTeamWorkspaces(silent: true));
  }

  Future<List<TeamCommentItem>> getComments(int workspaceId, int issueId) {
    return _service.getIssueComments(workspaceId, issueId);
  }

  Future<TeamCommentItem> addComment(
      int workspaceId, int issueId, String content) async {
    final comment = await _service.addIssueComment(workspaceId, issueId, content);
    await fetchIssues(workspaceId, silent: true);
    return comment;
  }

  Future<void> deleteComment(
      int workspaceId, int issueId, int commentId) async {
    await _service.deleteIssueComment(workspaceId, issueId, commentId);
    await fetchIssues(workspaceId, silent: true);
  }

  Future<void> inviteMember(int workspaceId, String email, String role) async {
    await _service.inviteMember(workspaceId, email: email, role: role);
    await fetchTeamWorkspaces(silent: true);
  }

  Future<void> updateMemberRole(
      int workspaceId, int memberUserId, String role) async {
    await _service.updateMemberRole(workspaceId, memberUserId, role);
    await fetchTeamWorkspaces(silent: true);
  }

  Future<void> removeMember(int workspaceId, int memberUserId) async {
    await _service.removeMember(workspaceId, memberUserId);
    await fetchTeamWorkspaces(silent: true);
  }

  Future<TeamWorkspaceSummary> configureInviteLink(
    int workspaceId, {
    required bool enabled,
    String defaultRole = 'MEMBER',
    bool regenerate = false,
  }) async {
    final updated = await _service.configureInviteLink(
      workspaceId,
      enabled: enabled,
      defaultRole: defaultRole,
      regenerate: regenerate,
    );
    final idx = _teamWorkspaces.indexWhere((w) => w.id == workspaceId);
    if (idx != -1) {
      _teamWorkspaces[idx] = updated;
      _rebuildWorkspaceIndex();
    }
    notifyListeners();
    return updated;
  }

  Future<TeamJoinPreview> previewJoinByCode(String code) {
    return _service.previewJoinByCode(code);
  }

  Future<TeamWorkspaceSummary> joinByInviteCode(String code) async {
    final joined = await _service.joinByInviteCode(code);
    await fetchTeamWorkspaces(silent: true);
    _activeTeamWorkspaceId = joined.id;
    await fetchIssues(joined.id);
    return joined;
  }

  Future<void> transferOwnership(int workspaceId, int newOwnerUserId) async {
    final updated =
        await _service.transferOwnership(workspaceId, newOwnerUserId);
    final idx = _teamWorkspaces.indexWhere((w) => w.id == workspaceId);
    if (idx != -1) {
      _teamWorkspaces[idx] = updated;
      _rebuildWorkspaceIndex();
    }
    notifyListeners();
  }

  void clearOnLogout() {
    _sessionEpoch++;
    _issuesFetchSeq++;
    _isLoading = false;
    _isLoadingIssues = false;
    _errorMessage = null;
    _isTeamMode = false;
    _teamWorkspaces = [];
    _workspaceById = HashMap<int, TeamWorkspaceSummary>();
    _activeTeamWorkspaceId = null;
    _issues = [];
    notifyListeners();
  }
}
