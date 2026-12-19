import 'package:dio/dio.dart';
import '../models/notification_models.dart';
import 'api_client.dart';

class NotificationService {
  final Dio _dio = ApiClient.instance.dio;

  Future<List<NotificationModel>> getNotifications() async {
    final res = await _dio.get('/notifications');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => NotificationModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<NotificationModel>> evaluateNotifications() async {
    final res = await _dio.post('/notifications/evaluate');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => NotificationModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<int> getUnreadCount() async {
    final res = await _dio.get('/notifications/unread-count');
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['unreadCount'] as num?)?.toInt() ?? 0;
  }

  Future<void> markAsRead(int id) async {
    await _dio.put('/notifications/$id/read');
  }

  Future<void> markAllAsRead() async {
    await _dio.put('/notifications/read-all');
  }

  Future<void> deleteNotification(int id) async {
    await _dio.delete('/notifications/$id');
  }

  Future<void> clearAll() async {
    await _dio.delete('/notifications/clear-all');
  }

  Future<NotificationModel> createNotification({
    required String title,
    String message = '',
    String type = 'reminder',
    int? taskId,
  }) async {
    final res = await _dio.post('/notifications', data: {
      'title': title,
      'message': message,
      'type': type,
      'taskId': ?taskId,
    });
    return NotificationModel.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }
}
