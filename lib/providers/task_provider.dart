import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/api_constants.dart';
import '../core/localization/app_strings.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/api_error_parser.dart';
import '../core/utils/date_time_utils.dart';
import '../core/utils/lookup_maps.dart';
import '../core/utils/task_rules.dart';
import '../data/models/ai_models.dart';
import '../data/models/media_models.dart';
import '../data/models/preference_models.dart';
import '../data/models/productivity_models.dart';
import '../data/models/task_models.dart';
import '../data/models/workspace_models.dart';
import '../data/services/ai_service.dart';
import '../data/services/api_client.dart';
import '../data/services/habit_service.dart';
import '../data/services/home_widget_sync_service.dart';
import '../data/services/preference_media_service.dart';
import '../data/services/productivity_service.dart';
import '../data/services/schedule_share_service.dart';
import '../data/services/task_service.dart';
import '../data/services/workspace_category_service.dart';

class _TaskToggleState {
  _TaskToggleState({
    required this.confirmed,
    required this.visible,
    required this.pending,
  });

  TaskModel confirmed;
  TaskModel visible;
  final List<TaskModel> pending;
}

class TaskProvider extends ChangeNotifier {
  final TaskService _taskService = TaskService();
  final WorkspaceCategoryService _wsService = WorkspaceCategoryService();
  final AiService _aiService = AiService();
  final HabitService _habitService = HabitService();
  final ProductivityService _productivityService = ProductivityService();
  final PreferenceMediaService _prefService = PreferenceMediaService();
  final ScheduleShareService _shareService = ScheduleShareService();

  bool _isLoading = false;
  bool _isRefreshing = false;
  String? _errorMessage;

  List<TaskModel> _tasks = [];
  List<WorkspaceModel> _workspaces = [];
  List<CategoryModel> _categories = [];
  int? _selectedWorkspaceId; // Luôn gắn vào 1 không gian cụ thể khi đã tải xong danh sách

  // Chỉ mục HashMap / HashSet O(1) thay cho tìm kiếm tuyến tính O(N) trong build()
  HashMap<int, WorkspaceModel> _workspaceById = HashMap<int, WorkspaceModel>();
  HashMap<int, CategoryModel> _categoryById = HashMap<int, CategoryModel>();
  HashMap<String, CategoryModel> _categoryByNormalizedType =
      HashMap<String, CategoryModel>();
  HashMap<int, int> _taskCountByWorkspaceId = HashMap<int, int>();
  HashMap<String, HashSet<int>> _completedHabitTaskIdsByDate =
      HashMap<String, HashSet<int>>();
  List<TaskModel>? _cachedFilteredTasks;
  List<CategoryModel>? _cachedFilteredCategories;

  Map<String, List<TaskModel>> _eisenhowerMatrix = {
    'DO_FIRST': [],
    'SCHEDULE': [],
    'DELEGATE': [],
    'DONT_DO': [],
  };

  List<HabitLogModel> _habitLogs = [];
  ProductivityReport? _productivityReport;
  ProductivityReport? _todayProductivityReport;
  bool _isLoadingProductivity = false;

  UserPreferenceModel _preferences = const UserPreferenceModel();
  List<MediaHistoryItem> _backgroundHistory = [];
  List<MediaHistoryItem> _avatarHistory = [];

  List<KhungGioItem> _timeSlots = [];
  List<AiHistoryItem> _aiHistory = [];

  // AI Privacy: allowed workspace IDs
  Set<int> _aiAllowedWorkspaceIds = {};

  // Auto-add AI toggle
  bool _autoAddAi = false;

  // Unlocked locked-task IDs during current app session
  bool _isGlobalPrivacyUnlocked = false;
  final Set<int> _temporarilyUnlockedTaskIds = {};

  Timer? _autoSyncTimer;
  int _sessionEpoch = 0;
  int _taskRevision = 0;
  // Giữ tách biệt bản đã xác nhận từ máy chủ, danh sách thao tác chờ và bản hiển thị.
  final _toggleStates = <int, _TaskToggleState>{};
  int _prefMutationSeq = 0;
  int _aiPermMutationSeq = 0;
  Future<void>? _inFlightFetchAll;
  Future<void>? _inFlightTaskSync;
  Future<void>? _inFlightTodayProductivity;

  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  String? get errorMessage => _errorMessage;
  List<TaskModel> get tasks => _tasks;
  List<WorkspaceModel> get workspaces => _workspaces;
  List<CategoryModel> get categories => _categories;
  int? get selectedWorkspaceId => _selectedWorkspaceId;
  Map<String, List<TaskModel>> get eisenhowerMatrix => _eisenhowerMatrix;
  List<HabitLogModel> get habitLogs => _habitLogs;
  ProductivityReport? get productivityReport => _productivityReport;
  bool get isLoadingProductivity => _isLoadingProductivity;
  UserPreferenceModel get preferences => _preferences;
  List<MediaHistoryItem> get backgroundHistory => _backgroundHistory;
  List<MediaHistoryItem> get avatarHistory => _avatarHistory;
  List<KhungGioItem> get timeSlots => _timeSlots;
  List<AiHistoryItem> get aiHistory => _aiHistory;
  Set<int> get aiAllowedWorkspaceIds => _aiAllowedWorkspaceIds;
  bool get autoAddAi => _autoAddAi;
  bool get isGlobalPrivacyUnlocked => _isGlobalPrivacyUnlocked;

  bool get isDarkTheme => _preferences.theme.toUpperCase() == 'DARK';
  bool get isEnglish => isEnglishLanguage(_preferences.language);

  /// Returns true if AI is allowed for the currently selected workspace (or at least one workspace if viewing All).
  bool get isCurrentWorkspaceAiAllowed {
    if (_workspaces.isEmpty) return true;
    if (_selectedWorkspaceId != null) {
      return _aiAllowedWorkspaceIds.contains(_selectedWorkspaceId);
    }
    return _aiAllowedWorkspaceIds.isNotEmpty;
  }

  void _rebuildWorkspaceIndex() {
    _workspaceById = LookupMaps.indexBy(_workspaces, (w) => w.id);
  }

  void _rebuildCategoryIndex() {
    _categoryById = HashMap<int, CategoryModel>();
    _categoryByNormalizedType = HashMap<String, CategoryModel>();
    for (final c in _categories) {
      if (c.id != null) {
        _categoryById[c.id!] = c;
      }
      final normType = normalizeCategoryType(c.name);
      _categoryByNormalizedType.putIfAbsent(normType, () => c);
    }
    _cachedFilteredCategories = null;
  }

  void _rebuildTaskIndexes() {
    _taskCountByWorkspaceId = LookupMaps.countBy(_tasks, (t) => t.workspaceId);
    _cachedFilteredTasks = null;
  }

  void _rebuildHabitLogIndex() {
    final map = HashMap<String, HashSet<int>>();
    for (final h in _habitLogs) {
      if (h.status.toUpperCase() != 'COMPLETED') continue;
      final rawDate = (h.checkInDate ?? '').trim();
      if (rawDate.length < 10) continue;
      final dateKey = rawDate.substring(0, 10);
      (map[dateKey] ??= HashSet<int>()).add(h.taskId);
    }
    _completedHabitTaskIdsByDate = map;
  }

  WorkspaceModel? findWorkspaceById(int? id) =>
      id == null ? null : _workspaceById[id];

  CategoryModel? findCategoryById(int? id) =>
      id == null ? null : _categoryById[id];

  int taskCountForWorkspace(int? workspaceId) =>
      workspaceId == null ? 0 : (_taskCountByWorkspaceId[workspaceId] ?? 0);

  /// Resolves a concrete workspace ID for endpoints that require a non-null owned workspace (e.g., AI schedule import).
  int? resolveTargetWorkspaceId() {
    if (_selectedWorkspaceId != null &&
        _workspaceById.containsKey(_selectedWorkspaceId)) {
      return _selectedWorkspaceId;
    }
    if (_workspaces.isEmpty) return null;
    for (final w in _workspaces) {
      if (w.isDefault) return w.id;
    }
    return _workspaces.first.id;
  }

  bool isWorkspaceAiAllowed(int? workspaceId) {
    if (_workspaces.isEmpty) return true;
    if (workspaceId == null) return isCurrentWorkspaceAiAllowed;
    return _aiAllowedWorkspaceIds.contains(workspaceId);
  }

  List<TaskModel> get filteredTasks {
    final cached = _cachedFilteredTasks;
    if (cached != null) return cached;
    if (_selectedWorkspaceId == null) {
      _cachedFilteredTasks = _tasks;
      return _tasks;
    }
    final computed = _tasks
        .where(
          (t) =>
              t.workspaceId == _selectedWorkspaceId ||
              t.workspaceId == null ||
              t.isShared,
        )
        .toList();
    _cachedFilteredTasks = computed;
    return computed;
  }

  List<CategoryModel> get filteredCategories {
    final cached = _cachedFilteredCategories;
    if (cached != null) return cached;
    if (_selectedWorkspaceId == null) {
      _cachedFilteredCategories = _categories;
      return _categories;
    }
    final computed = _categories
        .where(
          (c) => c.workspaceId == _selectedWorkspaceId || c.workspaceId == null,
        )
        .toList();
    _cachedFilteredCategories = computed;
    return computed;
  }

  /// Resolves the live Category color for a task in O(1) via HashMap indexes
  /// (matches Web `WeeklyCalendar` / `MonthCalendar`).
  Color resolveTaskCategoryColor(TaskModel task) {
    CategoryModel? matched;
    if (task.categoryId != null) {
      matched = _categoryById[task.categoryId!];
    }
    if (matched == null && task.categoryType != null) {
      matched =
          _categoryByNormalizedType[normalizeCategoryType(task.categoryType)];
    }
    if (matched != null && matched.colorCode.trim().isNotEmpty) {
      return AppTheme.parseHexColor(matched.colorCode);
    }
    final raw = (task.colorCode ?? '').trim().toUpperCase();
    if (raw.isNotEmpty && raw != '#6C5CE7') {
      return AppTheme.parseHexColor(raw);
    }
    switch (normalizeCategoryType(task.categoryType)) {
      case 'STUDY':
        return const Color(0xFF527CA0);
      case 'HEALTH':
        return const Color(0xFF4F806B);
      case 'ENTERTAINMENT':
        return const Color(0xFFA47743);
      default:
        return const Color(0xFF74678D);
    }
  }

  bool isTaskTemporarilyUnlocked(int? taskId) =>
      _isGlobalPrivacyUnlocked ||
      (taskId != null && _temporarilyUnlockedTaskIds.contains(taskId));

  void unlockAllPrivacyTemporarily() {
    _isGlobalPrivacyUnlocked = true;
    notifyListeners();
  }

  void unlockTaskTemporarily(int taskId) {
    _temporarilyUnlockedTaskIds.add(taskId);
    notifyListeners();
  }

  void lockTaskTemporarily(int taskId) {
    if (_isGlobalPrivacyUnlocked) {
      _temporarilyUnlockedTaskIds
        ..clear()
        ..addAll(
          _tasks
              .where((t) => t.isLocked && t.id != null && t.id != taskId)
              .map((t) => t.id!),
        );
      _isGlobalPrivacyUnlocked = false;
    } else {
      _temporarilyUnlockedTaskIds.remove(taskId);
    }
    notifyListeners();
  }

  void clearAllTemporaryUnlocks() {
    _isGlobalPrivacyUnlocked = false;
    _temporarilyUnlockedTaskIds.clear();
    notifyListeners();
  }

  Future<void> loadLocalSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString(ApiConstants.keyTheme);
    final savedLang = prefs.getString(ApiConstants.keyLanguage);
    final savedAutoAdd = prefs.getBool(ApiConstants.keyAutoAddAi);
    if (savedTheme != null || savedLang != null) {
      _preferences = _preferences.copyWith(
        theme: savedTheme ?? _preferences.theme,
        language: savedLang ?? _preferences.language,
      );
      ApiClient.instance.setEnglishLanguage(isEnglish);
    }
    if (savedAutoAdd != null) {
      _autoAddAi = savedAutoAdd;
    }
    notifyListeners();
  }

  Future<void> setAutoAddAi(bool value) async {
    await updatePreferences(
      _preferences.copyWith(aiAlwaysAskBeforeChange: !value),
    );
  }

  Future<void> fetchAllData({bool silent = false}) async {
    final epoch = _sessionEpoch;
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    } else {
      _isRefreshing = true;
    }

    if (_inFlightFetchAll != null) {
      await _inFlightFetchAll;
      if (epoch == _sessionEpoch && !silent && _isLoading) {
        _isLoading = false;
        notifyListeners();
      }
      return;
    }

    final future = _runFetchAllData(epoch: epoch, silent: silent);
    _inFlightFetchAll = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightFetchAll, future)) {
        _inFlightFetchAll = null;
      }
    }
  }

  void _reconcileIncomingTasks(List<TaskModel> incoming) {
    if (_toggleStates.isEmpty) {
      _tasks = incoming;
    } else {
      final incomingIds = <int>{};
      _tasks = incoming.map((t) {
        final id = t.id;
        if (id == null) return t;
        incomingIds.add(id);
        final state = _toggleStates[id];
        if (state == null || state.pending.isEmpty) return t;
        if (!_isOwnedToggleRow(id, state)) {
          _toggleStates.remove(id);
          return t;
        }
        state.confirmed = t;
        state.visible = t.copyWith(status: state.pending.last.status);
        return state.visible;
      }).toList();
      _toggleStates.removeWhere((id, _) => !incomingIds.contains(id));
    }
    _rebuildTaskIndexes();
  }

  void _syncEisenhowerMatrixLocally() {
    final next = <String, List<TaskModel>>{
      'DO_FIRST': [],
      'SCHEDULE': [],
      'DELEGATE': [],
      'DONT_DO': [],
    };
    for (final task in _tasks) {
      if (task.status == 'COMPLETED' || task.status == 'CANCELLED') continue;
      final q = task.eisenhowerQuadrant.toUpperCase();
      if (next.containsKey(q)) {
        next[q]!.add(task);
      } else {
        next['SCHEDULE']!.add(task);
      }
    }
    _eisenhowerMatrix = next;
  }

  TaskModel _mergeServerTaskWithFallback(
    TaskModel serverTask,
    TaskModel fallback,
  ) {
    return serverTask.copyWith(
      workspaceId: serverTask.workspaceId ?? fallback.workspaceId,
      categoryId: serverTask.categoryId ?? fallback.categoryId,
      categoryType: (serverTask.categoryType?.trim().isNotEmpty ?? false)
          ? serverTask.categoryType
          : fallback.categoryType,
      startTime: serverTask.startTime ?? fallback.startTime,
      endTime: serverTask.endTime ?? fallback.endTime,
      colorCode: (serverTask.colorCode?.trim().isNotEmpty ?? false)
          ? serverTask.colorCode
          : fallback.colorCode,
      streakCount: serverTask.streakCount > 0
          ? serverTask.streakCount
          : fallback.streakCount,
      subtasksCount: serverTask.subtasksCount > 0
          ? serverTask.subtasksCount
          : fallback.subtasksCount,
      completedSubtasksCount: serverTask.completedSubtasksCount > 0
          ? serverTask.completedSubtasksCount
          : fallback.completedSubtasksCount,
      isShared: serverTask.isShared || fallback.isShared,
      sharePermission: serverTask.sharePermission ?? fallback.sharePermission,
      sharedByName: serverTask.sharedByName ?? fallback.sharedByName,
      sharedByEmail: serverTask.sharedByEmail ?? fallback.sharedByEmail,
      shareCode: serverTask.shareCode ?? fallback.shareCode,
      participantCount: serverTask.participantCount > 0
          ? serverTask.participantCount
          : fallback.participantCount,
    );
  }

  Future<void> _refreshTodayProductivityInBackground(int epoch) async {
    if (epoch != _sessionEpoch) return;
    if (_inFlightTodayProductivity != null) return;
    final future = () async {
      try {
        final todayReport = await _productivityService.getDailyReport();
        if (epoch != _sessionEpoch) return;
        _todayProductivityReport = todayReport;
        _productivityReport ??= todayReport;
        unawaited(syncHomeWidgetNow());
        notifyListeners();
      } catch (_) {}
    }();
    _inFlightTodayProductivity = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightTodayProductivity, future)) {
        _inFlightTodayProductivity = null;
      }
    }
  }

  Future<void> _runFetchAllData({
    required int epoch,
    required bool silent,
  }) async {
    final taskRevision = _taskRevision;
    final prefSeqAtStart = _prefMutationSeq;
    final aiPermSeqAtStart = _aiPermMutationSeq;
    try {
      // Run all fast DB endpoints in a single parallel round-trip.
      // Never await /productivity/daily here because backend invokes Gemini AI on
      // cache misses (which happen after every task create/edit/delete).
      final results = await Future.wait([
        _wsService.getWorkspaces(),
        _wsService.getCategories(),
        _taskService.getTasks(),
        _prefService.getPreferences(),
        _taskService
            .getEisenhowerMatrix()
            .then<Map<String, List<TaskModel>>?>((v) => v)
            .catchError((_) => null),
        _habitService
            .getHabitLogs()
            .then<List<HabitLogModel>?>((v) => v)
            .catchError((_) => null),
      ]);
      if (epoch != _sessionEpoch) return;

      if (_aiPermMutationSeq == aiPermSeqAtStart) {
        _workspaces = results[0] as List<WorkspaceModel>;
        _rebuildWorkspaceIndex();
      }
      _categories = results[1] as List<CategoryModel>;
      _rebuildCategoryIndex();
      if (taskRevision == _taskRevision) {
        _reconcileIncomingTasks(results[2] as List<TaskModel>);
      }
      if (_prefMutationSeq == prefSeqAtStart) {
        _preferences = results[3] as UserPreferenceModel;
        _autoAddAi = !_preferences.aiAlwaysAskBeforeChange;
        final localPrefs = await SharedPreferences.getInstance();
        if (epoch != _sessionEpoch) return;
        await localPrefs.setBool(ApiConstants.keyAutoAddAi, _autoAddAi);
        if (epoch != _sessionEpoch) return;
      }

      if (taskRevision == _taskRevision && results[4] != null) {
        _eisenhowerMatrix = results[4] as Map<String, List<TaskModel>>;
      }
      if (results[5] != null) {
        _habitLogs = results[5] as List<HabitLogModel>;
        _rebuildHabitLogIndex();
      }

      if (_aiPermMutationSeq == aiPermSeqAtStart) {
        await _syncAiPrivacyFromWorkspaces();
        if (epoch != _sessionEpoch) return;
      }
      if (_prefMutationSeq == prefSeqAtStart) {
        await _persistThemeAndLang(_preferences);
        if (epoch != _sessionEpoch) return;
      }

      // Đảm bảo luôn chọn một không gian làm việc cụ thể (không dùng chế độ "Tất cả không gian")
      if (_workspaces.isEmpty) {
        _selectedWorkspaceId = null;
      } else if (_selectedWorkspaceId == null ||
          !_workspaceById.containsKey(_selectedWorkspaceId)) {
        _selectedWorkspaceId = resolveTargetWorkspaceId();
      }
      _cachedFilteredTasks = null;
      _cachedFilteredCategories = null;
      unawaited(syncHomeWidgetNow());
      if (!silent && _todayProductivityReport == null) {
        unawaited(_refreshTodayProductivityInBackground(epoch));
      }
    } catch (e) {
      if (epoch == _sessionEpoch && !silent) {
        _errorMessage = ApiErrorParser.parse(e);
      }
    } finally {
      if (epoch == _sessionEpoch) {
        _isLoading = false;
        _isRefreshing = false;
        notifyListeners();
      }
    }
  }

  Future<void> _syncAiPrivacyFromWorkspaces() async {
    final seq = _aiPermMutationSeq;
    final prefs = await SharedPreferences.getInstance();
    if (seq != _aiPermMutationSeq) return;
    final idsFromBackend = <int>{};
    for (final w in _workspaces) {
      if (w.id != null && w.aiAllowed) {
        idsFromBackend.add(w.id!);
      }
    }
    _aiAllowedWorkspaceIds = idsFromBackend;
    await prefs.setString(
      ApiConstants.keyAiAllowedWorkspaces,
      jsonEncode(idsFromBackend.toList()),
    );
  }

  Future<void> _persistThemeAndLang(UserPreferenceModel pref) async {
    ApiClient.instance.setEnglishLanguage(isEnglishLanguage(pref.language));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ApiConstants.keyTheme, pref.theme);
    await prefs.setString(ApiConstants.keyLanguage, pref.language);
  }

  void startBackgroundSync() {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      fetchAllData(silent: true);
    });
  }

  void stopBackgroundSync() {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
  }

  void selectWorkspace(int? workspaceId) {
    if (workspaceId == null && _workspaces.isNotEmpty) {
      _selectedWorkspaceId = resolveTargetWorkspaceId();
    } else {
      _selectedWorkspaceId = workspaceId;
    }
    _cachedFilteredTasks = null;
    _cachedFilteredCategories = null;
    notifyListeners();
  }

  // Task CRUD
  // Lightweight task-only reconciliation (fast DB queries only — never blocks
  // on workspaces, preferences, or Gemini /productivity/daily).
  Future<void> refreshTasksOnly({bool includeHabitLogs = false}) async {
    final epoch = _sessionEpoch;
    if (_inFlightFetchAll != null) {
      await _inFlightFetchAll;
      if (epoch != _sessionEpoch) return;
    }
    if (_inFlightTaskSync != null) {
      await _inFlightTaskSync;
      if (epoch != _sessionEpoch) return;
    }
    final expectedRevision = _taskRevision;
    final future = _runTaskOnlySync(
      epoch: epoch,
      expectedRevision: expectedRevision,
      includeHabitLogs: includeHabitLogs,
    );
    _inFlightTaskSync = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightTaskSync, future)) {
        _inFlightTaskSync = null;
      }
    }
  }

  Future<void> _runTaskOnlySync({
    required int epoch,
    required int expectedRevision,
    required bool includeHabitLogs,
  }) async {
    try {
      final results = await Future.wait([
        _taskService.getTasks(),
        _taskService
            .getEisenhowerMatrix()
            .then<Map<String, List<TaskModel>>?>((v) => v)
            .catchError((_) => null),
        if (includeHabitLogs)
          _habitService
              .getHabitLogs()
              .then<List<HabitLogModel>?>((v) => v)
              .catchError((_) => null),
      ]);
      if (epoch != _sessionEpoch) return;
      if (expectedRevision == _taskRevision) {
        _reconcileIncomingTasks(results[0] as List<TaskModel>);
        if (results[1] != null) {
          _eisenhowerMatrix = results[1] as Map<String, List<TaskModel>>;
        }
      }
      if (includeHabitLogs && results.length > 2 && results[2] != null) {
        _habitLogs = results[2] as List<HabitLogModel>;
        _rebuildHabitLogIndex();
      }
      unawaited(syncHomeWidgetNow());
      notifyListeners();
    } catch (_) {
      // Background reconciliation errors should not disrupt completed writes.
    }
  }

  // A read started before this write cannot confirm it. Invalidate that
  // snapshot and coalesce overlapping writes into a single lightweight sync.
  Future<void> _refreshAfterTaskWrite(
    int epoch, {
    required int revision,
    bool includeHabitLogs = false,
  }) async {
    if (epoch != _sessionEpoch) return;
    if (_inFlightFetchAll != null) await _inFlightFetchAll;
    if (_inFlightTaskSync != null) await _inFlightTaskSync;
    if (epoch == _sessionEpoch && revision == _taskRevision) {
      final future = _runTaskOnlySync(
        epoch: epoch,
        expectedRevision: revision,
        includeHabitLogs: includeHabitLogs,
      );
      _inFlightTaskSync = future;
      try {
        await future;
      } finally {
        if (identical(_inFlightTaskSync, future)) {
          _inFlightTaskSync = null;
        }
      }
    }
  }

  Future<TaskModel?> createTask(
    TaskModel task, {
    bool refreshAfter = true,
  }) async {
    final epoch = _sessionEpoch;
    try {
      final payload = task.workspaceId == null && _selectedWorkspaceId != null
          ? task.copyWith(workspaceId: _selectedWorkspaceId)
          : task;
      final created = await _taskService.createTask(payload);
      if (epoch != _sessionEpoch) return null;
      final revision = ++_taskRevision;
      final merged = _mergeServerTaskWithFallback(created, payload);
      final existingIdx = merged.id == null
          ? -1
          : _tasks.indexWhere((t) => t.id == merged.id);
      if (existingIdx != -1) {
        _tasks[existingIdx] = merged;
      } else {
        _tasks = [..._tasks, merged];
      }
      _rebuildTaskIndexes();
      _syncEisenhowerMatrixLocally();
      notifyListeners();
      unawaited(syncHomeWidgetNow());
      if (refreshAfter) {
        unawaited(_refreshAfterTaskWrite(epoch, revision: revision));
      }
      return merged;
    } catch (e) {
      if (epoch != _sessionEpoch) return null;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      rethrow;
    }
  }

  Future<TaskModel?> updateTask(
    int id,
    TaskModel task, {
    bool refreshAfter = true,
  }) async {
    final epoch = _sessionEpoch;
    try {
      final updated = await _taskService.updateTask(id, task);
      if (epoch != _sessionEpoch) return null;
      final revision = ++_taskRevision;
      _toggleStates.remove(id)?.pending.clear();
      final idx = _tasks.indexWhere((t) => t.id == id);
      final fallback = idx != -1 ? _tasks[idx] : task;
      final merged = _mergeServerTaskWithFallback(updated, fallback);
      if (idx != -1) {
        _tasks[idx] = merged;
      } else {
        _tasks = [..._tasks, merged];
      }
      _rebuildTaskIndexes();
      _syncEisenhowerMatrixLocally();
      notifyListeners();
      unawaited(syncHomeWidgetNow());
      if (refreshAfter) {
        unawaited(
          _refreshAfterTaskWrite(
            epoch,
            revision: revision,
            includeHabitLogs: true,
          ),
        );
      }
      return merged;
    } catch (e) {
      if (epoch != _sessionEpoch) return null;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      rethrow;
    }
  }

  bool _isOwnedToggleRow(int id, _TaskToggleState state) {
    final currentIdx = _tasks.indexWhere((t) => t.id == id);
    return currentIdx != -1 && identical(_tasks[currentIdx], state.visible);
  }

  Future<bool> toggleTaskCompleted(TaskModel task) async {
    final epoch = _sessionEpoch;
    final id = task.id;
    if (id == null) return false;
    final idx = _tasks.indexWhere((t) => t.id == id);
    final previous = idx == -1 ? task : _tasks[idx];
    if (task.isReadOnlyShared || previous.isReadOnlyShared) {
      _errorMessage = 'Bạn chỉ có quyền xem lịch trình được chia sẻ này.';
      notifyListeners();
      return false;
    }
    final nextStatus = previous.status == 'COMPLETED' ? 'TODO' : 'COMPLETED';
    final updated = previous.copyWith(status: nextStatus);

    var state = _toggleStates[id];
    if (state == null || (idx != -1 && !identical(state.visible, previous))) {
      state = _TaskToggleState(
        confirmed: previous,
        visible: updated,
        pending: [updated],
      );
      _toggleStates[id] = state;
    } else {
      state.pending.add(updated);
      state.visible = updated;
    }

    if (idx != -1) {
      _tasks[idx] = updated;
      _cachedFilteredTasks = null;
      notifyListeners();
      unawaited(syncHomeWidgetNow());
    }

    TaskModel serverResult;
    try {
      serverResult = await _taskService.updateTask(id, updated);
    } catch (e) {
      if (epoch != _sessionEpoch) return false;
      final activeState = _toggleStates[id];
      if (activeState == null || !identical(activeState, state)) return false;
      final pendingIdx = activeState.pending.indexWhere(
        (op) => identical(op, updated),
      );
      if (pendingIdx == -1) return false;
      activeState.pending.removeAt(pendingIdx);

      final currentIdx = _tasks.indexWhere((t) => t.id == id);
      if (idx != -1 &&
          (currentIdx == -1 ||
              !identical(_tasks[currentIdx], activeState.visible))) {
        _toggleStates.remove(id);
        return false;
      }

      if (activeState.pending.isEmpty) {
        _toggleStates.remove(id);
        if (currentIdx != -1) {
          _tasks[currentIdx] = activeState.confirmed;
          _cachedFilteredTasks = null;
          unawaited(syncHomeWidgetNow());
        }
      } else if (currentIdx != -1) {
        final nextVisible = activeState.confirmed.copyWith(
          status: activeState.pending.last.status,
        );
        activeState.visible = nextVisible;
        _tasks[currentIdx] = nextVisible;
        _cachedFilteredTasks = null;
        unawaited(syncHomeWidgetNow());
      }
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }

    if (epoch != _sessionEpoch) return false;
    final activeState = _toggleStates[id];
    if (activeState == null || !identical(activeState, state)) return false;
    final position = activeState.pending.indexWhere(
      (op) => identical(op, updated),
    );
    if (position < 0) return true; // Đã có lần thành công mới hơn xử lý trước.

    final acceptedStatus = serverResult.status.isNotEmpty
        ? serverResult.status
        : updated.status;
    activeState.confirmed = activeState.confirmed.copyWith(
      status: acceptedStatus,
    );
    activeState.pending.removeRange(0, position + 1);
    if (activeState.pending.isNotEmpty) {
      return true;
    }

    _toggleStates.remove(id);
    final currentIdx = _tasks.indexWhere((t) => t.id == id);
    if (idx != -1 &&
        (currentIdx == -1 ||
            !identical(_tasks[currentIdx], activeState.visible))) {
      return true;
    }
    final revision = ++_taskRevision;
    unawaited(
      _refreshAfterTaskWrite(
        epoch,
        revision: revision,
        includeHabitLogs: true,
      ),
    );
    return epoch == _sessionEpoch;
  }

  Future<void> deleteTask(int id, {bool refreshAfter = true}) async {
    final epoch = _sessionEpoch;
    await _taskService.deleteTask(id);
    if (epoch != _sessionEpoch) return;
    final revision = ++_taskRevision;
    _toggleStates.remove(id)?.pending.clear();
    _tasks.removeWhere((t) => t.id == id);
    _temporarilyUnlockedTaskIds.remove(id);
    _rebuildTaskIndexes();
    _syncEisenhowerMatrixLocally();
    notifyListeners();
    unawaited(syncHomeWidgetNow());
    if (refreshAfter) {
      unawaited(_refreshAfterTaskWrite(epoch, revision: revision));
    }
  }

  Future<void> moveTaskQuadrant(int id, String quadrant) async {
    final epoch = _sessionEpoch;
    await _taskService.updateQuadrant(id, quadrant);
    if (epoch != _sessionEpoch) return;
    final revision = ++_taskRevision;
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx != -1) {
      _tasks[idx] = _tasks[idx].copyWith(eisenhowerQuadrant: quadrant);
      _rebuildTaskIndexes();
      _syncEisenhowerMatrixLocally();
      notifyListeners();
    }
    unawaited(_refreshAfterTaskWrite(epoch, revision: revision));
  }

  Future<TaskModel?> duplicateTask(TaskModel task) async {
    final rawDupTitle = task.title.trim();
    final safeTitle = rawDupTitle.length > 255
        ? rawDupTitle.substring(0, 255)
        : rawDupTitle;
    final copy = TaskModel(
      workspaceId: task.workspaceId ?? _selectedWorkspaceId,
      categoryId: task.categoryId,
      categoryType: task.categoryType,
      title: safeTitle,
      description: task.description ?? task.note,
      note: task.note ?? task.description,
      priority: task.priority,
      status: 'TODO',
      eisenhowerQuadrant: task.eisenhowerQuadrant,
      startTime: task.startTime,
      endTime: task.endTime,
      estimatedDurationMinutes: task.estimatedDurationMinutes,
      isRecurring: task.isRecurring,
      recurrenceRule: task.recurrenceRule,
      colorCode: task.colorCode,
      isLocked: task.isLocked,
      locationName: task.locationName,
      latitude: task.latitude,
      longitude: task.longitude,
      mapUrl: task.mapUrl,
      enableNearbySuggestion: task.enableNearbySuggestion,
    );
    return createTask(copy);
  }

  Future<void> leaveSharedTask(int taskId) async {
    final epoch = _sessionEpoch;
    await _shareService.leaveSharedTask(taskId);
    if (epoch != _sessionEpoch) return;
    final revision = ++_taskRevision;
    _toggleStates.remove(taskId)?.pending.clear();
    _tasks.removeWhere((t) => t.id == taskId);
    _rebuildTaskIndexes();
    _syncEisenhowerMatrixLocally();
    notifyListeners();
    unawaited(syncHomeWidgetNow());
    unawaited(_refreshAfterTaskWrite(epoch, revision: revision));
  }

  // Habit check-in (O(1) tra cứu HashSet theo ngày)
  bool isHabitCheckedToday(int taskId) {
    final todayStr = DateTimeUtils.formatDateYYYYMMDD(DateTime.now());
    return _completedHabitTaskIdsByDate[todayStr]?.contains(taskId) ?? false;
  }

  Future<List<HabitLogModel>> getTaskHabitLogs(int taskId) {
    return _habitService.getTaskHabitLogs(taskId);
  }

  Future<void> checkInHabit(int taskId, {String status = 'COMPLETED'}) async {
    final epoch = _sessionEpoch;
    final todayStr = DateTimeUtils.formatDateYYYYMMDD(DateTime.now());
    await _habitService.checkIn(
      taskId: taskId,
      checkInDate: todayStr,
      status: status,
    );
    if (epoch == _sessionEpoch) await fetchAllData(silent: true);
  }

  // Workspaces & Categories CRUD
  Future<WorkspaceModel> createWorkspace(String name) async {
    final epoch = _sessionEpoch;
    final created = await _wsService.createWorkspace(name);
    if (epoch == _sessionEpoch) await fetchAllData(silent: true);
    return created;
  }

  Future<void> renameWorkspace(int id, String name) async {
    final epoch = _sessionEpoch;
    await _wsService.updateWorkspace(id, name: name);
    if (epoch == _sessionEpoch) await fetchAllData(silent: true);
  }

  Future<void> deleteWorkspace(int id) async {
    final epoch = _sessionEpoch;
    await _wsService.deleteWorkspace(id);
    if (epoch != _sessionEpoch) return;
    if (_selectedWorkspaceId == id) _selectedWorkspaceId = null;
    await fetchAllData(silent: true);
  }

  Future<void> setWorkspaceAiPermission(int id, bool allowed) async {
    final seq = ++_aiPermMutationSeq;
    final prevWorkspaces = List<WorkspaceModel>.from(_workspaces);
    final prevAllowedIds = Set<int>.from(_aiAllowedWorkspaceIds);

    // Cập nhật tức thì trên đúng frame nhấn gạt (0ms latency)
    _workspaces = _workspaces
        .map((w) => w.id == id ? w.copyWith(aiAllowed: allowed) : w)
        .toList();
    _rebuildWorkspaceIndex();
    final nextIds = Set<int>.from(_aiAllowedWorkspaceIds);
    if (allowed) {
      nextIds.add(id);
    } else {
      nextIds.remove(id);
    }
    _aiAllowedWorkspaceIds = nextIds;
    notifyListeners();

    try {
      await _wsService.updateWorkspaceAiPermission(id, allowed);
      if (seq == _aiPermMutationSeq) {
        await _syncAiPrivacyFromWorkspaces();
      }
    } catch (e) {
      if (seq == _aiPermMutationSeq) {
        _workspaces = prevWorkspaces;
        _rebuildWorkspaceIndex();
        _aiAllowedWorkspaceIds = prevAllowedIds;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> setWorkspaceAiPermissionsBatch(List<int> allowedIds) async {
    final seq = ++_aiPermMutationSeq;
    final prevWorkspaces = List<WorkspaceModel>.from(_workspaces);
    final prevAllowedIds = Set<int>.from(_aiAllowedWorkspaceIds);
    final targetSet = allowedIds.toSet();

    _workspaces = _workspaces
        .map(
          (w) => w.id != null
              ? w.copyWith(aiAllowed: targetSet.contains(w.id))
              : w,
        )
        .toList();
    _rebuildWorkspaceIndex();
    _aiAllowedWorkspaceIds = targetSet;
    notifyListeners();

    try {
      await _wsService.updateWorkspaceAiPermissionsBatch(allowedIds);
      if (seq == _aiPermMutationSeq) {
        await _syncAiPrivacyFromWorkspaces();
      }
    } catch (e) {
      if (seq == _aiPermMutationSeq) {
        _workspaces = prevWorkspaces;
        _rebuildWorkspaceIndex();
        _aiAllowedWorkspaceIds = prevAllowedIds;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<CategoryModel> createCategory(CategoryModel cat) async {
    final epoch = _sessionEpoch;
    final created = await _wsService.createCategory(
      cat,
      workspaceId: cat.workspaceId ?? _selectedWorkspaceId,
    );
    if (epoch == _sessionEpoch) await fetchAllData(silent: true);
    return created;
  }

  Future<void> updateCategory(int id, CategoryModel cat) async {
    final epoch = _sessionEpoch;
    await _wsService.updateCategory(id, cat);
    if (epoch == _sessionEpoch) await fetchAllData(silent: true);
  }

  Future<void> deleteCategory(int id) async {
    final epoch = _sessionEpoch;
    await _wsService.deleteCategory(id);
    if (epoch == _sessionEpoch) await fetchAllData(silent: true);
  }

  // Productivity
  Future<void> loadProductivityReport({
    String? date,
    bool refresh = false,
  }) async {
    final epoch = _sessionEpoch;
    _isLoadingProductivity = true;
    notifyListeners();
    try {
      final report = await _productivityService.getDailyReport(
        date: date,
        refresh: refresh,
      );
      if (epoch != _sessionEpoch) return;
      _productivityReport = report;
      final todayYmd = DateTimeUtils.formatDateYYYYMMDD(DateTime.now());
      if (date == null || date.trim().isEmpty || date.trim() == todayYmd) {
        _todayProductivityReport = report;
        unawaited(syncHomeWidgetNow());
      }
    } catch (e) {
      if (epoch == _sessionEpoch) {
        _errorMessage = ApiErrorParser.parse(e);
      }
    } finally {
      if (epoch == _sessionEpoch) {
        _isLoadingProductivity = false;
        notifyListeners();
      }
    }
  }

  Future<void> syncHomeWidgetNow() {
    if (ApiClient.instance.token == null || ApiClient.instance.token!.isEmpty) {
      return Future<void>.value();
    }
    return HomeWidgetSyncService.syncWidget(
      tasks: _tasks,
      habitLogs: _habitLogs,
      report: _todayProductivityReport,
      isEnglish: isEnglish,
      resolveColor: resolveTaskCategoryColor,
    );
  }

  // Preferences & Media
  Future<bool> updatePreferences(UserPreferenceModel pref) async {
    final seq = ++_prefMutationSeq;
    final prev = _preferences;
    _errorMessage = null;
    _preferences = pref;
    _autoAddAi = !pref.aiAlwaysAskBeforeChange;
    ApiClient.instance.setEnglishLanguage(isEnglish);
    // Phát notifyListeners() đồng bộ ngay lập tức để công tắc On/Off trượt mượt ở 60/120fps không chờ I/O
    notifyListeners();
    unawaited(syncHomeWidgetNow());

    unawaited(_persistLocalPreferenceCache(pref, _autoAddAi));

    // When signed out (e.g., LoginScreen theme toggle), keep changes local without hitting protected /preferences API
    if (ApiClient.instance.token == null || ApiClient.instance.token!.isEmpty) {
      return true;
    }
    try {
      final serverPref = await _prefService.updatePreferences(pref);
      // Bỏ qua phản hồi cũ nếu người dùng đã gạt thêm công tắc khác sau đó (chống nhảy ngược UI)
      if (seq == _prefMutationSeq) {
        final wasEnglish = isEnglish;
        _preferences = serverPref;
        _autoAddAi = !_preferences.aiAlwaysAskBeforeChange;
        unawaited(_persistLocalPreferenceCache(_preferences, _autoAddAi));
        if (wasEnglish != isEnglish) {
          notifyListeners();
          unawaited(syncHomeWidgetNow());
        }
      }
      return true;
    } catch (e) {
      if (seq == _prefMutationSeq) {
        final wasEnglish = isEnglish;
        _preferences = prev;
        _autoAddAi = !prev.aiAlwaysAskBeforeChange;
        unawaited(_persistLocalPreferenceCache(prev, _autoAddAi));
        _errorMessage = ApiErrorParser.parse(e);
        notifyListeners();
        if (wasEnglish != isEnglish) unawaited(syncHomeWidgetNow());
      }
      return false;
    }
  }

  Future<void> _persistLocalPreferenceCache(
    UserPreferenceModel pref,
    bool autoAddAi,
  ) async {
    await _persistThemeAndLang(pref);
    final localPrefs = await SharedPreferences.getInstance();
    await localPrefs.setBool(ApiConstants.keyAutoAddAi, autoAddAi);
  }

  Future<void> toggleTheme() async {
    final nextTheme = isDarkTheme ? 'LIGHT' : 'DARK';
    await updatePreferences(_preferences.copyWith(theme: nextTheme));
  }

  Future<void> setLanguage(String lang) async {
    await updatePreferences(_preferences.copyWith(language: lang));
  }

  Future<Map<String, dynamic>> uploadBackground(
    String filePath,
    String fileName,
  ) async {
    final res = await _prefService.uploadBackground(filePath, fileName);
    _preferences = await _prefService.getPreferences();
    await loadMediaHistory();
    notifyListeners();
    return res;
  }

  Future<void> loadMediaHistory() async {
    final epoch = _sessionEpoch;
    try {
      final results = await Future.wait([
        _prefService.getMediaHistory(type: 'BACKGROUND'),
        _prefService.getMediaHistory(type: 'AVATAR'),
      ]);
      if (epoch != _sessionEpoch) return;
      _backgroundHistory = results[0];
      _avatarHistory = results[1];
      notifyListeners();
    } catch (_) {}
  }

  Future<void> deleteMediaHistory(int id) async {
    await _prefService.deleteMediaHistory(id);
    _backgroundHistory.removeWhere((m) => m.id == id);
    _avatarHistory.removeWhere((m) => m.id == id);
    notifyListeners();
  }

  Future<Map<String, dynamic>> sendDailyDigestNow() {
    return _prefService.sendDailyDigestNow();
  }

  // KhungGio & AI History
  Future<void> loadTimeSlots() async {
    _timeSlots = await _aiService.getTimeSlots();
    notifyListeners();
  }

  Future<void> saveTimeSlots(List<KhungGioItem> slots) async {
    _timeSlots = await _aiService.updateTimeSlots(slots);
    notifyListeners();
  }

  Future<void> resetDefaultTimeSlots() async {
    _timeSlots = await _aiService.resetDefaultTimeSlots();
    notifyListeners();
  }

  Future<void> loadAiHistory({int limit = 20}) async {
    _aiHistory = await _aiService.getHistory(limit: limit);
    notifyListeners();
  }

  void clearOnLogout() {
    _sessionEpoch++;
    _toggleStates.clear();
    _prefMutationSeq++;
    _aiPermMutationSeq++;
    _inFlightFetchAll = null;
    _inFlightTaskSync = null;
    _inFlightTodayProductivity = null;
    stopBackgroundSync();
    _isLoading = false;
    _isRefreshing = false;
    _isLoadingProductivity = false;
    _errorMessage = null;
    _tasks = [];
    _workspaces = [];
    _categories = [];
    _workspaceById = HashMap<int, WorkspaceModel>();
    _categoryById = HashMap<int, CategoryModel>();
    _categoryByNormalizedType = HashMap<String, CategoryModel>();
    _taskCountByWorkspaceId = HashMap<int, int>();
    _completedHabitTaskIdsByDate = HashMap<String, HashSet<int>>();
    _cachedFilteredTasks = null;
    _cachedFilteredCategories = null;
    _selectedWorkspaceId = null;
    _eisenhowerMatrix = {
      'DO_FIRST': [],
      'SCHEDULE': [],
      'DELEGATE': [],
      'DONT_DO': [],
    };
    _habitLogs = [];
    _productivityReport = null;
    _todayProductivityReport = null;
    _backgroundHistory = [];
    _avatarHistory = [];
    _timeSlots = [];
    _aiHistory = [];
    _aiAllowedWorkspaceIds = {};
    _isGlobalPrivacyUnlocked = false;
    _temporarilyUnlockedTaskIds.clear();
    unawaited(HomeWidgetSyncService.clearWidget());
    notifyListeners();
  }

  @override
  void dispose() {
    _sessionEpoch++;
    _prefMutationSeq++;
    _aiPermMutationSeq++;
    stopBackgroundSync();
    super.dispose();
  }
}
