import 'package:flutter_test/flutter_test.dart';
import 'package:smarttask_android/core/utils/task_rules.dart';
import 'package:smarttask_android/data/models/task_models.dart';

void main() {
  final now = DateTime(2026, 12, 18, 9, 0);
  final today = DateTime(2026, 12, 18);
  final tomorrow = DateTime(2026, 12, 19);
  final nextWeek = DateTime(2026, 12, 26);

  test('classifyEisenhower aligns Q1/Q2/Q3/Q4 and avoids diacritic false positives', () {
    final cases = <({String name, EisenhowerResult res, String expected})>[
      (
        name: 'Q1 urgent important report today',
        res: classifyEisenhower(title: 'Nộp báo cáo đồ án gấp', categoryType: 'WORK', priority: 'MEDIUM', date: today, startHHmm: '19:00', now: now),
        expected: 'DO_FIRST',
      ),
      (
        name: 'Q1 fix bug anytime',
        res: classifyEisenhower(title: 'Fix bug đăng nhập', categoryType: 'WORK', priority: 'MEDIUM', date: tomorrow, startHHmm: '10:00', now: now),
        expected: 'DO_FIRST',
      ),
      (
        name: 'Q1 high within 6h',
        res: classifyEisenhower(title: 'Hoàn thiện module thống kê', categoryType: 'WORK', priority: 'HIGH', date: today, startHHmm: '12:00', now: now),
        expected: 'DO_FIRST',
      ),
      (
        name: 'Q2 English study today',
        res: classifyEisenhower(title: 'Học tiếng Anh', categoryType: 'STUDY', priority: 'MEDIUM', date: today, startHHmm: '19:00', now: now),
        expected: 'SCHEDULE',
      ),
      (
        name: 'Q2 reading tonight',
        res: classifyEisenhower(title: 'Đọc sách', categoryType: 'STUDY', priority: 'MEDIUM', date: today, startHHmm: '13:00', now: now),
        expected: 'SCHEDULE',
      ),
      (
        name: 'Q2 recurring gym',
        res: classifyEisenhower(title: 'Tập gym', categoryType: 'HEALTH', priority: 'MEDIUM', date: today, startHHmm: '11:00', isRecurring: true, now: now),
        expected: 'SCHEDULE',
      ),
      (
        name: 'Q2 high tomorrow',
        res: classifyEisenhower(title: 'Hoàn thiện giao diện cài đặt', categoryType: 'WORK', priority: 'HIGH', date: tomorrow, startHHmm: '10:00', now: now),
        expected: 'SCHEDULE',
      ),
      (
        name: 'Q3 send email today',
        res: classifyEisenhower(title: 'Gửi mail xác nhận lịch họp', categoryType: 'WORK', priority: 'MEDIUM', date: today, startHHmm: '15:00', now: now),
        expected: 'DELEGATE',
      ),
      (
        name: 'Q3 receive parcel today',
        res: classifyEisenhower(title: 'Nhận hàng Shopee', categoryType: 'WORK', priority: 'MEDIUM', date: today, startHHmm: '14:00', now: now),
        expected: 'DELEGATE',
      ),
      (
        name: 'Q3 supermarket today',
        res: classifyEisenhower(title: 'Đi siêu thị mua rau', categoryType: 'WORK', priority: 'MEDIUM', date: today, startHHmm: '17:00', now: now),
        expected: 'DELEGATE',
      ),
      (
        name: 'Q4 supermarket next week',
        res: classifyEisenhower(title: 'Đi siêu thị', categoryType: 'WORK', priority: 'MEDIUM', date: nextWeek, startHHmm: '10:00', now: now),
        expected: 'DONT_DO',
      ),
      (
        name: 'Q4 milk tea meetup today (not urgent)',
        res: classifyEisenhower(title: 'Đi gặp bạn uống trà sữa', categoryType: 'WORK', priority: 'MEDIUM', date: today, startHHmm: '19:00', now: now),
        expected: 'DONT_DO',
      ),
      (
        name: 'Q4 gaming tonight entertainment',
        res: classifyEisenhower(title: 'Chơi game tối nay', categoryType: 'ENTERTAINMENT', priority: 'LOW', date: today, startHHmm: '20:00', now: now),
        expected: 'DONT_DO',
      ),
      (
        name: 'Q4 low priority cleanup',
        res: classifyEisenhower(title: 'Dọn dẹp bàn làm việc', categoryType: 'WORK', priority: 'LOW', date: today, startHHmm: '18:00', now: now),
        expected: 'DONT_DO',
      ),
    ];

    for (final c in cases) {
      expect(c.res.quadrant, c.expected, reason: c.name);
    }

    final en = classifyEisenhower(title: 'Nộp báo cáo gấp', categoryType: 'WORK', isEnglish: true, now: now);
    final vi = classifyEisenhower(title: 'Nộp báo cáo gấp', categoryType: 'WORK', isEnglish: false, now: now);
    expect(en.reason, 'Q1 · Important & urgent');
    expect(vi.reason, 'Q1 · Quan trọng & gấp');

    expect(detectHabitRecurrence('Đọc sách mỗi ngày'), 'DAILY');
    expect(detectHabitRecurrence('Daily workout'), 'DAILY');
    expect(detectHabitRecurrence('Học tiếng Anh ngày làm việc'), 'WEEKDAYS');
    expect(detectHabitRecurrence('Bơi lội hàng tuần'), 'WEEKLY');
    expect(detectHabitRecurrence('Tổng kết tài chính hàng tháng'), 'MONTHLY');
    expect(detectHabitRecurrence('Fix bug đăng nhập'), isNull);
  });

  test('compareTasksByTime sorts ascending (A->Z) and descending (Z->A) with completed last', () {
    final t1 = TaskModel(id: 1, title: 'Morning', status: 'TODO', startTime: '2026-12-18T08:00:00+07:00');
    final t2 = TaskModel(id: 2, title: 'Afternoon', status: 'TODO', startTime: '2026-12-18T14:00:00+07:00');
    final tDone = TaskModel(id: 3, title: 'Done', status: 'COMPLETED', startTime: '2026-12-18T09:00:00+07:00');

    final asc = [tDone, t2, t1]..sort((a, b) => compareTasksByTime(a, b, descending: false));
    expect(asc.map((e) => e.id).toList(), [1, 2, 3]);

    final desc = [tDone, t1, t2]..sort((a, b) => compareTasksByTime(a, b, descending: true));
    expect(desc.map((e) => e.id).toList(), [2, 1, 3]);
  });

  test('shouldShowTaskLocationField detects travel/shopping/meeting tasks and hides personal routines', () {
    expect(shouldShowTaskLocationField('Đi siêu thị mua rau'), isTrue);
    expect(shouldShowTaskLocationField('Gặp khách hàng'), isTrue);
    expect(shouldShowTaskLocationField('Đi cafe với bạn'), isTrue);
    expect(shouldShowTaskLocationField('Đọc sách', existingLocation: 'Thư viện'), isTrue);

    expect(shouldShowTaskLocationField('Đọc sách mỗi ngày'), isFalse);
    expect(shouldShowTaskLocationField('Đi ngủ sớm'), isFalse);
    expect(shouldShowTaskLocationField('Fix bug đăng nhập'), isFalse);
  });
}
