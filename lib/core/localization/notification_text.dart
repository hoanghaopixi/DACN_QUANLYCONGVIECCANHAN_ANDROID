import '../../data/models/notification_models.dart';

typedef NoticeText = ({String title, String? message});

/// Translate only recognized type/title/body combinations produced by the
/// backend. Never translate the whole notification or mutate its model:
/// names, titles, invite notes and admin broadcasts are content, not UI copy.
NoticeText notificationText(
  NotificationModel notice, {
  required bool isEnglish,
}) {
  final original = (title: notice.title, message: notice.message);
  final body = notice.message;
  if (!isEnglish || body == null) return original;

  final title = notice.title;
  NoticeText? match(
    String type,
    String prefix,
    String label,
    String pattern,
    String Function(RegExpMatch, String) message, {
    String Function(String)? subject,
  }) {
    if (notice.type != type || !title.startsWith(prefix)) return null;
    final suffix = title.substring(prefix.length);
    final result = RegExp('^(?:$pattern)\$').firstMatch(body);
    if (result == null || result.end != body.length) return null;
    return (
      title: '$label${subject?.call(suffix) ?? suffix}',
      message: message(result, suffix),
    );
  }

  // Full dynamic values interpolated into regexes must be escaped. In
  // particular task titles may contain quotation marks, brackets or newlines.
  String subjectAfter(String prefix) => RegExp.escape(
    title.startsWith(prefix) ? title.substring(prefix.length) : '',
  );

  const clock = r'\d{2}:\d{2}';
  const dated = '($clock) ngày (\\d{2})/(\\d{2})';
  const duration = r'(\d+) (phút|giờ|ngày)';
  const role = '(Phó nhóm|Thành viên)';
  const permission = '(Chỉnh sửa|Chỉ xem)';
  const name = r'([\s\S]+)';
  const optionalInviteNote = r'(?: — Lời nhắn: "([\s\S]*)")?';
  String at(RegExpMatch m, int i) => '${m[i + 2]}/${m[i + 1]} at ${m[i]}';
  String elapsed(RegExpMatch m, int i) {
    final unit = switch (m[i + 1]) {
      'phút' => 'minute',
      'giờ' => 'hour',
      _ => 'day',
    };
    return '${m[i]} $unit${m[i] == '1' ? '' : 's'}';
  }

  // These labels are the server's privacy placeholders, never a lookup of
  // the actual task or block. Conflict titles can contain multiple subjects;
  // keep their exact source text because the separator is also legal in names.
  String masked(String s) =>
      s == 'Lịch trình riêng tư' ? 'Private schedule' : s;
  String access(String? s) =>
      s == 'Chỉnh sửa' ? 'edit access' : 'view-only access';
  String memberRole(String? s) => s == 'Phó nhóm' ? 'Vice Leader' : 'Member';

  const upcoming = 'Sắp diễn ra: ';
  const invite = 'Lời mời tham gia lịch trình: ';
  const shareLeft = 'Thành viên rời lịch trình: ';
  const shareEnded = 'Đã kết thúc chia sẻ: ';
  const shareNew = 'Người tham gia mới: ';
  const shareAccepted = 'Đã chấp nhận lịch trình: ';
  const shareDeclined = 'Đã từ chối lịch trình: ';
  const teamInvite = 'Lời mời vào không gian nhóm: ';
  const teamRole = 'Cập nhật vai trò trong nhóm ';
  const teamLeader = 'Bạn đã trở thành Trưởng nhóm ';
  const teamLeft = 'Thành viên rời khỏi nhóm ';
  const teamRemoved = 'Bạn đã bị gỡ khỏi nhóm ';
  const teamJoined = 'Thành viên mới tham gia nhóm ';
  const assigned = 'Được giao việc ';
  final assignedSubject = RegExp(r'^[A-Z0-9]+-\d+: ([\s\S]+)$').firstMatch(
    title.startsWith(assigned) ? title.substring(assigned.length) : '',
  );
  final issue = assignedSubject == null
      ? null
      : RegExp.escape(assignedSubject[1]!);
  const digest = 'Đã gửi email tổng hợp ngày ';
  final digestDate = RegExp(
    r'^(\d{2})/(\d{2})/(\d{4})$',
  ).firstMatch(title.startsWith(digest) ? title.substring(digest.length) : '');

  return match(
        'alert',
        'Quá hạn: ',
        'Overdue: ',
        'Đã trễ $duration \\(hạn lúc $dated\\)\\. Hãy xử lý hoặc cập nhật lại lịch\\.',
        (m, _) =>
            '${elapsed(m, 1)} overdue (due ${at(m, 3)}). Complete or reschedule this task.',
        subject: masked,
      ) ??
      match(
        'alert',
        'Gấp: ',
        'Urgent: ',
        'Chỉ còn $duration là đến hạn \\(lúc $dated\\)\\. Ưu tiên hoàn tất ngay!',
        (m, _) =>
            'Due in ${elapsed(m, 1)} (${at(m, 3)}). Prioritize finishing this task!',
        subject: masked,
      ) ??
      match(
        'alert',
        'Sắp đến hạn: ',
        'Due soon: ',
        'Đến hạn lúc $dated \\(còn $duration\\)\\.',
        (m, _) => 'Due ${at(m, 1)} (in ${elapsed(m, 4)}).',
        subject: masked,
      ) ??
      match(
        'alert',
        'Chưa hoàn thành: ',
        'Not completed: ',
        'Khung giờ ((?:$clock–)?$clock) đã kết thúc nhưng công việc vẫn chưa được đánh dấu xong\\.',
        (m, _) =>
            'The ${m[1]} time slot ended, but the task hasn’t been marked complete.',
        subject: masked,
      ) ??
      match(
        'reminder',
        upcoming,
        'Upcoming: ',
        '"${subjectAfter(upcoming)}" sẽ bắt đầu lúc ($clock) \\(còn $duration\\)\\.',
        (m, s) => '“${masked(s)}” starts at ${m[1]} (in ${elapsed(m, 2)}).',
        subject: masked,
      ) ??
      match(
        'reminder',
        upcoming,
        'Upcoming: ',
        '"${subjectAfter(upcoming)}" đang diễn ra \\(từ ($clock)\\)\\.',
        (m, s) => '“${masked(s)}” is in progress (since ${m[1]}).',
        subject: masked,
      ) ??
      match(
        'alert',
        'Trùng lịch: ',
        'Schedule conflict: ',
        'Hai khung giờ bị trùng nhau lúc ($clock)–$dated\\. Hãy điều chỉnh để tránh chồng chéo\\.',
        (m, _) =>
            'Two time slots overlap on ${m[4]}/${m[3]} from ${m[1]} to ${m[2]}. Adjust the schedule to avoid the overlap.',
      ) ??
      (title == 'Đề xuất xếp lịch thông minh'
          ? match(
              'ai',
              title,
              'Smart scheduling suggestion',
              r'Bạn có (\d+) công việc ưu tiên cao chưa có khung giờ\. Hãy thử Tự động xếp lịch để sắp xếp tối ưu\.',
              (m, _) => m[1] == '1'
                  ? 'One high-priority task is unscheduled. Try Auto-Schedule.'
                  : 'You have ${m[1]} unscheduled high-priority tasks. Try Auto-Schedule.',
            )
          : null) ??
      (RegExp(r'^Tiến độ hôm nay: Đạt \d+%$').hasMatch(title)
          ? match(
              'success',
              'Tiến độ hôm nay: Đạt ',
              'Today’s progress: ',
              r'Bạn đã hoàn thành (\d+)/(\d+) công việc trong ngày hôm nay\. Tiếp tục phát huy nhé!',
              (m, _) =>
                  'You completed ${m[1]} of ${m[2]} tasks today. Keep it up!',
            )
          : null) ??
      match(
        'schedule_invite',
        invite,
        'Schedule invitation: ',
        '$name mời bạn tham gia lịch trình "${subjectAfter(invite)}" với quyền $permission$optionalInviteNote',
        (m, s) =>
            '${m[1]} invited you to “$s” with ${access(m[2])}${m[3] == null ? '' : ' — Message: "${m[3]}"'}',
      ) ??
      match(
        'schedule_share',
        'Cập nhật quyền lịch trình: ',
        'Schedule permissions updated: ',
        '$name (?:đã cập nhật quyền của bạn thành|đã đổi quyền của bạn sang) $permission\\.',
        (m, _) => '${m[1]} changed your permission to ${access(m[2])}.',
      ) ??
      match(
        'schedule_share',
        shareLeft,
        'Member left schedule: ',
        '$name đã rời khỏi lịch trình "${subjectAfter(shareLeft)}"\\.',
        (m, s) => '${m[1]} left the schedule “$s”.',
      ) ??
      match(
        'schedule_share',
        shareEnded,
        'Schedule sharing ended: ',
        '$name đã gỡ bạn khỏi lịch trình "${subjectAfter(shareEnded)}"\\.',
        (m, s) => '${m[1]} removed you from the schedule “$s”.',
      ) ??
      match(
        'schedule_share',
        shareNew,
        'New schedule participant: ',
        '$name đã tham gia lịch trình "${subjectAfter(shareNew)}" qua liên kết chia sẻ\\.',
        (m, s) => '${m[1]} joined “$s” via a share link.',
      ) ??
      match(
        'schedule_share',
        shareAccepted,
        'Schedule invitation accepted: ',
        '$name đã chấp nhận tham gia lịch trình "${subjectAfter(shareAccepted)}"\\.',
        (m, s) => '${m[1]} accepted the invitation to “$s”.',
      ) ??
      match(
        'schedule_share',
        shareDeclined,
        'Schedule invitation declined: ',
        '$name đã từ chối lời mời lịch trình "${subjectAfter(shareDeclined)}"\\.',
        (m, s) => '${m[1]} declined the invitation to “$s”.',
      ) ??
      match(
        'success',
        teamInvite,
        'Team invitation: ',
        '$name đã thêm bạn vào dự án nhóm ${subjectAfter(teamInvite)} \\(([A-Z0-9]+)\\) với vai trò $role\\.',
        (m, s) => '${m[1]} added you to $s (${m[2]}) as ${memberRole(m[3])}.',
      ) ??
      match(
        'reminder',
        teamRole,
        'Team role updated: ',
        'Vai trò của bạn trong không gian nhóm "${subjectAfter(teamRole)}" đã được cập nhật thành $role\\.',
        (m, s) => 'Your role in “$s” changed to ${memberRole(m[1])}.',
      ) ??
      match(
        'success',
        teamLeader,
        'You are now Team Leader of ',
        '$name đã rời khỏi nhóm "${subjectAfter(teamLeader)}"\\. Quyền Trưởng nhóm đã được tự động chuyển cho bạn và các công việc cũ của họ đã về Backlog\\.',
        (m, s) =>
            '${m[1]} left “$s”. You became Team Leader and their issues moved to Backlog.',
      ) ??
      match(
        'success',
        teamLeader,
        'You are now Team Leader of ',
        '$name đã chuyển nhượng quyền Trưởng nhóm \\(Owner\\) của dự án ${subjectAfter(teamLeader)} cho bạn\\.',
        (m, s) => '${m[1]} transferred ownership of “$s” to you.',
      ) ??
      match(
        'alert',
        teamLeft,
        'Member left team: ',
        '$name đã rời khỏi không gian nhóm "${subjectAfter(teamLeft)}"\\. Các công việc đang giao cho họ đã được chuyển về Backlog\\.',
        (m, s) =>
            '${m[1]} left “$s”. Their assigned issues were moved to Backlog.',
      ) ??
      match(
        'alert',
        teamRemoved,
        'Removed from team: ',
        'Bạn không còn là thành viên của không gian nhóm "${subjectAfter(teamRemoved)}"\\.',
        (_, s) => 'You are no longer a member of “$s”.',
      ) ??
      match(
        'success',
        teamJoined,
        'New team member: ',
        '$name đã tham gia không gian nhóm ${subjectAfter(teamJoined)} qua mã mời\\.',
        (m, s) => '${m[1]} joined $s using an invite code.',
      ) ??
      (issue == null
          ? null
          : match(
                  'reminder',
                  assigned,
                  'Assigned issue ',
                  '$name đã giao công việc "$issue" trong nhóm $name cho bạn\\.',
                  (m, _) =>
                      '${m[1]} assigned you “${assignedSubject![1]}” in ${m[2]}.',
                ) ??
                match(
                  'reminder',
                  assigned,
                  'Assigned issue ',
                  '$name đã phân công bạn phụ trách "$issue" trong nhóm $name\\.',
                  (m, _) =>
                      '${m[1]} assigned you “${assignedSubject![1]}” in ${m[2]}.',
                )) ??
      (digestDate == null
          ? null
          : match(
              'reminder',
              digest,
              'Daily summary sent: ',
              r'Hệ thống đã tổng hợp (\d+) lịch trình hôm nay và (\d+) công việc cần làm gửi tới (.+)\.',
              (m, _) =>
                  'Your daily summary (${m[1]} scheduled, ${m[2]} pending) was sent to ${m[3]}.',
              subject: (_) =>
                  '${digestDate[2]}/${digestDate[1]}/${digestDate[3]}',
            )) ??
      original;
}
