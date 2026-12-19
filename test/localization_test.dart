import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smarttask_android/core/constants/api_constants.dart';
import 'package:smarttask_android/core/localization/app_strings.dart';
import 'package:smarttask_android/core/localization/auto_schedule_text.dart';
import 'package:smarttask_android/core/localization/error_text.dart';
import 'package:smarttask_android/core/localization/notification_text.dart';
import 'package:smarttask_android/core/localization/productivity_text.dart';
import 'package:smarttask_android/core/theme/app_theme.dart';
import 'package:smarttask_android/data/models/note_models.dart';
import 'package:smarttask_android/data/models/notification_models.dart';
import 'package:smarttask_android/data/services/home_widget_sync_service.dart';
import 'package:smarttask_android/providers/notification_provider.dart';
import 'package:smarttask_android/providers/task_provider.dart';
import 'package:smarttask_android/ui/widgets/common/notification_bell_button.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'loads a saved English alias and can switch locally back to Vietnamese',
    () async {
      SharedPreferences.setMockInitialValues({
        ApiConstants.keyLanguage: 'en_GB',
      });
      final tasks = TaskProvider();
      addTearDown(tasks.dispose);
      await tasks.loadLocalSettings();
      expect(tasks.isEnglish, isTrue);
      expect(isEnglishLanguage(' English '), isTrue);
      expect(isEnglishLanguage('en-US'), isTrue);
      expect(isEnglishLanguage('engine'), isFalse);
      await tasks.setLanguage('Tiếng Việt');
      expect(tasks.isEnglish, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ApiConstants.keyLanguage), 'Tiếng Việt');
    },
  );

  testWidgets(
    'live switch changes a real tooltip and Material locale in dark mode',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final mode = ValueNotifier(false);
      addTearDown(mode.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => NotificationProvider(),
          child: ValueListenableBuilder<bool>(
            valueListenable: mode,
            builder: (context, en, child) => MaterialApp(
              theme: AppTheme.darkTheme(),
              locale: Locale(en ? 'en' : 'vi'),
              supportedLocales: const [Locale('vi'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (_, child) =>
                  AppLocaleScope(isEnglish: en, child: child!),
              home: child,
            ),
            child: Builder(
              builder: (context) {
                return Scaffold(
                  body: Column(
                    children: [
                      const NotificationBellButton(),
                      Text(MaterialLocalizations.of(context).cancelButtonLabel),
                      Text(AppStrings.of(context).weekdayShortFromCode('MON')),
                      const Text('Công viên Gia Định'),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Thông báo'), findsOneWidget);
      expect(find.text('T2'), findsOneWidget);
      mode.value = true;
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notifications'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Mon'), findsOneWidget);
      expect(find.text('Công viên Gia Định'), findsOneWidget);
      expect(find.byTooltip('Thông báo'), findsNothing);
      expect(tester.takeException(), isNull);
      mode.value = false;
      await tester.pumpAndSettle();
      expect(find.byTooltip('Thông báo'), findsOneWidget);
    },
  );

  test(
    'errors and generated notifications do not rewrite personal content',
    () {
      const viError = 'Email hoặc mật khẩu không chính xác.';
      expect(
        localizeError(viError, isEnglish: true),
        'Incorrect email or password.',
      );
      expect(localizeError(viError, isEnglish: false), viError);
      const name = 'Nộp báo cáo tại Thủ Đức';
      final generated = NotificationModel(
        type: 'alert',
        title: 'Quá hạn: $name',
        message: 'Đã trễ 1 giờ (hạn lúc 10:30 ngày 18/12). Hãy xử lý hoặc cập nhật lại lịch.',
      );
      final localized = notificationText(generated, isEnglish: true);
      expect(localized.title, 'Overdue: $name');
      expect(localized.message, contains('1 hour overdue'));
      expect(
        notificationText(generated, isEnglish: false).title,
        generated.title,
      );
      final custom = NotificationModel(
        type: 'alert',
        title: 'Quá hạn: $name',
        message: 'Thông báo do quản trị viên viết.',
      );
      expect(notificationText(custom, isEnglish: true).message, custom.message);
    },
  );

  test(
    'note widget snapshot localizes the mask, not actual titles or content',
    () {
      const notes = [
        NoteModel(
          id: 1,
          title: 'Nội dung khóa',
          contentHtml: '<p>Bí mật</p>',
          plainText: 'Bí mật',
          isLocked: true,
        ),
        NoteModel(
          id: 2,
          title: 'Công viên Gia Định',
          contentHtml: '<p>Gặp bạn cũ</p>',
          plainText: 'Gặp bạn cũ',
        ),
      ];
      final snapshot = HomeWidgetSyncService.buildNoteSnapshotMap(
        notes: notes,
        featuredNoteId: 1,
        isEnglish: true,
      );
      final rows = snapshot['notes'] as List;
      expect(snapshot['isEnglish'], isTrue);
      expect(rows.first['title'], 'Private note');
      expect(snapshot.toString(), isNot(contains('Bí mật')));
      expect(rows.last['title'], 'Công viên Gia Định');
      expect(rows.last['body'], contains('Gặp bạn cũ'));
    },
  );

  test('built-in category and workspace names translate in English while custom names stay intact', () {
    const en = AppStrings(isEnglish: true);
    const vi = AppStrings(isEnglish: false);
    expect(en.builtInCategoryName('Học tập'), 'Study');
    expect(en.builtInCategoryName('Công việc'), 'Work');
    expect(en.builtInCategoryName('Sức khỏe'), 'Health');
    expect(en.builtInCategoryName('Giải trí'), 'Entertainment');
    expect(en.builtInCategoryName('Lịch trình'), 'Schedule');
    expect(en.builtInCategoryName('Việc nhà'), 'Việc nhà');
    expect(vi.builtInCategoryName('Học tập'), 'Học tập');
    expect(en.builtInWorkspaceName('Không gian cá nhân'), 'Personal Workspace');
    expect(en.builtInWorkspaceName('Đồ án AI'), 'Đồ án AI');
  });

  test('auto-schedule and fallback productivity insights localize cleanly in English', () {
    expect(
      localizeAutoScheduleSummary(
        'Đã xếp 2 việc cho ngày 18/12/2026 theo hạn chót, mức ưu tiên và ma trận Eisenhower; việc cần tập trung được ưu tiên vào khung hiệu suất cao (buổi sáng). Đã chừa 15 phút giữa các phiên; còn 1 việc chưa có khung phù hợp.',
        'Dec 18, 2026',
        isEnglish: true,
      ),
      contains('Scheduled 2 tasks for Dec 18, 2026'),
    );
    expect(
      localizeAutoScheduleRationale(
        'Ưu tiên đầu ngày cho việc khẩn cấp và quan trọng (Q1). Hạn chót: 18/12/2026 09:00.',
        isEnglish: true,
      ),
      'Prioritized this urgent and important task early in the day (Q1). Deadline: 12/18/2026 at 09:00.',
    );
    expect(
      localizeProductivityFeedback(
        'Ngày này chưa ghi nhận công việc nào trong lịch. Bạn có thể dùng thời gian để nghỉ ngơi hoặc lên kế hoạch cho các ngày tới.',
        isEnglish: true,
      ),
      contains('No tasks are recorded for this day.'),
    );
  });

  test('AI backend errors and daily quota messages localize clearly in English', () {
    expect(
      localizeError(
        'Tính năng Trợ lý AI toàn hệ thống đang được Quản trị viên tạm tắt.',
        isEnglish: true,
      ),
      'The AI Assistant feature is temporarily disabled across the system by an administrator.',
    );
    expect(
      localizeError(
        'Không gian này đang tắt quyền trợ lý AI để bảo vệ dữ liệu riêng tư.',
        isEnglish: true,
      ),
      'AI Assistant access is turned off for this workspace to protect your private data.',
    );
    expect(
      localizeError(
        'Bạn đã đạt giới hạn 25 lượt sử dụng AI trong ngày hôm nay. Vui lòng thử lại vào ngày mai.',
        isEnglish: true,
      ),
      "You have reached today's limit of 25 AI requests. Please try again tomorrow.",
    );
    expect(
      localizeError(
        'Tính năng Trợ lý AI toàn hệ thống đang được Quản trị viên tạm tắt.',
        isEnglish: false,
      ),
      'Tính năng Trợ lý AI toàn hệ thống đang được Quản trị viên tạm tắt.',
    );
  });
}
