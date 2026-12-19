import 'package:dio/dio.dart';
import '../models/task_models.dart';
import 'api_client.dart';

class TaskService {
  final Dio _dio = ApiClient.instance.dio;

  Future<List<TaskModel>> getTasks({int? workspaceId}) async {
    final res = await _dio.get(
      '/tasks',
      queryParameters: {
        'workspaceId': ?workspaceId,
      },
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => TaskModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<TaskModel> createTask(TaskModel task) async {
    final res = await _dio.post('/tasks', data: task.toJson());
    return TaskModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<TaskModel> updateTask(int id, TaskModel task) async {
    final res = await _dio.put('/tasks/$id', data: task.toJson());
    return TaskModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> deleteTask(int id) async {
    await _dio.delete('/tasks/$id');
  }

  Future<Map<String, dynamic>> getStats({int? workspaceId}) async {
    final res = await _dio.get(
      '/tasks/stats',
      queryParameters: {
        'workspaceId': ?workspaceId,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, List<TaskModel>>> getEisenhowerMatrix(
      {int? workspaceId}) async {
    final res = await _dio.get(
      '/tasks/eisenhower',
      queryParameters: {
        'workspaceId': ?workspaceId,
      },
    );
    final raw = Map<String, dynamic>.from(res.data as Map);
    List<TaskModel> parseList(String primaryKey, String altKey) {
      final list = (raw[primaryKey] ?? raw[altKey]) as List? ?? [];
      return list
          .whereType<Map>()
          .map((e) => TaskModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return {
      'DO_FIRST': parseList('doFirst', 'DO_FIRST'),
      'SCHEDULE': parseList('schedule', 'SCHEDULE'),
      'DELEGATE': parseList('delegate', 'DELEGATE'),
      'DONT_DO': parseList('dontDo', 'DONT_DO'),
    };
  }

  Future<TaskModel> updateQuadrant(int id, String quadrant) async {
    final res = await _dio.patch(
      '/tasks/$id/quadrant',
      data: {'quadrant': quadrant},
    );
    return TaskModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  // Subtasks
  Future<List<SubtaskModel>> getSubtasks(int taskId) async {
    final res = await _dio.get('/tasks/$taskId/subtasks');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => SubtaskModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<SubtaskModel> createSubtask(int taskId, SubtaskModel subtask) async {
    final res = await _dio.post(
      '/tasks/$taskId/subtasks',
      data: subtask.toCreateJson(),
    );
    return SubtaskModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<SubtaskModel> updateSubtask(int subtaskId, SubtaskModel subtask) async {
    final res =
        await _dio.put('/tasks/subtasks/$subtaskId', data: subtask.toJson());
    return SubtaskModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<SubtaskModel> toggleSubtask(int subtaskId) async {
    final res = await _dio.patch('/tasks/subtasks/$subtaskId/toggle');
    return SubtaskModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> deleteSubtask(int subtaskId) async {
    await _dio.delete('/tasks/subtasks/$subtaskId');
  }
}
