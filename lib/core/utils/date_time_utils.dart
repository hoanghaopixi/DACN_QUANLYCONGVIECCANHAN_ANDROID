import 'package:intl/intl.dart';

import 'lookup_maps.dart';

class DateTimeUtils {
  /// Formats a [DateTime] timezone offset as `+HH:mm` or `-HH:mm`.
  static String formatTimezoneOffset(DateTime dt) {
    final offset = dt.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final totalMinutes = offset.inMinutes.abs();
    final hh = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final mm = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$sign$hh:$mm';
  }

  /// Formats a local [DateTime] as ISO-8601 with local timezone offset.
  static String toLocalIso(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '${formatDateYYYYMMDD(local)}T$hh:$mm:$ss${formatTimezoneOffset(local)}';
  }

  /// Current local time formatted as ISO-8601 with local timezone offset.
  static String formatIsoNowWithOffset() => toLocalIso(DateTime.now());

  /// Ensures an ISO datetime string ends with an offset (`Z` or `±HH:mm`) matching Web `formatOffsetDateTime`.
  static String? formatOffsetDateTime(String? timeStr) {
    if (timeStr == null || timeStr.trim().isEmpty) return null;
    final trimmed = timeStr.trim();
    if (RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(trimmed)) {
      return trimmed;
    }
    return '$trimmed${formatTimezoneOffset(DateTime.now())}';
  }

  static final _englishDisplayDate = DateFormat.yMMMd('en');
  static final _englishDisplayMonth = DateFormat.MMMM('en');
  static final _englishDisplayMonthYear = DateFormat.yMMMM('en');

  static String formatEnglishMonth(DateTime date, {bool includeYear = true}) =>
      (includeYear ? _englishDisplayMonthYear : _englishDisplayMonth)
          .format(date);

  static String formatDisplayDate(DateTime date, {bool isEnglish = false}) =>
      isEnglish ? _englishDisplayDate.format(date) : formatDateDDMMYYYY(date);

  /// Formats an ISO string as a display date in local time.
  static String formatIsoToDisplayDate(String? isoStr, {bool isEnglish = false}) {
    if (isEnglish) {
      final date = isoStr == null || isoStr.trim().isEmpty
          ? DateTime.now()
          : isoStr.contains('T')
              ? parseIsoToLocal(isoStr)
              : DateTime.tryParse(isoStr);
      if (date != null) return formatDisplayDate(date, isEnglish: true);
    }
    if (isoStr == null || isoStr.trim().isEmpty) {
      final now = DateTime.now();
      return formatDateDDMMYYYY(now);
    }
    if (isoStr.contains('T')) {
      final local = parseIsoToLocal(isoStr);
      if (local != null) return formatDateDDMMYYYY(local);
    }
    final datePart =
        isoStr.contains('T') ? isoStr.split('T').first : isoStr.substring(0, isoStr.length.clamp(0, 10));
    if (datePart.contains('-')) {
      final parts = datePart.split('-');
      if (parts.length == 3 && parts[0].length == 4) {
        return '${parts[2]}/${parts[1]}/${parts[0]}';
      }
    }
    return datePart;
  }

  static String formatDateDDMMYYYY(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }

  static String formatDateYYYYMMDD(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  static String extractHHmm(String? isoStr, {String fallback = '08:00'}) {
    if (isoStr == null || isoStr.trim().isEmpty) return fallback;
    if (isoStr.contains('T')) {
      final local = parseIsoToLocal(isoStr);
      if (local != null) {
        return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
      }
      final t = isoStr.split('T')[1];
      if (t.length >= 5) return t.substring(0, 5);
    } else if (isoStr.contains(':')) {
      return isoStr.length >= 5 ? isoStr.substring(0, 5) : isoStr;
    }
    return fallback;
  }

  static DateTime? parseIsoToLocal(String? isoStr) {
    if (isoStr == null || isoStr.trim().isEmpty) return null;
    try {
      return DateTime.parse(isoStr).toLocal();
    } catch (_) {
      return null;
    }
  }

  /// Normalizes `dd/MM/yyyy` + `HH:mm` into `yyyy-MM-ddTHH:mm:00<localOffset>`
  static String? normalizeToIsoDateTime(String dateStr, String timeStr) {
    if (dateStr.trim().isEmpty || timeStr.trim().isEmpty) return null;
    try {
      final trimmedDate = dateStr.trim();
      final trimmedTime = timeStr.trim();
      final formattedTime =
          trimmedTime.length == 5 ? '$trimmedTime:00' : trimmedTime;

      String yyyyMmDd = trimmedDate;
      if (trimmedDate.contains('/')) {
        final parts = trimmedDate.split('/');
        if (parts.length == 3) {
          if (parts[0].length == 4) {
            yyyyMmDd =
                '${parts[0]}-${parts[1].padLeft(2, '0')}-${parts[2].padLeft(2, '0')}';
          } else {
            yyyyMmDd =
                '${parts[2]}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
          }
        }
      }
      final parsedLocal = DateTime.tryParse('${yyyyMmDd}T$formattedTime');
      final offset = formatTimezoneOffset(parsedLocal ?? DateTime.now());
      return '${yyyyMmDd}T$formattedTime$offset';
    } catch (_) {
      return null;
    }
  }

  static int parseTimeToMinutes(String? timeStr) {
    if (timeStr == null || timeStr.trim().isEmpty) return 8 * 60;
    try {
      if (timeStr.contains('T')) {
        final local = parseIsoToLocal(timeStr);
        if (local != null) return local.hour * 60 + local.minute;
      }
      final rawTimePart =
          timeStr.contains('T') ? timeStr.split('T')[1] : timeStr;
      final timePart = rawTimePart.substring(0, rawTimePart.length.clamp(0, 5));
      final parts = timePart.split(':');
      if (parts.length >= 2) {
        final h = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        if (h != null && m != null) return h * 60 + m;
      }
    } catch (_) {}
    return 8 * 60;
  }

  static String formatTimeAgo(String? createdAtStr, {bool isEnglish = false}) {
    if (createdAtStr == null || createdAtStr.trim().isEmpty) {
      return isEnglish ? 'Recently' : 'Gần đây';
    }
    try {
      final dt = DateTime.parse(createdAtStr).toLocal();
      final diff = DateTime.now().difference(dt);
      if (diff.inSeconds < 60) return isEnglish ? 'Just now' : 'Vừa xong';
      if (diff.inMinutes < 60) {
        return isEnglish
            ? '${diff.inMinutes}m ago'
            : '${diff.inMinutes} phút trước';
      }
      if (diff.inHours < 24) {
        return isEnglish
            ? '${diff.inHours}h ago'
            : '${diff.inHours} giờ trước';
      }
      if (diff.inDays < 2) return isEnglish ? 'Yesterday' : 'Hôm qua';
      return isEnglish ? '${diff.inDays}d ago' : '${diff.inDays} ngày trước';
    } catch (_) {
      return isEnglish ? 'Recently' : 'Gần đây';
    }
  }

  static String formatSessionRelativeTime(
    String? isoStr, {
    bool isCurrent = false,
    bool isEnglish = false,
  }) {
    if (isCurrent) return isEnglish ? 'Active now' : 'Đang hoạt động';
    if (isoStr == null || isoStr.trim().isEmpty) {
      return isEnglish ? 'Recently active' : 'Hoạt động gần đây';
    }
    try {
      final dt = DateTime.parse(isoStr).toLocal();
      final diff = DateTime.now().difference(dt);
      if (diff.inSeconds < 60) return isEnglish ? 'Just now' : 'Vừa xong';
      if (diff.inMinutes < 60) {
        return isEnglish
            ? '${diff.inMinutes}m ago'
            : '${diff.inMinutes} phút trước';
      }
      if (diff.inHours < 24) {
        return isEnglish
            ? '${diff.inHours}h ago'
            : '${diff.inHours} giờ trước';
      }
      if (diff.inDays < 7) {
        return isEnglish ? '${diff.inDays}d ago' : '${diff.inDays} ngày trước';
      }
      final dd = dt.day.toString().padLeft(2, '0');
      final mm = dt.month.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      return '$dd/$mm/${dt.year} $hh:$min';
    } catch (_) {
      return isEnglish ? 'Recently active' : 'Hoạt động gần đây';
    }
  }

  static String formatDateTimeDDMMYYYYHHmm(String? isoStr) {
    if (isoStr == null || isoStr.trim().isEmpty) return '';
    try {
      final dt = DateTime.parse(isoStr).toLocal();
      final dd = dt.day.toString().padLeft(2, '0');
      final mm = dt.month.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      return '$dd/$mm/${dt.year} $hh:$min';
    } catch (_) {
      return '';
    }
  }

  static String removeVietnameseDiacritics(String input) {
    return VietnameseSearchIndex.stripDiacritics(input);
  }

  static bool matchesSearch(String? source, String query) {
    return VietnameseSearchIndex.matches(source, query);
  }

  static Set<String> parseWorkDays(String? workDaysStr) {
    if (workDaysStr == null || workDaysStr.trim().isEmpty) {
      return {'T2', 'T3', 'T4', 'T5', 'T6'};
    }
    final upper = workDaysStr.toUpperCase();
    final result = <String>{};
    if (upper.contains('MON') || upper.contains('T2')) result.add('T2');
    if (upper.contains('TUE') || upper.contains('T3')) result.add('T3');
    if (upper.contains('WED') || upper.contains('T4')) result.add('T4');
    if (upper.contains('THU') || upper.contains('T5')) result.add('T5');
    if (upper.contains('FRI') || upper.contains('T6')) result.add('T6');
    if (upper.contains('SAT') || upper.contains('T7')) result.add('T7');
    if (upper.contains('SUN') || upper.contains('CN')) result.add('CN');
    return result.isEmpty ? {'T2', 'T3', 'T4', 'T5', 'T6'} : result;
  }

  static String formatWorkDays(Set<String> selectedDays) {
    const orderMap = {
      'T2': 'MON',
      'T3': 'TUE',
      'T4': 'WED',
      'T5': 'THU',
      'T6': 'FRI',
      'T7': 'SAT',
      'CN': 'SUN',
    };
    const daysOrder = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
    return daysOrder
        .where((d) => selectedDays.contains(d))
        .map((d) => orderMap[d] ?? d)
        .join(',');
  }

  static String weekdayShortVi(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'T2';
      case DateTime.tuesday:
        return 'T3';
      case DateTime.wednesday:
        return 'T4';
      case DateTime.thursday:
        return 'T5';
      case DateTime.friday:
        return 'T6';
      case DateTime.saturday:
        return 'T7';
      default:
        return 'CN';
    }
  }

  static String weekdayShortEn(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'Mon';
      case DateTime.tuesday:
        return 'Tue';
      case DateTime.wednesday:
        return 'Wed';
      case DateTime.thursday:
        return 'Thu';
      case DateTime.friday:
        return 'Fri';
      case DateTime.saturday:
        return 'Sat';
      default:
        return 'Sun';
    }
  }

  static String weekdayShort(DateTime date, {bool isEnglish = false}) =>
      isEnglish ? weekdayShortEn(date) : weekdayShortVi(date);

  static String weekdayFullVi(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'Thứ Hai';
      case DateTime.tuesday:
        return 'Thứ Ba';
      case DateTime.wednesday:
        return 'Thứ Tư';
      case DateTime.thursday:
        return 'Thứ Năm';
      case DateTime.friday:
        return 'Thứ Sáu';
      case DateTime.saturday:
        return 'Thứ Bảy';
      default:
        return 'Chủ Nhật';
    }
  }

  static String weekdayFullEn(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'Monday';
      case DateTime.tuesday:
        return 'Tuesday';
      case DateTime.wednesday:
        return 'Wednesday';
      case DateTime.thursday:
        return 'Thursday';
      case DateTime.friday:
        return 'Friday';
      case DateTime.saturday:
        return 'Saturday';
      default:
        return 'Sunday';
    }
  }
}
