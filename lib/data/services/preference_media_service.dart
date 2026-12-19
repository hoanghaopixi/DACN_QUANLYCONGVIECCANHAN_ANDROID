import 'package:dio/dio.dart';
import '../models/media_models.dart';
import '../models/preference_models.dart';
import 'api_client.dart';

class PreferenceMediaService {
  final Dio _dio = ApiClient.instance.dio;

  Future<UserPreferenceModel> getPreferences() async {
    final res = await _dio.get('/preferences');
    return UserPreferenceModel.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<UserPreferenceModel> updatePreferences(
      UserPreferenceModel pref) async {
    final res = await _dio.put('/preferences', data: pref.toJson());
    return UserPreferenceModel.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<Map<String, dynamic>> uploadBackground(
      String filePath, String fileName) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: fileName,
        contentType: inferUploadMediaType(fileName),
      ),
    });
    final res = await _dio.post(
      '/preferences/upload-background',
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 120),
        receiveTimeout: const Duration(seconds: 120),
      ),
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> sendDailyDigestNow() async {
    final res = await _dio.post('/preferences/daily-digest/send-now');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<MediaHistoryItem>> getMediaHistory({String? type}) async {
    final res = await _dio.get(
      '/media/history',
      queryParameters: {
        if (type != null && type.isNotEmpty) 'type': type,
      },
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => MediaHistoryItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> deleteMediaHistory(int id) async {
    await _dio.delete('/media/history/$id');
  }

  Future<Map<String, dynamic>> getDatabaseTableStats() async {
    final res = await _dio.get('/system/table-stats');
    return Map<String, dynamic>.from(res.data as Map);
  }
}
