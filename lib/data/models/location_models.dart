class NearbyPlaceItem {
  final String name;
  final String address;
  final String category;
  final double latitude;
  final double longitude;
  final int distanceMeters;
  final double distanceKm;
  final String distanceLabel;
  final int estimatedMinutes;
  final double? rating;
  final int? ratingCount;
  final String? placeId;
  final String? cid;
  final String? phone;
  final String googleMapsUrl;
  final String directionsUrl;
  final String? source;
  final int visitCount;
  final bool isFrequentPlace;

  NearbyPlaceItem({
    required this.name,
    required this.address,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.distanceMeters,
    required this.distanceKm,
    required this.distanceLabel,
    required this.estimatedMinutes,
    this.rating,
    this.ratingCount,
    this.placeId,
    this.cid,
    this.phone,
    required this.googleMapsUrl,
    required this.directionsUrl,
    this.source,
    this.visitCount = 0,
    this.isFrequentPlace = false,
  });

  factory NearbyPlaceItem.fromJson(Map<String, dynamic> json) {
    return NearbyPlaceItem(
      name: json['name']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      distanceMeters: (json['distanceMeters'] as num?)?.toInt() ?? 0,
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
      distanceLabel: json['distanceLabel']?.toString() ?? '',
      estimatedMinutes: (json['estimatedMinutes'] as num?)?.toInt() ?? 0,
      rating: (json['rating'] as num?)?.toDouble(),
      ratingCount: (json['ratingCount'] as num?)?.toInt(),
      placeId: json['placeId']?.toString(),
      cid: json['cid']?.toString(),
      phone: json['phone']?.toString(),
      googleMapsUrl: json['googleMapsUrl']?.toString() ?? '',
      directionsUrl: json['directionsUrl']?.toString() ?? '',
      source: json['source']?.toString(),
      visitCount: (json['visitCount'] as num?)?.toInt() ?? 0,
      isFrequentPlace: json['isFrequentPlace'] as bool? ?? false,
    );
  }
}

class NearbySearchResponse {
  final bool eligible;
  final bool hasSpecificLocation;
  final String? activityKey;
  final String? detectedActivity;
  final String? activityIcon;
  final String? searchKeyword;
  final String? userAreaName;
  final String? dataProvider;
  final String? googleMapsSearchUrl;
  final int totalFound;
  final List<NearbyPlaceItem> places;

  NearbySearchResponse({
    required this.eligible,
    required this.hasSpecificLocation,
    this.activityKey,
    this.detectedActivity,
    this.activityIcon,
    this.searchKeyword,
    this.userAreaName,
    this.dataProvider,
    this.googleMapsSearchUrl,
    required this.totalFound,
    required this.places,
  });

  factory NearbySearchResponse.fromJson(Map<String, dynamic> json) {
    final rawPlaces = json['places'];
    return NearbySearchResponse(
      eligible: json['eligible'] as bool? ?? false,
      hasSpecificLocation: json['hasSpecificLocation'] as bool? ?? false,
      activityKey: json['activityKey']?.toString(),
      detectedActivity: json['detectedActivity']?.toString(),
      activityIcon: json['activityIcon']?.toString(),
      searchKeyword: json['searchKeyword']?.toString(),
      userAreaName: json['userAreaName']?.toString(),
      dataProvider: json['dataProvider']?.toString(),
      googleMapsSearchUrl: json['googleMapsSearchUrl']?.toString(),
      totalFound: (json['totalFound'] as num?)?.toInt() ?? 0,
      places: rawPlaces is List
          ? rawPlaces
              .whereType<Map>()
              .map((e) => NearbyPlaceItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class ReverseGeocodeResponse {
  final double? latitude;
  final double? longitude;
  final String areaName;
  final String fullAddress;

  ReverseGeocodeResponse({
    this.latitude,
    this.longitude,
    required this.areaName,
    required this.fullAddress,
  });

  factory ReverseGeocodeResponse.fromJson(Map<String, dynamic> json) {
    return ReverseGeocodeResponse(
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      areaName: json['areaName']?.toString() ?? '',
      fullAddress: json['fullAddress']?.toString() ?? '',
    );
  }
}
