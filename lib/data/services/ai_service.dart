import 'package:dio/dio.dart';

import '../../core/security/input_security_guard.dart';
import '../models/ai_models.dart';
import '../models/task_models.dart';
import 'api_client.dart';

class AiService {
  final Dio _dio = ApiClient.instance.dio;

  Future<AiParseTaskResponse> parseTask({
    required String prompt,
    required String currentDateTime,
    int? workspaceId,
  }) async {
    final res = await _dio.post(
      '/ai/parse-task',
      data: {
        'prompt': prompt,
        'currentDateTime': currentDateTime,
        'workspaceId': ?workspaceId,
        'language': ApiClient.instance.isEnglish ? 'en' : 'vi',
      },
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    return AiParseTaskResponse.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }

  Future<List<SubtaskModel>> breakdownTask(int taskId) async {
    final res = await _dio.post(
      '/ai/tasks/$taskId/breakdown',
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => SubtaskModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<SubtaskModel>> breakdownByPrompt({
    int? taskId,
    required String title,
    String? description,
    int? durationMinutes,
  }) async {
    final res = await _dio.post(
      '/ai/breakdown',
      data: {
        'taskId': ?taskId,
        'title': title,
        'description': ?description,
        'durationMinutes': ?durationMinutes,
        'language': ApiClient.instance.isEnglish ? 'en' : 'vi',
      },
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => SubtaskModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<AutoScheduleResponse> autoSchedule({
    required String targetDate,
    int? workspaceId,
    List<int>? taskIds,
    List<Map<String, dynamic>>? plannedSlots,
    bool applyImmediately = false,
    String? breakStartTime,
    String? breakEndTime,
  }) async {
    final res = await _dio.post(
      '/ai/auto-schedule',
      data: {
        'targetDate': targetDate,
        'workspaceId': ?workspaceId,
        'taskIds': ?taskIds,
        'plannedSlots': ?plannedSlots,
        'applyImmediately': applyImmediately,
        'breakStartTime': ?breakStartTime,
        'breakEndTime': ?breakEndTime,
      },
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    return AutoScheduleResponse.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }

  Future<ScheduleImportPreview> previewScheduleImport({
    required List<String> filePaths,
    String? prompt,
  }) async {
    final multipartFiles = <MultipartFile>[];
    for (final path in filePaths) {
      final name = path.split(RegExp(r'[/\\]')).last;
      multipartFiles.add(
        await MultipartFile.fromFile(
          path,
          filename: name,
          contentType: inferUploadMediaType(name),
        ),
      );
    }
    final formData = FormData.fromMap({
      'files': multipartFiles,
      if (prompt != null && prompt.trim().isNotEmpty) 'prompt': prompt.trim(),
    });
    final res = await _dio.post(
      '/ai/import-schedule/preview',
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 120),
        receiveTimeout: const Duration(seconds: 120),
      ),
    );
    return ScheduleImportPreview.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }

  Future<Map<String, dynamic>> applyScheduleImport({
    int? workspaceId,
    required List<Map<String, dynamic>> decisions,
  }) async {
    final res = await _dio.post(
      '/ai/import-schedule/apply',
      data: {'workspaceId': ?workspaceId, 'decisions': decisions},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<AiHistoryItem>> getHistory({int limit = 20}) async {
    final safeLimit = InputSecurityGuard.clampLimit(limit, min: 1, max: 100);
    final res = await _dio.get(
      '/ai/history',
      queryParameters: {'limit': safeLimit},
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => AiHistoryItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<AiNoteSummaryResponse> summarizeNotes({
    int? noteId,
    int? workspaceId,
    String? prompt,
  }) async {
    final res = await _dio.post(
      '/ai/summarize-notes',
      data: {
        'noteId': ?noteId,
        'workspaceId': ?workspaceId,
        if (prompt != null && prompt.trim().isNotEmpty) 'prompt': prompt.trim(),
        'language': ApiClient.instance.isEnglish ? 'en' : 'vi',
      },
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    return AiNoteSummaryResponse.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }

  Future<Map<String, dynamic>> getModelRotationStatus() async {
    final res = await _dio.get('/ai/models/status');
    return Map<String, dynamic>.from(res.data as Map);
  }

  // KhungGio (Time Slots)
  Future<List<KhungGioItem>> getTimeSlots() async {
    final res = await _dio.get('/schedule/time-slots');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => KhungGioItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<KhungGioItem>> updateTimeSlots(List<KhungGioItem> slots) async {
    final res = await _dio.put(
      '/schedule/time-slots',
      data: {'slots': slots.map((e) => e.toJson()).toList()},
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => KhungGioItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<KhungGioItem>> resetDefaultTimeSlots() async {
    final res = await _dio.post('/schedule/time-slots/reset-default');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => KhungGioItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Trợ lý AI chuyên biệt cho Không gian Đội nhóm (độc lập với cá nhân)
  Future<Map<String, dynamic>> teamAssist(
    int workspaceId,
    String prompt, {
    bool autoAssign = true,
  }) async {
    final res = await _dio.post(
      '/ai/team/$workspaceId/assist',
      data: {
        'prompt': prompt,
        'autoAssign': autoAssign,
        'language': ApiClient.instance.isEnglish ? 'en' : 'vi',
      },
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// Phân tích nhanh tiến độ, rủi ro & tải thành viên Đội nhóm
  Future<Map<String, dynamic>> teamInsights(int workspaceId) async {
    final res = await _dio.get('/ai/team/$workspaceId/insights');
    return Map<String, dynamic>.from(res.data as Map);
  }
}
