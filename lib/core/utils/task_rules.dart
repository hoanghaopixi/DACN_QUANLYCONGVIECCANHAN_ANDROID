import 'dart:collection';
import 'dart:convert';
import '../../data/models/preference_models.dart';
import '../../data/models/task_models.dart';
import '../../data/models/team_models.dart';
import 'date_time_utils.dart';

/// Kiểm tra mật khẩu theo chuẩn Web + BCrypt Backend (8–50 ký tự, tối đa 72 bytes UTF-8).
String? validateNewPasswordRule(String password) {
  if (password.isEmpty) {
    return 'Vui lòng nhập mật khẩu (tối thiểu 8 ký tự).';
  }
  if (password.length < 8) {
    return 'Mật khẩu mới cần có tối thiểu 8 ký tự.';
  }
  if (password.length > 50) {
    return 'Mật khẩu không được vượt quá 50 ký tự.';
  }
  if (utf8.encode(password).length > 72) {
    return 'Mật khẩu vượt quá giới hạn bảo mật 72 bytes UTF-8. Vui lòng dùng mật khẩu ngắn hơn.';
  }
  return null;
}

/// Kiểm tra họ tên theo chuẩn Web `authValidation.ts`.
String? validateFullNameRule(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) {
    return 'Vui lòng nhập họ và tên.';
  }
  if (trimmed.length < 2) {
    return 'Họ và tên phải có tối thiểu 2 ký tự.';
  }
  if (trimmed.length > 100) {
    return 'Họ và tên không được vượt quá 100 ký tự.';
  }
  return null;
}

/// Kiểm tra định dạng số điện thoại (tùy chọn, tối đa 20 ký tự, đồng bộ Backend & Web).
String? validatePhoneRule(String? phone) {
  final trimmed = (phone ?? '').trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.length > 20) {
    return 'Số điện thoại không được vượt quá 20 ký tự.';
  }
  if (!RegExp(r'^[0-9+() .-]*$').hasMatch(trimmed)) {
    return 'Số điện thoại chỉ được chứa chữ số, dấu + và khoảng trắng.';
  }
  return null;
}

/// Kiểm tra tiêu đề công việc / sự kiện (1–255 ký tự).
String? validateTaskTitleRule(String title, {bool isEnglish = false}) {
  final trimmed = title.trim();
  if (trimmed.isEmpty) {
    return isEnglish
        ? 'Enter a task title before saving.'
        : 'Vui lòng nhập tiêu đề công việc trước khi lưu.';
  }
  if (trimmed.length > 255) {
    return isEnglish
        ? 'The task title cannot exceed 255 characters.'
        : 'Tiêu đề công việc không được vượt quá 255 ký tự.';
  }
  return null;
}

/// Kiểm tra tên Không gian làm việc / Danh mục (1–100 ký tự).
String? validateCategoryOrWorkspaceNameRule(
  String name, {
  String label = 'Tên',
}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) {
    return '$label không được để trống.';
  }
  if (trimmed.length > 100) {
    return '$label không được vượt quá 100 ký tự.';
  }
  return null;
}

class EisenhowerResult {
  final String quadrant; // DO_FIRST, SCHEDULE, DELEGATE, DONT_DO
  final bool isUrgent;
  final bool isImportant;
  final String reason;

  const EisenhowerResult({
    required this.quadrant,
    required this.isUrgent,
    required this.isImportant,
    required this.reason,
  });
}

class WorkHoursValidationResult {
  final bool isOutsideWorkHours;
  final String reason;
  final String? reasonEn;

  const WorkHoursValidationResult({
    required this.isOutsideWorkHours,
    this.reason = '',
    this.reasonEn,
  });

  String displayReason({required bool isEnglish}) =>
      isEnglish ? reasonEn ?? reason : reason;
}

class TimezoneOption {
  final String iana;
  final String label;
  final String labelEn;
  final String offset;

  const TimezoneOption(
    this.iana,
    this.label, [
    String? labelEn,
    this.offset = '',
  ]) : labelEn = labelEn ?? label;

  String displayLabel(bool isEnglish) => isEnglish ? labelEn : label;
}

/// Danh sách múi giờ toàn cầu đầy đủ từ UTC-12:00 đến UTC+14:00
/// (bao gồm cả các múi giờ lệch 30 phút và 45 phút theo chuẩn IANA).
const List<TimezoneOption> kTimezoneOptions = [
  TimezoneOption('Etc/GMT+12', '(GMT-12:00) Đảo Baker, Howland', '(GMT-12:00) Baker Island, Howland', 'GMT-12:00'),
  TimezoneOption('Pacific/Pago_Pago', '(GMT-11:00) Samoa, Pago Pago, Midway', '(GMT-11:00) Samoa, Pago Pago, Midway', 'GMT-11:00'),
  TimezoneOption('Pacific/Honolulu', '(GMT-10:00) Hawaii (Honolulu)', '(GMT-10:00) Hawaii (Honolulu)', 'GMT-10:00'),
  TimezoneOption('Pacific/Marquesas', '(GMT-09:30) Quần đảo Marquesas', '(GMT-09:30) Marquesas Islands', 'GMT-09:30'),
  TimezoneOption('America/Anchorage', '(GMT-09:00) Alaska (Anchorage)', '(GMT-09:00) Alaska (Anchorage)', 'GMT-09:00'),
  TimezoneOption('America/Los_Angeles', '(GMT-08:00) Los Angeles, San Francisco, Vancouver', '(GMT-08:00) Pacific Time · Los Angeles, Vancouver', 'GMT-08:00'),
  TimezoneOption('America/Denver', '(GMT-07:00) Denver, Phoenix, Calgary', '(GMT-07:00) Mountain Time · Denver, Phoenix', 'GMT-07:00'),
  TimezoneOption('America/Chicago', '(GMT-06:00) Chicago, Dallas, Mexico City', '(GMT-06:00) Central Time · Chicago, Mexico City', 'GMT-06:00'),
  TimezoneOption('America/New_York', '(GMT-05:00) New York, Toronto, Washington D.C.', '(GMT-05:00) Eastern Time · New York, Toronto', 'GMT-05:00'),
  TimezoneOption('America/Bogota', '(GMT-05:00) Bogotá, Lima, Quito', '(GMT-05:00) Bogotá, Lima, Quito', 'GMT-05:00'),
  TimezoneOption('America/Caracas', '(GMT-04:00) Caracas, La Paz', '(GMT-04:00) Caracas, La Paz', 'GMT-04:00'),
  TimezoneOption('America/Halifax', '(GMT-04:00) Halifax, Santiago, Santo Domingo', '(GMT-04:00) Atlantic Time · Halifax, Santiago', 'GMT-04:00'),
  TimezoneOption('America/St_Johns', '(GMT-03:30) Newfoundland (St. John\'s)', '(GMT-03:30) Newfoundland (St. John\'s)', 'GMT-03:30'),
  TimezoneOption('America/Sao_Paulo', '(GMT-03:00) São Paulo, Rio de Janeiro', '(GMT-03:00) São Paulo, Rio de Janeiro', 'GMT-03:00'),
  TimezoneOption('America/Argentina/Buenos_Aires', '(GMT-03:00) Buenos Aires, Montevideo', '(GMT-03:00) Buenos Aires, Montevideo', 'GMT-03:00'),
  TimezoneOption('America/Noronha', '(GMT-02:00) Fernando de Noronha, Nam Georgia', '(GMT-02:00) Fernando de Noronha, South Georgia', 'GMT-02:00'),
  TimezoneOption('Atlantic/Azores', '(GMT-01:00) Azores, Cape Verde', '(GMT-01:00) Azores, Cape Verde', 'GMT-01:00'),
  TimezoneOption('UTC', '(GMT+00:00) UTC · Giờ phối hợp quốc tế', '(GMT+00:00) UTC · Coordinated Universal Time', 'GMT+00:00'),
  TimezoneOption('Europe/London', '(GMT+00:00) London, Dublin, Lisbon', '(GMT+00:00) London, Dublin, Lisbon', 'GMT+00:00'),
  TimezoneOption('Africa/Casablanca', '(GMT+00:00) Casablanca, Accra, Reykjavik', '(GMT+00:00) Casablanca, Accra, Reykjavik', 'GMT+00:00'),
  TimezoneOption('Europe/Paris', '(GMT+01:00) Paris, Berlin, Rome, Madrid', '(GMT+01:00) Central Europe · Paris, Berlin, Rome', 'GMT+01:00'),
  TimezoneOption('Europe/Zurich', '(GMT+01:00) Zurich, Amsterdam, Brussels, Warsaw', '(GMT+01:00) Zurich, Amsterdam, Brussels, Warsaw', 'GMT+01:00'),
  TimezoneOption('Africa/Lagos', '(GMT+01:00) Lagos, Algiers, Tunis', '(GMT+01:00) West Africa · Lagos, Algiers', 'GMT+01:00'),
  TimezoneOption('Europe/Athens', '(GMT+02:00) Athens, Bucharest, Helsinki, Kyiv', '(GMT+02:00) Eastern Europe · Athens, Helsinki, Kyiv', 'GMT+02:00'),
  TimezoneOption('Africa/Cairo', '(GMT+02:00) Cairo, Jerusalem, Beirut', '(GMT+02:00) Cairo, Jerusalem, Beirut', 'GMT+02:00'),
  TimezoneOption('Africa/Johannesburg', '(GMT+02:00) Johannesburg, Cape Town', '(GMT+02:00) South Africa · Johannesburg', 'GMT+02:00'),
  TimezoneOption('Europe/Moscow', '(GMT+03:00) Moscow, Istanbul, Minsk', '(GMT+03:00) Moscow, Istanbul, Minsk', 'GMT+03:00'),
  TimezoneOption('Asia/Riyadh', '(GMT+03:00) Riyadh, Doha, Kuwait, Baghdad', '(GMT+03:00) Arabia · Riyadh, Doha, Kuwait', 'GMT+03:00'),
  TimezoneOption('Africa/Nairobi', '(GMT+03:00) Nairobi, Addis Ababa', '(GMT+03:00) East Africa · Nairobi, Addis Ababa', 'GMT+03:00'),
  TimezoneOption('Asia/Tehran', '(GMT+03:30) Tehran (Iran)', '(GMT+03:30) Tehran (Iran)', 'GMT+03:30'),
  TimezoneOption('Asia/Dubai', '(GMT+04:00) Dubai, Abu Dhabi, Muscat, Baku', '(GMT+04:00) Gulf · Dubai, Abu Dhabi, Baku', 'GMT+04:00'),
  TimezoneOption('Asia/Kabul', '(GMT+04:30) Kabul (Afghanistan)', '(GMT+04:30) Kabul (Afghanistan)', 'GMT+04:30'),
  TimezoneOption('Asia/Karachi', '(GMT+05:00) Karachi, Islamabad, Tashkent', '(GMT+05:00) Pakistan · Karachi, Tashkent', 'GMT+05:00'),
  TimezoneOption('Asia/Kolkata', '(GMT+05:30) Ấn Độ · New Delhi, Mumbai, Colombo', '(GMT+05:30) India · New Delhi, Mumbai, Colombo', 'GMT+05:30'),
  TimezoneOption('Asia/Kathmandu', '(GMT+05:45) Kathmandu (Nepal)', '(GMT+05:45) Kathmandu (Nepal)', 'GMT+05:45'),
  TimezoneOption('Asia/Dhaka', '(GMT+06:00) Dhaka, Almaty, Bishkek', '(GMT+06:00) Dhaka, Almaty, Bishkek', 'GMT+06:00'),
  TimezoneOption('Asia/Yangon', '(GMT+06:30) Yangon (Myanmar), Cocos', '(GMT+06:30) Yangon (Myanmar), Cocos', 'GMT+06:30'),
  TimezoneOption('Asia/Ho_Chi_Minh', '(GMT+07:00) Hồ Chí Minh, Hà Nội (Việt Nam)', '(GMT+07:00) Ho Chi Minh City, Hanoi (Vietnam)', 'GMT+07:00'),
  TimezoneOption('Asia/Bangkok', '(GMT+07:00) Bangkok, Phnom Penh, Vientiane', '(GMT+07:00) Bangkok, Phnom Penh, Vientiane', 'GMT+07:00'),
  TimezoneOption('Asia/Jakarta', '(GMT+07:00) Jakarta, Surabaya (Indonesia)', '(GMT+07:00) Jakarta, Surabaya (Indonesia)', 'GMT+07:00'),
  TimezoneOption('Asia/Singapore', '(GMT+08:00) Singapore, Kuala Lumpur, Manila', '(GMT+08:00) Singapore, Kuala Lumpur, Manila', 'GMT+08:00'),
  TimezoneOption('Asia/Shanghai', '(GMT+08:00) Bắc Kinh, Thượng Hải, Đài Bắc, Hồng Kông', '(GMT+08:00) Beijing, Shanghai, Taipei, Hong Kong', 'GMT+08:00'),
  TimezoneOption('Australia/Perth', '(GMT+08:00) Perth (Tây Úc)', '(GMT+08:00) Perth (Western Australia)', 'GMT+08:00'),
  TimezoneOption('Australia/Eucla', '(GMT+08:45) Eucla (Úc)', '(GMT+08:45) Eucla (Australia)', 'GMT+08:45'),
  TimezoneOption('Asia/Tokyo', '(GMT+09:00) Tokyo, Osaka (Nhật Bản)', '(GMT+09:00) Tokyo, Osaka (Japan)', 'GMT+09:00'),
  TimezoneOption('Asia/Seoul', '(GMT+09:00) Seoul, Busan (Hàn Quốc)', '(GMT+09:00) Seoul, Busan (South Korea)', 'GMT+09:00'),
  TimezoneOption('Australia/Adelaide', '(GMT+09:30) Adelaide, Darwin (Úc)', '(GMT+09:30) Adelaide, Darwin (Australia)', 'GMT+09:30'),
  TimezoneOption('Australia/Sydney', '(GMT+10:00) Sydney, Melbourne, Brisbane', '(GMT+10:00) Sydney, Melbourne, Brisbane', 'GMT+10:00'),
  TimezoneOption('Pacific/Guam', '(GMT+10:00) Guam, Port Moresby', '(GMT+10:00) Guam, Port Moresby', 'GMT+10:00'),
  TimezoneOption('Australia/Lord_Howe', '(GMT+10:30) Đảo Lord Howe', '(GMT+10:30) Lord Howe Island', 'GMT+10:30'),
  TimezoneOption('Pacific/Noumea', '(GMT+11:00) Noumea, Quần đảo Solomon, Magadan', '(GMT+11:00) Noumea, Solomon Islands, Magadan', 'GMT+11:00'),
  TimezoneOption('Pacific/Auckland', '(GMT+12:00) Auckland, Wellington (New Zealand)', '(GMT+12:00) Auckland, Wellington (New Zealand)', 'GMT+12:00'),
  TimezoneOption('Pacific/Fiji', '(GMT+12:00) Fiji, Kamchatka', '(GMT+12:00) Fiji, Kamchatka', 'GMT+12:00'),
  TimezoneOption('Pacific/Chatham', '(GMT+12:45) Quần đảo Chatham', '(GMT+12:45) Chatham Islands', 'GMT+12:45'),
  TimezoneOption('Pacific/Tongatapu', '(GMT+13:00) Tonga, Apia (Samoa)', '(GMT+13:00) Tonga, Apia (Samoa)', 'GMT+13:00'),
  TimezoneOption('Pacific/Kiritimati', '(GMT+14:00) Kiritimati (Line Islands)', '(GMT+14:00) Kiritimati (Line Islands)', 'GMT+14:00'),
];

final HashMap<String, TimezoneOption> _timezoneByIana = HashMap<String, TimezoneOption>.fromEntries(
  kTimezoneOptions.map((opt) => MapEntry(opt.iana, opt)),
);

final HashMap<String, String> _timezoneLookupByLowerKey = _buildTimezoneLookupMap();

HashMap<String, String> _buildTimezoneLookupMap() {
  final map = HashMap<String, String>();
  for (final opt in kTimezoneOptions) {
    map[opt.iana.toLowerCase()] = opt.iana;
    map[opt.label.toLowerCase()] = opt.iana;
    map[opt.labelEn.toLowerCase()] = opt.iana;
  }
  return map;
}

final TimezoneOption _defaultVietnamTimezone =
    _timezoneByIana['Asia/Ho_Chi_Minh'] ?? kTimezoneOptions.first;

TimezoneOption findTimezoneOption(String? raw) {
  final iana = normalizeTimezoneIana(raw);
  return _timezoneByIana[iana] ?? _defaultVietnamTimezone;
}

String normalizeTimezoneIana(String? raw) {
  if (raw == null || raw.trim().isEmpty) return 'Asia/Ho_Chi_Minh';
  final lower = raw.trim().toLowerCase();
  final exactMatch = _timezoneLookupByLowerKey[lower];
  if (exactMatch != null) return exactMatch;
  const aliases = <String, String>{
    'asia/saigon': 'Asia/Ho_Chi_Minh',
    'ho_chi_minh': 'Asia/Ho_Chi_Minh',
    'hồ chí minh': 'Asia/Ho_Chi_Minh',
    'ha_noi': 'Asia/Ho_Chi_Minh',
    'hanoi': 'Asia/Ho_Chi_Minh',
    'bangkok': 'Asia/Bangkok',
    'jakarta': 'Asia/Jakarta',
    'singapore': 'Asia/Singapore',
    'kuala_lumpur': 'Asia/Singapore',
    'manila': 'Asia/Singapore',
    'hong_kong': 'Asia/Shanghai',
    'taipei': 'Asia/Shanghai',
    'shanghai': 'Asia/Shanghai',
    'beijing': 'Asia/Shanghai',
    'tokyo': 'Asia/Tokyo',
    'seoul': 'Asia/Seoul',
    'kolkata': 'Asia/Kolkata',
    'calcutta': 'Asia/Kolkata',
    'dubai': 'Asia/Dubai',
    'riyadh': 'Asia/Riyadh',
    'istanbul': 'Europe/Moscow',
    'moscow': 'Europe/Moscow',
    'london': 'Europe/London',
    'paris': 'Europe/Paris',
    'berlin': 'Europe/Paris',
    'rome': 'Europe/Paris',
    'madrid': 'Europe/Paris',
    'amsterdam': 'Europe/Zurich',
    'new_york': 'America/New_York',
    'new york': 'America/New_York',
    'toronto': 'America/New_York',
    'chicago': 'America/Chicago',
    'denver': 'America/Denver',
    'los_angeles': 'America/Los_Angeles',
    'los angeles': 'America/Los_Angeles',
    'sao_paulo': 'America/Sao_Paulo',
    'sydney': 'Australia/Sydney',
    'melbourne': 'Australia/Sydney',
    'auckland': 'Pacific/Auckland',
    'honolulu': 'Pacific/Honolulu',
    'utc': 'UTC',
    'gmt': 'UTC',
  };
  for (final entry in aliases.entries) {
    if (lower.contains(entry.key)) return entry.value;
  }
  return 'Asia/Ho_Chi_Minh';
}

const List<String> _strongUrgentRawKeywords = ['gấp', 'nộp', 'thi'];
const List<String> _strongUrgentAsciiKeywords = [
  'khan cap',
  'can gap',
  'lam gap',
  'rat gap',
  'asap',
  'urgent',
  'deadline',
  'han chot',
  'bao ve',
  'di thi',
  'ky thi',
  'bai thi',
  'on thi',
  'kiem tra',
  'fix bug',
  'sua loi',
  'su co',
  'dong hoc phi',
  'hop khan',
  'ngay bay gio',
  'immediately',
  'overdue',
  'due today',
];

const List<String> _errandUrgentAsciiKeywords = [
  'gui mail',
  'send email',
  'reply',
  'tra loi',
  'nhan hang',
  'giao hang',
  'ship',
  'shipper',
  'photo',
  'in an',
  'dat ban',
  'dat ve',
  'mua do',
  'chuyen khoan',
  'lien he',
  'goi dien',
  'thanh toan',
  'dong tien',
  'lam giay to',
  'cong chung',
  'di cho',
  'sieu thi',
];

const List<String> _importantRawKeywords = ['học', 'nộp', 'thi'];
const List<String> _importantAsciiKeywords = [
  'do an',
  'luan van',
  'bao cao',
  'on thi',
  'ky thi',
  'bai thi',
  'di thi',
  'kiem tra',
  'hop nhom',
  'khach hang',
  'du an',
  'lap trinh',
  'code',
  'thiet ke',
  'thuyet trinh',
  'phong van',
  'interview',
  'kham benh',
  'tap gym',
  'chay bo',
  'hoc tap',
  'hoc bai',
  'tu hoc',
  'tieng anh',
  'ielts',
  'toeic',
  'ke hoach',
  'muc tieu',
  'tai chinh',
  'hop dong',
  'doc sach',
  'nghien cuu',
  'bai tap',
  'suc khoe',
  'dong hoc phi',
  'bao ve',
  'fix bug',
  'su co',
  'project',
  'report',
  'thesis',
  'study',
  'health',
  'workout',
  'meeting',
];

const List<String> _lowImportanceRawKeywords = ['lướt'];
const List<String> _lowImportanceAsciiKeywords = [
  'xem phim',
  'choi game',
  'game',
  'luot web',
  'luot tiktok',
  'luot facebook',
  'bida',
  'bi da',
  'tra sua',
  'ca phe',
  'cafe',
  'nhau',
  'di choi',
  'mua sam',
  'shopping',
  'tiktok',
  'youtube',
  'netflix',
  'ngu nuong',
  'giai tri',
  'dao pho',
  'an vat',
  'movie',
  'chill',
  'hangout',
];

String _normalizeRawPadded(String raw) {
  final cleaned = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return ' $cleaned ';
}

String _normalizePadded(String raw) {
  final stripped = DateTimeUtils.removeVietnameseDiacritics(raw)
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return ' $stripped ';
}

bool _hasKeyword(String padded, List<String> keywords) {
  if (padded.length <= 2) return false;
  return keywords.any((kw) => padded.contains(' $kw '));
}

String normalizeCategoryType(String? raw) {
  if (raw == null || raw.trim().isEmpty) return 'WORK';
  final norm = _normalizePadded(raw);
  if (norm.contains('study') || norm.contains('hoc')) return 'STUDY';
  if (norm.contains('health') || norm.contains('suc khoe')) return 'HEALTH';
  if (norm.contains('entertainment') || norm.contains('giai tri')) {
    return 'ENTERTAINMENT';
  }
  return 'WORK';
}

EisenhowerResult classifyEisenhower({
  required String title,
  String? note,
  String? categoryType,
  String priority = 'MEDIUM',
  DateTime? date,
  String startHHmm = '09:00',
  bool isRecurring = false,
  bool isEnglish = false,
  DateTime? now,
}) {
  final combined = '$title ${note ?? ''}';
  final rawText = _normalizeRawPadded(combined);
  final asciiText = _normalizePadded(combined);
  final prio = priority.toUpperCase();
  final cat = normalizeCategoryType(categoryType);
  final refNow = now ?? DateTime.now();

  final hasStrongUrgent =
      _hasKeyword(rawText, _strongUrgentRawKeywords) ||
      _hasKeyword(asciiText, _strongUrgentAsciiKeywords);
  final hasErrandUrgent = _hasKeyword(asciiText, _errandUrgentAsciiKeywords);
  final hasImportant =
      _hasKeyword(rawText, _importantRawKeywords) ||
      _hasKeyword(asciiText, _importantAsciiKeywords);
  final hasLowImportance =
      _hasKeyword(rawText, _lowImportanceRawKeywords) ||
      _hasKeyword(asciiText, _lowImportanceAsciiKeywords);

  final isLeisure =
      (cat == 'ENTERTAINMENT' || hasLowImportance) &&
      !hasStrongUrgent &&
      !hasImportant &&
      prio != 'URGENT' &&
      prio != 'HIGH';

  var urgencyScore = 0;
  if (prio == 'URGENT') {
    urgencyScore += 6;
  } else if (prio == 'HIGH') {
    urgencyScore += 2;
  } else if (prio == 'LOW') {
    urgencyScore -= 1;
  }

  if (date != null && !isLeisure) {
    final parts = startHHmm.split(':');
    final hh = int.tryParse(parts[0]) ?? 9;
    final mm = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final target = DateTime(date.year, date.month, date.day, hh, mm);
    final minutesUntil = target.difference(refNow).inMinutes;
    if (minutesUntil >= -7 * 24 * 60 && minutesUntil <= 6 * 60) {
      urgencyScore += 3;
    } else if (minutesUntil > 6 * 60 && minutesUntil <= 24 * 60) {
      urgencyScore += 2;
    } else if (minutesUntil > 24 * 60 && minutesUntil <= 48 * 60) {
      urgencyScore += 1;
    }
  }

  if (hasStrongUrgent) {
    urgencyScore += 5;
  } else if (hasErrandUrgent) {
    urgencyScore += 3;
  }

  var importanceScore = 0;
  if (prio == 'URGENT' || prio == 'HIGH') {
    importanceScore += 5;
  } else if (prio == 'MEDIUM') {
    importanceScore += 3;
  }

  if (cat == 'WORK' || cat == 'STUDY' || cat == 'HEALTH') {
    importanceScore += 2;
  } else if (cat == 'ENTERTAINMENT') {
    importanceScore -= 3;
  } else {
    importanceScore += 1;
  }

  if (isRecurring) importanceScore += 2;
  if (hasImportant) importanceScore += 3;
  if (hasLowImportance) importanceScore -= 4;
  if (hasErrandUrgent &&
      !hasImportant &&
      prio != 'URGENT' &&
      prio != 'HIGH') {
    importanceScore -= 3;
  }

  final isUrgent = urgencyScore >= 5;
  final isImportant = importanceScore >= 5;

  if (isUrgent && isImportant) {
    return EisenhowerResult(
      quadrant: 'DO_FIRST',
      isUrgent: isUrgent,
      isImportant: isImportant,
      reason: isEnglish ? 'Q1 · Important & urgent' : 'Q1 · Quan trọng & gấp',
    );
  }
  if (isImportant) {
    return EisenhowerResult(
      quadrant: 'SCHEDULE',
      isUrgent: isUrgent,
      isImportant: isImportant,
      reason: isEnglish
          ? 'Q2 · Important; schedule it'
          : 'Q2 · Quan trọng, nên lên lịch',
    );
  }
  if (isUrgent) {
    return EisenhowerResult(
      quadrant: 'DELEGATE',
      isUrgent: isUrgent,
      isImportant: isImportant,
      reason: isEnglish
          ? 'Q3 · Urgent, less important'
          : 'Q3 · Gấp, ít quan trọng',
    );
  }
  return EisenhowerResult(
    quadrant: 'DONT_DO',
    isUrgent: isUrgent,
    isImportant: isImportant,
    reason: isEnglish
        ? 'Q4 · Not urgent, less important'
        : 'Q4 · Không gấp, ít quan trọng',
  );
}

String? detectHabitRecurrence(String title, [String? note]) {
  final padded = _normalizePadded('$title ${note ?? ''}');
  if (padded.length <= 2) return null;
  const weekdays = [
    'ngay lam viec',
    'trong tuan',
    'tu thu 2 den thu 6',
    'thu 2 den thu 6',
    't2 t6',
    'weekdays',
    'every weekday',
  ];
  if (weekdays.any((p) => padded.contains(' $p '))) return 'WEEKDAYS';
  const weekly = ['moi tuan', 'hang tuan', 'every week', 'weekly'];
  if (weekly.any((p) => padded.contains(' $p '))) return 'WEEKLY';
  const monthly = ['moi thang', 'hang thang', 'every month', 'monthly'];
  if (monthly.any((p) => padded.contains(' $p '))) return 'MONTHLY';
  const daily = [
    'moi ngay',
    'hang ngay',
    'ngay nao cung',
    'every day',
    'everyday',
    'daily',
  ];
  if (daily.any((p) => padded.contains(' $p '))) return 'DAILY';
  return null;
}

WorkHoursValidationResult checkWorkHoursConstraint({
  required UserPreferenceModel preferences,
  required DateTime date,
  required String startHHmm,
  required String endHHmm,
  String? categoryType,
}) {
  final workStartMin =
      DateTimeUtils.parseTimeToMinutes(preferences.workStartTime);
  final workEndMin = DateTimeUtils.parseTimeToMinutes(preferences.workEndTime);
  final lunchStartMin =
      DateTimeUtils.parseTimeToMinutes(preferences.lunchBreakStart);
  final lunchEndMin =
      DateTimeUtils.parseTimeToMinutes(preferences.lunchBreakEnd);

  final taskStartMin = DateTimeUtils.parseTimeToMinutes(startHHmm);
  final taskEndMin = DateTimeUtils.parseTimeToMinutes(endHHmm);

  final cat = normalizeCategoryType(categoryType);
  final isPersonalOrLeisure = cat == 'HEALTH' || cat == 'ENTERTAINMENT';

  final workDayCodes = preferences.workDays
      .toUpperCase()
      .split(',')
      .map((s) => s.trim())
      .toSet();
  const weekdayCodes = {
    DateTime.monday: 'MON',
    DateTime.tuesday: 'TUE',
    DateTime.wednesday: 'WED',
    DateTime.thursday: 'THU',
    DateTime.friday: 'FRI',
    DateTime.saturday: 'SAT',
    DateTime.sunday: 'SUN',
  };
  final dayCode = weekdayCodes[date.weekday] ?? 'MON';
  final isWeekend =
      date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;
  final isWorkingDay = workDayCodes.contains(dayCode);

  if (isPersonalOrLeisure) {
    if (taskStartMin < 300) {
      return const WorkHoursValidationResult(
        isOutsideWorkHours: true,
        reason: 'Lịch trình diễn ra vào sáng rất sớm (trước 05:00 sáng).',
        reasonEn:
            'This event starts very early (before 05:00).',
      );
    }
    if (taskEndMin > 1350) {
      return const WorkHoursValidationResult(
        isOutsideWorkHours: true,
        reason:
            'Lịch trình diễn ra khá muộn vào ban đêm (sau 22:30). Bạn nhớ dành thời gian ngủ đủ giấc nhé.',
        reasonEn:
            'This event ends late (after 22:30). Remember to leave enough time for sleep.',
      );
    }
    if (taskStartMin < lunchEndMin &&
        taskEndMin > lunchStartMin &&
        cat == 'HEALTH') {
      return WorkHoursValidationResult(
        isOutsideWorkHours: true,
        reason:
            'Thời gian vận động rơi vào giờ nghỉ trưa (${preferences.lunchBreakStart} – ${preferences.lunchBreakEnd}).',
        reasonEn:
            'This activity overlaps your lunch break (${preferences.lunchBreakStart} – ${preferences.lunchBreakEnd}).',
      );
    }
    return const WorkHoursValidationResult(isOutsideWorkHours: false);
  }

  if (taskEndMin > workEndMin) {
    return WorkHoursValidationResult(
      isOutsideWorkHours: true,
      reason:
          'Công việc kết thúc lúc $endHHmm, sau khung giờ làm việc thông thường (${preferences.workEndTime}).',
      reasonEn:
          'This task ends at $endHHmm, after your usual work hours (${preferences.workEndTime}).',
    );
  }
  if (taskStartMin < workStartMin) {
    return WorkHoursValidationResult(
      isOutsideWorkHours: true,
      reason:
          'Công việc bắt đầu lúc $startHHmm, sớm hơn giờ làm việc thông thường (${preferences.workStartTime}).',
      reasonEn:
          'This task starts at $startHHmm, before your usual work hours (${preferences.workStartTime}).',
    );
  }
  if (taskStartMin < lunchEndMin && taskEndMin > lunchStartMin) {
    return WorkHoursValidationResult(
      isOutsideWorkHours: true,
      reason:
          'Công việc rơi vào khung giờ nghỉ trưa (${preferences.lunchBreakStart} – ${preferences.lunchBreakEnd}).',
      reasonEn:
          'This task overlaps your lunch break (${preferences.lunchBreakStart} – ${preferences.lunchBreakEnd}).',
    );
  }
  if (!isWorkingDay && isWeekend && cat == 'WORK') {
    return const WorkHoursValidationResult(
      isOutsideWorkHours: true,
      reason:
          'Hôm nay là ngày nghỉ cuối tuần. Bạn có muốn xếp thêm việc làm không?',
      reasonEn:
          'This task falls on a weekend day outside your working days. Do you want to schedule it?',
    );
  }
  return const WorkHoursValidationResult(isOutsideWorkHours: false);
}

Set<int> detectTeamScheduleOverlaps(List<TeamIssueItem> issues) {
  final conflicted = <int>{};
  final scheduled = <_IssueInterval>[];

  for (final item in issues) {
    if (item.startTime == null || item.startTime!.isEmpty) continue;
    final start = DateTimeUtils.parseIsoToLocal(item.startTime);
    if (start == null) continue;
    final end = DateTimeUtils.parseIsoToLocal(item.endTime) ??
        start.add(const Duration(hours: 1));
    scheduled.add(_IssueInterval(
      id: item.id,
      startMs: start.millisecondsSinceEpoch,
      endMs: end.millisecondsSinceEpoch,
    ));
  }

  for (var i = 0; i < scheduled.length; i++) {
    for (var j = i + 1; j < scheduled.length; j++) {
      final a = scheduled[i];
      final b = scheduled[j];
      if (a.startMs < b.endMs && b.startMs < a.endMs) {
        conflicted.add(a.id);
        conflicted.add(b.id);
      }
    }
  }
  return conflicted;
}

class _IssueInterval {
  final int id;
  final int startMs;
  final int endMs;
  _IssueInterval({required this.id, required this.startMs, required this.endMs});
}

/// Sắp xếp công việc theo chuẩn:
/// 1. Nhóm chưa hoàn thành hiển thị trước nhóm đã hoàn thành.
/// 2. Trong từng nhóm, sắp xếp theo mốc thời gian (A->Z tăng dần hoặc Z->A giảm dần).
/// 3. Nếu trùng thời gian hoặc chưa gắn lịch, phân thứ tự theo id tương ứng.
int compareTasksByTime(TaskModel a, TaskModel b, {bool descending = true}) {
  final aDone = a.status == 'COMPLETED';
  final bDone = b.status == 'COMPLETED';
  if (aDone != bDone) return aDone ? 1 : -1;

  final aDt = DateTimeUtils.parseIsoToLocal(a.startTime) ??
      DateTimeUtils.parseIsoToLocal(a.endTime);
  final bDt = DateTimeUtils.parseIsoToLocal(b.startTime) ??
      DateTimeUtils.parseIsoToLocal(b.endTime);

  if (aDt != null && bDt != null) {
    final cmp = descending ? bDt.compareTo(aDt) : aDt.compareTo(bDt);
    if (cmp != 0) return cmp;
  } else if (aDt != null || bDt != null) {
    return aDt != null ? -1 : 1;
  }

  return descending
      ? (b.id ?? 0).compareTo(a.id ?? 0)
      : (a.id ?? 0).compareTo(b.id ?? 0);
}

int compareTasksNewestFirst(TaskModel a, TaskModel b) =>
    compareTasksByTime(a, b, descending: true);

const List<String> _locationActionKeywords = [
  // Đi đâu / di chuyển / ghé địa điểm
  'di cho',
  'di sieu thi',
  'di mua',
  'di sam',
  'di kham',
  'di nha khoa',
  'di benh vien',
  'di cafe',
  'di ca phe',
  'di uong',
  'di tra sua',
  'di xem phim',
  'di choi',
  'di du lich',
  'di cong tac',
  'di cat toc',
  'di lam toc',
  'di spa',
  'di sua',
  'di rua xe',
  'di do xang',
  'di ngan hang',
  'di buu dien',
  'di tiec',
  'di sinh nhat',
  'di dam cuoi',
  'di nhau',
  'di hop',
  'di gap',
  'di hen',
  'di don',
  'di dua',
  'di giao',
  'di nhan',
  'di lay',
  'di gui',
  'di nop',
  'di phong van',
  'di san bay',
  'di ben xe',
  'di nha ga',
  'di trung tam',
  'di nha sach',
  'di hieu thuoc',
  'di nha thuoc',
  'di tiem',
  'di cua hang',
  'di quan',
  'di nha hang',
  'di bar',
  'di bida',
  'di karaoke',
  'di boi',
  'di gym',
  'di den',
  'di toi',
  'di ra',
  'di sang',
  'di qua',
  'di ve que',
  'den ',
  'toi ',
  'ghe ',
  // Mua sắm / giao nhận / hẹn gặp
  'mua',
  'mua sam',
  'di mua',
  'shopping',
  'sieu thi',
  'bach hoa',
  'cua hang',
  'nha thuoc',
  'hieu thuoc',
  'nha sach',
  'giao hang',
  'nhan hang',
  'lay hang',
  'gui hang',
  'don em',
  'don con',
  'don ban',
  'don khach',
  'dua con',
  'dua em',
  'dua ban',
  'dua don',
  'gap khach',
  'gap ban',
  'gap doi tac',
  'hen gap',
  'phong van',
  'kham benh',
  'kham rang',
  'tai kham',
  'benh vien',
  'phong kham',
  'nha khoa',
  'san bay',
  'ben xe',
  'nha ga',
  'ngan hang',
  'buu dien',
  'nha hang',
  'quan an',
  'quan cafe',
  'quan ca phe',
  'rap chieu',
  'xem phim',
  'du lich',
  'cong tac',
  'cat toc',
  'sua xe',
  'rua xe',
  'do xang',
  'go to',
  'buy',
  'shop',
  'shopping',
  'visit',
  'pick up',
  'drop off',
  'deliver',
  'airport',
  'hospital',
  'clinic',
  'mall',
  'store',
  'market',
  'supermarket',
  'restaurant',
];

const List<String> _nonLocationPersonalDiPhrases = [
  'di ngu',
  'di tam',
  'di ve sinh',
  'di bo',
  'di dao',
  'di hoc bai',
];

/// Chỉ hiển thị trường Địa điểm trong form công việc khi người dùng nhập hành động
/// liên quan đến đi đâu, mua sắm, giao nhận, gặp gỡ tại địa điểm — hoặc khi công việc đã có sẵn địa điểm.
/// Các hoạt động cá nhân thông thường (ăn uống, học, chạy bộ, đọc sách, làm việc...) sẽ ẩn trường Địa điểm cho form gọn gàng.
bool shouldShowTaskLocationField(
  String title, {
  String? note,
  String? existingLocation,
}) {
  if ((existingLocation ?? '').trim().isNotEmpty) return true;
  final padded = _normalizePadded('$title ${note ?? ''}');
  if (padded.length <= 2) return false;

  // Khớp trực tiếp với các hành động đi đâu / mua sắm / giao nhận / địa điểm cụ thể
  for (final kw in _locationActionKeywords) {
    final needle = kw.endsWith(' ') ? ' $kw' : ' $kw ';
    if (padded.contains(needle)) return true;
  }

  // Trường hợp gõ tự do "đi <nơi nào đó>" (nhưng loại trừ các thói quen cá nhân như đi ngủ, đi tắm, đi bộ)
  if (padded.contains(' di ')) {
    final isPersonalDi = _nonLocationPersonalDiPhrases.any((p) => padded.contains(' $p '));
    if (!isPersonalDi) {
      // Cần có ít nhất 1 từ theo sau chữ "đi"
      final match = RegExp(r'\bdi\s+([a-z0-9]{2,})').firstMatch(padded);
      if (match != null) {
        final nextWord = match.group(1) ?? '';
        const ignoredAfterDi = {
          'ngu',
          'tam',
          'bo',
          'hoc',
          'an',
          'uong',
          'chay',
          'tap',
          'lam',
        };
        if (!ignoredAfterDi.contains(nextWord)) {
          return true;
        }
      }
    }
  }

  return false;
}

