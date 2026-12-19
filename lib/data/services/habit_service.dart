import 'package:dio/dio.dart';
import '../models/task_models.dart';
import 'api_client.dart';

class HabitService {
  final Dio _dio = ApiClient.instance.dio;

  Future<List<HabitLogModel>> getHabitLogs() async {
    final res = await _dio.get('/habits');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => HabitLogModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<HabitLogModel>> getTaskHabitLogs(int taskId) async {
    final res = await _dio.get('/habits/tasks/$taskId');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => HabitLogModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<HabitLogModel> checkIn({
    required int taskId,
    required String checkInDate,
    String status = 'COMPLETED',
    String? note,
  }) async {
    final res = await _dio.post('/habits/check-in', data: {
      'taskId': taskId,
      'checkInDate': checkInDate,
      'status': status,
      'note': ?note,
    });
    return HabitLogModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }
}
