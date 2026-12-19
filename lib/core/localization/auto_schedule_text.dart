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
  if (RegExp(
    r'^Ngày \d{2}/\d{2}/\d{4} không nằm trong ngày làm việc đã cài đặt và tùy chọn cuối tuần đang tắt, nên chưa xếp thêm hoạt động thường ngày\.$',
  ).hasMatch(message)) {
    return '$englishDate is outside your configured working days and weekend scheduling is turned off, so no daily routines were added.';
  }
  if (RegExp(
    r'^Lịch ngày \d{2}/\d{2}/\d{4} đã đủ tải nên AI không xếp thêm hoạt động thường ngày để tránh quá sức\.$',
  ).hasMatch(message)) {
    return 'Your schedule on $englishDate is already full, so AI skipped adding more daily routines to prevent overload.';
  }
  if (RegExp(
    r'^Không còn hoạt động thường ngày nào cần xếp thêm cho ngày \d{2}/\d{2}/\d{4} \(các thói quen đã có lịch hoặc chưa có thói quen lặp lại\)\.$',
  ).hasMatch(message)) {
    return 'No daily routines left to schedule for $englishDate (your routines are already on the calendar or none are set up yet).';
  }
  final routinePaused = RegExp(
    r'^Đã xếp (\d+) hoạt động thường ngày \((\d+) phút\) cho ngày \d{2}/\d{2}/\d{4} với khoảng nghỉ tối thiểu (\d+) phút; tạm dừng xếp thêm (\d+) hoạt động để tránh quá sức\.$',
  ).firstMatch(message);
  if (routinePaused != null) {
    final scheduled = routinePaused[1]!;
    final mins = routinePaused[2]!;
    final buffer = routinePaused[3]!;
    final remaining = routinePaused[4]!;
    final rNoun = scheduled == '1' ? 'routine' : 'routines';
    return 'Scheduled $scheduled daily $rNoun ($mins min) for $englishDate with at least $buffer min between sessions. Paused $remaining more to prevent overload.';
  }
  final routineDone = RegExp(
    r'^Đã xếp (\d+) hoạt động thường ngày \((\d+) phút\) cho ngày \d{2}/\d{2}/\d{4} với khoảng nghỉ tối thiểu (\d+) phút giữa các phiên để giữ nhịp bền bỉ\.$',
  ).firstMatch(message);
  if (routineDone != null) {
    final scheduled = routineDone[1]!;
    final mins = routineDone[2]!;
    final buffer = routineDone[3]!;
    final rNoun = scheduled == '1' ? 'routine' : 'routines';
    return 'Scheduled $scheduled daily $rNoun ($mins min) for $englishDate with at least $buffer min between sessions to keep a sustainable pace.';
  }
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
    final recurringRoutine = RegExp(
      r'^Duy trì thói quen định kỳ vào khung (buổi sáng|buổi chiều|buổi tối)\.$',
    ).firstMatch(sentence);
    if (recurringRoutine != null) {
      return 'Maintains your recurring habit in the ${_timeOfDay[recurringRoutine[1]!] ?? recurringRoutine[1]!}.';
    }
    final dailyRoutine = RegExp(
      r'^Xếp hoạt động thường ngày vào khung (buổi sáng|buổi chiều|buổi tối) cân bằng tải\.$',
    ).firstMatch(sentence);
    if (dailyRoutine != null) {
      return 'Placed this daily routine in a balanced ${_timeOfDay[dailyRoutine[1]!] ?? dailyRoutine[1]!} slot.';
    }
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
