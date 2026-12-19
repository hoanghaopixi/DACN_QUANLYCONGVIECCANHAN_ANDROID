import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/security/input_security_guard.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../data/models/location_models.dart';
import '../../../data/services/location_service.dart';
import '../../../providers/task_provider.dart';
import '../common/app_animations.dart';

Future<NearbyPlaceItem?> showNearbyPlacesModal(
  BuildContext context, {
  required String taskTitle,
  String? taskNote,
  String? locationName,
  double? initialLat,
  double? initialLng,
}) {
  final defaultQuery = context.tr('Quán cà phê', 'Coffee shop');
  return showSmoothBottomSheet<NearbyPlaceItem>(
    context: context,
    builder: (_) => _NearbyPlacesSheet(
      taskTitle: taskTitle,
      defaultQuery: defaultQuery,
      taskNote: taskNote,
      locationName: locationName,
      initialLat: initialLat,
      initialLng: initialLng,
    ),
  );
}

class _NearbyPlacesSheet extends StatefulWidget {
  final String taskTitle;
  final String defaultQuery;
  final String? taskNote;
  final String? locationName;
  final double? initialLat;
  final double? initialLng;

  const _NearbyPlacesSheet({
    required this.taskTitle,
    required this.defaultQuery,
    this.taskNote,
    this.locationName,
    this.initialLat,
    this.initialLng,
  });

  @override
  State<_NearbyPlacesSheet> createState() => _NearbyPlacesSheetState();
}

class _NearbyPlacesSheetState extends State<_NearbyPlacesSheet> {
  final LocationService _locationService = LocationService();
  late final TextEditingController _queryCtrl;
  final _areaCtrl = TextEditingController();

  double? _lat;
  double? _lng;
  String? _areaLabel;
  bool _loading = false;
  String Function(BuildContext)? _error;
  NearbySearchResponse? _response;

  @override
  void initState() {
    super.initState();
    final initialTitle = widget.taskTitle.trim();
    final smartQuery =
        initialTitle.length >= 2 && RegExp(r'[a-zA-ZÀ-ỹ]').hasMatch(initialTitle)
            ? initialTitle
            : widget.defaultQuery;
    _queryCtrl = TextEditingController(text: smartQuery);
    _lat = widget.initialLat;
    _lng = widget.initialLng;
    _initAndSearch();
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _areaCtrl.dispose();
    super.dispose();
  }

  Future<void> _initAndSearch() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    if (_lat == null || _lng == null) {
      await _resolveDeviceOrCachedCoords(preferGps: false);
    }

    await _searchNearby(force: true);
  }

  Future<void> _resolveDeviceOrCachedCoords({bool preferGps = true}) async {
    if (!preferGps && mounted) {
      final prefsModel = context.read<TaskProvider>().preferences;
      final savedAreaName =
          LocationService.sanitizeRealAreaName(prefsModel.currentAreaName);
      if (prefsModel.currentLatitude != null &&
          prefsModel.currentLongitude != null) {
        _lat = prefsModel.currentLatitude;
        _lng = prefsModel.currentLongitude;
        if (savedAreaName.isNotEmpty) {
          _areaLabel = savedAreaName;
        } else {
          _syncLocationPreferenceInBackground(_lat!, _lng!, reverseArea: true);
        }
        return;
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(ApiConstants.keyCachedCoords);
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          final cachedLat = (decoded['lat'] as num?)?.toDouble();
          final cachedLng = (decoded['lng'] as num?)?.toDouble();
          final cachedArea = LocationService.sanitizeRealAreaName(
              decoded['areaName']?.toString());
          if (cachedLat != null && cachedLng != null) {
            _lat = cachedLat;
            _lng = cachedLng;
            if (savedAreaName.isNotEmpty) {
              _areaLabel = savedAreaName;
            } else if (cachedArea.isNotEmpty) {
              _areaLabel = cachedArea;
            } else {
              _syncLocationPreferenceInBackground(_lat!, _lng!,
                  reverseArea: true);
            }
            return;
          }
        }
      } catch (_) {}
    }

    var permissionGranted = false;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      permissionGranted = perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always;
      if (serviceEnabled && permissionGranted) {
        Position? pos;
        try {
          pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 6),
            ),
          );
        } catch (_) {
          pos = await Geolocator.getLastKnownPosition();
        }
        if (pos != null) {
          _lat = pos.latitude;
          _lng = pos.longitude;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            ApiConstants.keyCachedCoords,
            jsonEncode({'lat': _lat, 'lng': _lng}),
          );
          _syncLocationPreferenceInBackground(_lat!, _lng!, reverseArea: true);
          return;
        }
      }
    } catch (_) {}

    if (_lat == null || _lng == null) {
      // Nếu đã cấp quyền nhưng thiết bị/máy ảo chưa có tín hiệu GPS, dùng định vị mạng thực tế từ Backend.
      if (permissionGranted) {
        try {
          final net = await _locationService.networkLocate();
          if (net.latitude != null && net.longitude != null) {
            final realArea = LocationService.sanitizeRealAreaName(net.areaName);
            _lat = net.latitude;
            _lng = net.longitude;
            _areaLabel = realArea.isNotEmpty
                ? realArea
                : LocationService.formatCoordinatesLabel(_lat!, _lng!);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(
              ApiConstants.keyCachedCoords,
              jsonEncode({'lat': _lat, 'lng': _lng, 'areaName': _areaLabel}),
            );
            _syncLocationPreferenceInBackground(_lat!, _lng!,
                areaName: _areaLabel);
            return;
          }
        } catch (_) {}
      }
      if (mounted) {
        final savedArea = LocationService.sanitizeRealAreaName(
            context.read<TaskProvider>().preferences.currentAreaName);
        if (savedArea.isNotEmpty) {
          try {
            final geo = await _locationService.geocodeArea(savedArea);
            if (geo.latitude != null && geo.longitude != null) {
              final resolved =
                  LocationService.sanitizeRealAreaName(geo.areaName);
              _lat = geo.latitude;
              _lng = geo.longitude;
              _areaLabel = resolved.isNotEmpty ? resolved : savedArea;
              return;
            }
          } catch (_) {}
        }
      }
    }
  }

  Future<void> _syncLocationPreferenceInBackground(
    double lat,
    double lng, {
    String? areaName,
    bool reverseArea = false,
  }) async {
    try {
      var resolvedArea = LocationService.sanitizeRealAreaName(areaName);
      if (reverseArea || resolvedArea.isEmpty) {
        final rev = await _locationService.reverseGeocode(lat, lng);
        final realRev = LocationService.sanitizeRealAreaName(rev.areaName);
        if (realRev.isNotEmpty) {
          resolvedArea = realRev;
        }
      }
      if (resolvedArea.isEmpty) {
        resolvedArea = LocationService.formatCoordinatesLabel(lat, lng);
      }
      if (mounted) setState(() => _areaLabel = resolvedArea);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          ApiConstants.keyCachedCoords,
          jsonEncode({'lat': lat, 'lng': lng, 'areaName': resolvedArea}),
        );
      } catch (_) {}
      if (!mounted) return;
      final tp = context.read<TaskProvider>();
      await tp.updatePreferences(tp.preferences.copyWith(
        allowLocation: true,
        currentLatitude: lat,
        currentLongitude: lng,
        currentAreaName: resolvedArea,
      ));
    } catch (_) {}
  }

  Future<void> _searchNearby({bool force = true}) async {
    if (!mounted) return;
    if (_lat == null || _lng == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = (ctx) => ctx.tr(
            'Chưa xác định được vị trí hiện tại. Hãy bật GPS hoặc nhập khu vực bên trên rồi nhấn Tìm kiếm và áp dụng.',
            'Could not determine your current location yet. Enable GPS or enter your area above and tap Search & apply.',
          );
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final effectiveTitle = _queryCtrl.text.trim().isNotEmpty
        ? _queryCtrl.text.trim()
        : (widget.taskTitle.trim().isNotEmpty
            ? widget.taskTitle.trim()
            : widget.defaultQuery);
    try {
      final res = await _locationService.searchNearby(
        title: effectiveTitle,
        note: widget.taskNote,
        locationName: widget.locationName,
        latitude: _lat,
        longitude: _lng,
        limit: 10,
        forceSearch: force,
      );
      if (mounted) {
        setState(() {
          _response = res;
          final realUserArea =
              LocationService.sanitizeRealAreaName(res.userAreaName);
          if (realUserArea.isNotEmpty) {
            _areaLabel = realUserArea;
          }
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e));
          _loading = false;
        });
      }
    }
  }

  Future<void> _geocodeManualArea() async {
    final q = _areaCtrl.text.trim();
    if (q.isEmpty) {
      await _searchNearby(force: true);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final geo = await _locationService.geocodeArea(q);
      if (geo.latitude != null && geo.longitude != null) {
        final resolved = LocationService.sanitizeRealAreaName(geo.areaName);
        _lat = geo.latitude;
        _lng = geo.longitude;
        _areaLabel = resolved.isNotEmpty ? resolved : q;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          ApiConstants.keyCachedCoords,
          jsonEncode({'lat': _lat, 'lng': _lng, 'areaName': _areaLabel}),
        );
        _syncLocationPreferenceInBackground(_lat!, _lng!,
            areaName: _areaLabel);
        await _searchNearby(force: true);
      } else {
        if (!mounted) return;
        String notFoundMsg(BuildContext ctx) => ctx.tr(
          'Không tìm thấy tọa độ cho khu vực "$q".',
          'Could not find coordinates for "$q".',
        );
        setState(() {
          _error = notFoundMsg;
          _loading = false;
        });
        showValidationSnackBar(context, notFoundMsg(context));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e));
          _loading = false;
        });
      }
    }
  }

  Future<void> _launchExternal(String url) async {
    final uri = InputSecurityGuard.parseSafeExternalUri(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _selectPlace(NearbyPlaceItem place) async {
    try {
      await _locationService.recordPlaceVisit(
        taskTitle: _queryCtrl.text.trim().isNotEmpty
            ? _queryCtrl.text.trim()
            : widget.taskTitle,
        taskNote: widget.taskNote,
        activityKey: _response?.activityKey,
        placeName: place.name,
        address: place.address,
        placeId: place.placeId,
        cid: place.cid,
        latitude: place.latitude,
        longitude: place.longitude,
        rating: place.rating,
        ratingCount: place.ratingCount,
        mapUrl: place.googleMapsUrl,
      );
    } catch (_) {}
    if (mounted) Navigator.of(context).pop(place);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom + media.padding.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: media.size.height * 0.86,
      ),
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.fromLTRB(18, 14, 18, 16 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: palette.glassBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.primaryBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.location_on_rounded, color: palette.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.tr(
                              'Gợi ý địa điểm gần bạn',
                              'Nearby place suggestions',
                            ),
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_response?.dataProvider != null &&
                            _response!.dataProvider!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: palette.primaryBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _response!.dataProvider!,
                              style: TextStyle(
                                color: palette.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    Text(
                      _areaLabel != null && _areaLabel!.isNotEmpty
                          ? context.tr(
                              'Khu vực: $_areaLabel',
                              'Area: $_areaLabel',
                            )
                          : context.tr(
                              'Tìm địa điểm phù hợp cho "${_queryCtrl.text}"',
                              'Finding places for "${_queryCtrl.text}"',
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(color: palette.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.tr('Định vị lại GPS', 'Refresh GPS location'),
                onPressed: _loading
                    ? null
                    : () async {
                        await _resolveDeviceOrCachedCoords(preferGps: true);
                        await _searchNearby(force: true);
                      },
                icon: const Icon(Icons.my_location_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _queryCtrl,
            onSubmitted: (_) => _searchNearby(force: true),
            decoration: InputDecoration(
              labelText: context.tr(
                'Từ khóa địa điểm (VD: Cà phê, Bida, Phòng gym...)',
                'Place keyword (e.g. Coffee, Gym, Coworking...)',
              ),
              isDense: true,
              prefixIcon: const Icon(Icons.storefront_outlined, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _areaCtrl,
                onSubmitted: (_) => _geocodeManualArea(),
                decoration: InputDecoration(
                  hintText: context.tr(
                    'Đổi khu vực (VD: Đông Hòa, Dĩ An hoặc Quận 1...)',
                    'Change area (e.g. Dong Hoa, Di An or District 1...)',
                  ),
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _loading ? null : _geocodeManualArea,
                icon: const Icon(Icons.search_rounded, size: 16),
                label: Text(
                  context.tr('Tìm kiếm và áp dụng', 'Search & apply'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!(context),
                  style: TextStyle(color: palette.danger, fontSize: 12.5)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _response == null || _response!.places.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.explore_off_outlined,
                                size: 44, color: palette.textSecondary),
                            const SizedBox(height: 8),
                            Text(
                              context.tr(
                                'Chưa tìm thấy địa điểm phù hợp quanh khu vực này.\nThử đổi từ khóa (VD: Quán cà phê, Nhà hàng) hoặc khu vực.',
                                'No matching places found around this area.\nTry another keyword (e.g. Cafe, Restaurant) or area.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: palette.textSecondary, fontSize: 13),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _searchNearby(force: true),
                                  icon: const Icon(Icons.search_rounded,
                                      size: 16),
                                  label: Text(context.tr(
                                      'Tìm mở rộng', 'Broaden search')),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    final q = Uri.encodeComponent(
                                        '${_queryCtrl.text.trim()} ${_areaLabel ?? ''}'
                                            .trim());
                                    _launchExternal(
                                        'https://www.google.com/maps/search/?api=1&query=$q');
                                  },
                                  icon: const Icon(Icons.map_outlined,
                                      size: 16),
                                  label: Text(context.tr(
                                      'Mở Google Maps', 'Open Google Maps')),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 8),
                        itemCount: _response!.places.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final place = _response!.places[i];
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: palette.bgMid.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: place.isFrequentPlace
                                    ? palette.primary.withValues(alpha: 0.6)
                                    : palette.glassBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        place.name,
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    if (place.isFrequentPlace)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: palette.primaryBg,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          context.tr(
                                            'Hay ghé (${place.visitCount})',
                                            'Frequent (${place.visitCount})',
                                          ),
                                          style: TextStyle(
                                            color: palette.primary,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  place.address,
                                  style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 12),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(Icons.directions_walk_rounded,
                                        size: 14, color: palette.textSecondary),
                                    const SizedBox(width: 4),
                                    Text(
                                      context.tr(
                                        '${place.distanceLabel} (~${place.estimatedMinutes} phút)',
                                        '${place.distanceLabel} (~${place.estimatedMinutes} min)',
                                      ),
                                      style: TextStyle(
                                          color: palette.textSecondary,
                                          fontSize: 11.5),
                                    ),
                                    if (place.rating != null) ...[
                                      const SizedBox(width: 12),
                                      Icon(Icons.star_rounded,
                                          size: 14, color: palette.warning),
                                      const SizedBox(width: 2),
                                      Text(
                                        '${place.rating!.toStringAsFixed(1)} (${place.ratingCount ?? 0})',
                                        style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 11.5),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: () => _launchExternal(
                                        place.directionsUrl.isNotEmpty
                                            ? place.directionsUrl
                                            : place.googleMapsUrl,
                                      ),
                                      icon: const Icon(Icons.directions_rounded,
                                          size: 15),
                                      label: Text(
                                        context.tr('Chỉ đường', 'Directions'),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    const Spacer(),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                      ),
                                      onPressed: () => _selectPlace(place),
                                      icon: const Icon(Icons.add_location_alt,
                                          size: 15),
                                      label: Text(
                                        context.tr(
                                            'Chọn địa điểm', 'Select place'),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
