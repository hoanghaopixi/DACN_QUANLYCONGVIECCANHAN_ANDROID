import 'package:dio/dio.dart';
import '../../core/security/input_security_guard.dart';
import '../models/location_models.dart';
import 'api_client.dart';

class LocationService {
  static const Set<String> _fakeAreaLabels = {
    'vị trí của bạn',
    'vị trí hiện tại',
    'đã định vị gps',
    'đã bật gps',
    'gps active',
    'current location',
    'your location',
  };

  static String sanitizeRealAreaName(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return '';
    return _fakeAreaLabels.contains(trimmed.toLowerCase()) ? '' : trimmed;
  }

  static String formatCoordinatesLabel(double lat, double lng) {
    return '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
  }

  final Dio _dio = ApiClient.instance.dio;

  Future<NearbySearchResponse> searchNearby({
    String? title,
    String? note,
    String? locationName,
    double? latitude,
    double? longitude,
    int limit = 10,
    bool forceSearch = false,
  }) async {
    final safeLimit = InputSecurityGuard.clampLimit(limit, min: 1, max: 30);
    final res = await _dio.post('/locations/nearby', data: {
      'title': ?title,
      'note': ?note,
      'locationName': ?locationName,
      'latitude': ?latitude,
      'longitude': ?longitude,
      'limit': safeLimit,
      'forceSearch': forceSearch,
    });
    return NearbySearchResponse.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<Map<String, dynamic>> recordPlaceVisit({
    String? taskTitle,
    String? taskNote,
    String? activityKey,
    required String placeName,
    String? address,
    String? placeId,
    String? cid,
    double? latitude,
    double? longitude,
    double? rating,
    int? ratingCount,
    String? mapUrl,
  }) async {
    final safeMapUrl = InputSecurityGuard.sanitizeExternalUrl(mapUrl);
    final res = await _dio.post('/locations/record-visit', data: {
      'taskTitle': ?taskTitle,
      'taskNote': ?taskNote,
      if (activityKey != null && activityKey.isNotEmpty)
        'activityKey': activityKey,
      'placeName': placeName,
      'address': ?address,
      'placeId': ?placeId,
      'cid': ?cid,
      'latitude': ?latitude,
      'longitude': ?longitude,
      'rating': ?rating,
      'ratingCount': ?ratingCount,
      'mapUrl': ?safeMapUrl,
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<ReverseGeocodeResponse> reverseGeocode(double lat, double lng) async {
    final res = await _dio.get(
      '/locations/reverse',
      queryParameters: {'lat': lat, 'lng': lng},
    );
    return ReverseGeocodeResponse.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<ReverseGeocodeResponse> geocodeArea(String query) async {
    final safeQuery = InputSecurityGuard.sanitizeSearchKeyword(query) ?? '';
    final res = await _dio.get(
      '/locations/geocode',
      queryParameters: {'q': safeQuery},
    );
    return ReverseGeocodeResponse.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }

  Future<ReverseGeocodeResponse> networkLocate() async {
    final res = await _dio.get('/locations/network-locate');
    return ReverseGeocodeResponse.fromJson(
        Map<String, dynamic>.from(res.data as Map));
  }
}
