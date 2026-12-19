import 'package:dio/dio.dart';
import '../models/productivity_models.dart';
import 'api_client.dart';

class ProductivityService {
  final Dio _dio = ApiClient.instance.dio;

  Future<ProductivityReport> getDailyReport({
    String? date,
    bool refresh = false,
  }) async {
    final res = await _dio.get(
      '/productivity/daily',
      queryParameters: {
        if (date != null && date.isNotEmpty) 'date': date,
        if (refresh) 'refresh': true,
      },
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    return ProductivityReport.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }
}
