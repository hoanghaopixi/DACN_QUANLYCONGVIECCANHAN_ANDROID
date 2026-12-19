const _timeOfDay = {
  'buổi sáng': 'morning',
  'buổi chiều': 'afternoon',
  'buổi tối': 'evening',
  'cả ngày': 'all day',
};

const _fixedSentences = <String, String>{
  'Giữ nguyên khung giờ cố định đã chọn.': 'Kept the selected fixed time slot.',
  'Đã tự động dời khung giờ cố định bị trùng sang khoảng trống khả dụng (theo thiết lập Quyền AI).': 'Moved the conflicting fixed entry to an open slot, as allowed by AI permissions.',
  'Ưu tiên đầu ngày cho việc khẩn cấp và quan trọng (Q1).':
      'Prioritized this urgent and important task early in the day (Q1).',
  'Xếp việc Q3 sau các nhiệm vụ ưu tiên cao.':
      'Scheduled this Q3 task after higher-priority tasks.',
  'Xếp việc Q4 sau khi đã phân bổ các nhiệm vụ ưu tiên hơn.':
      'Scheduled this Q4 task after higher-priority tasks.',
  'Xếp theo mức ưu tiên và khung giờ còn trống.':
      'Scheduled by priority and available time.',
  'Mức ưu tiên khẩn cấp.': 'Urgent priority.',
  'Mức ưu tiên cao.': 'High priority.',
  'Không còn khung trống trước hạn chót, đã xếp vào khung sớm nhất có thể.': 'No slot was available before the deadline, so the earliest available slot was used.',
  'Đảm bảo hoàn thành trước hạn chót trong ngày.':
      'Scheduled to finish before the deadline that day.',
  'Ưu tiên khung giờ hiệu suất cao đã cài đặt.':
      'Prioritized your configured peak hours.',
};

String localizeAutoScheduleSummary(
  String message,
  String englishDate, {
  required bool isEnglish,
}) {
  if (!isEnglish || message.isEmpty) return message;
  final weekend = RegExp(
    r'^Cuối tuần \(\d{2}/\d{2}/\d{4}\): đã xếp (\d+) hoạt động cá nhân, sức khỏe hoặc giải trí theo khoảng nghỉ (\d+) phút; còn (\d+) việc chưa có khung phù hợp\.$',
  ).firstMatch(message);
  if (weekend != null) {
    final scheduled = weekend[1]!;
    final buffer = weekend[2]!;
    final remaining = weekend[3]!;
    final actNoun = scheduled == '1' ? 'activity' : 'activities';
    final remNoun = remaining == '1' ? 'task' : 'tasks';
    return 'Weekend ($englishDate): Scheduled $scheduled personal, health, or leisure $actNoun with a $buffer-minute buffer. No suitable slot was found for $remaining $remNoun.';
  }
  if (RegExp(
    r'^Ngày \d{2}/\d{2}/\d{4} không nằm trong ngày làm việc đã cài đặt\. Lịch cố định được giữ nguyên; không xếp thêm việc linh hoạt\.$',
  ).hasMatch(message)) {
    return '$englishDate is not one of your working days. Fixed entries are unchanged and no flexible tasks were added.';
  }
  final workday = RegExp(
    r'^Đã xếp (\d+) việc cho ngày \d{2}/\d{2}/\d{4} theo hạn chót, mức ưu tiên và ma trận Eisenhower; việc cần tập trung được ưu tiên vào khung hiệu suất cao \((buổi sáng|buổi chiều|buổi tối|cả ngày)\)\. Đã chừa (\d+) phút giữa các phiên; còn (\d+) việc chưa có khung phù hợp\.$',
  ).firstMatch(message);
  if (workday != null) {
    final scheduled = workday[1]!;
    final peak = _timeOfDay[workday[2]!] ?? workday[2]!;
    final buffer = workday[3]!;
    final remaining = workday[4]!;
    final sNoun = scheduled == '1' ? 'task' : 'tasks';
    final remNoun = remaining == '1' ? 'task' : 'tasks';
    return 'Scheduled $scheduled $sNoun for $englishDate by deadline, priority, and Eisenhower quadrant. Focus tasks favor your peak hours ($peak). A $buffer-minute buffer separates sessions. No suitable slot was found for $remaining $remNoun.';
  }
  return message;
}

String localizeAutoScheduleRationale(
  String message, {
  required bool isEnglish,
}) {
  if (!isEnglish || message.isEmpty) return message;
  final sentences = message.split(RegExp(r'(?<=\.) '));
  final translated = sentences.map((sentence) {
    final fixed = _fixedSentences[sentence];
    if (fixed != null) return fixed;
    final priority = RegExp(
      r'^Dành khung (buổi sáng|buổi chiều|buổi tối) cho việc quan trọng cần lên lịch \(Q2\)\.$',
    ).firstMatch(sentence);
    if (priority != null) {
      return 'Reserved a ${_timeOfDay[priority[1]!] ?? priority[1]!} slot for this important task (Q2).';
    }
    final session = RegExp(
      r'^Tự động chia nhỏ công việc dài \(Phiên (\d+), (\d+) phút\)\.$',
    ).firstMatch(sentence);
    if (session != null) {
      return 'Split this long task into sessions (session ${session[1]}, ${session[2]} min).';
    }
    final learned = RegExp(r'^Khớp thói quen lịch sử AI \(~(\d{2}:00)\)\.$')
        .firstMatch(sentence);
    if (learned != null) {
      return 'Matches your scheduling history (around ${learned[1]}).';
    }
    final deadline = RegExp(
      r'^Hạn chót: (\d{2})/(\d{2})/(\d{4}) (\d{2}:\d{2})\.$',
    ).firstMatch(sentence);
    if (deadline != null) {
      return 'Deadline: ${deadline[2]}/${deadline[1]}/${deadline[3]} at ${deadline[4]}.';
    }
    return sentence;
  });
  return translated.join(' ');
}
