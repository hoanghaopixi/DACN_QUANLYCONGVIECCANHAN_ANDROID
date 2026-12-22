// Run from smarttask_android via flutter test --no-pub --reporter expanded test/independent_regressions_test.dart
// No live API, device storage or real credentials. All HTTP responses are scripted.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:smarttask_android/core/constants/api_constants.dart';
import 'package:smarttask_android/core/localization/app_strings.dart';
import 'package:smarttask_android/core/theme/app_theme.dart';
import 'package:smarttask_android/data/services/api_client.dart';
import 'package:smarttask_android/data/services/auth_service.dart';
import 'package:smarttask_android/data/services/location_service.dart';
import 'package:smarttask_android/providers/auth_provider.dart';
import 'package:smarttask_android/providers/note_provider.dart';
import 'package:smarttask_android/providers/notification_provider.dart';
import 'package:smarttask_android/providers/task_provider.dart';
import 'package:smarttask_android/providers/team_provider.dart';
import 'package:smarttask_android/ui/screens/ai/ai_assistant_screen.dart';
import 'package:smarttask_android/ui/screens/calendar/calendar_screen.dart';
import 'package:smarttask_android/ui/screens/settings/settings_screen.dart';
import 'package:smarttask_android/ui/screens/team/team_workspace_screen.dart';
import 'package:smarttask_android/data/models/task_models.dart';
import 'package:smarttask_android/ui/widgets/common/app_animations.dart';
import 'package:smarttask_android/ui/widgets/common/glassmorphic_bottom_bar.dart';
import 'package:smarttask_android/ui/widgets/common/smart_network_image.dart';
import 'package:smarttask_android/ui/widgets/task/task_form_modal.dart';

class BrokenRemoval extends InMemorySharedPreferencesStore {
  BrokenRemoval() : super.empty();
  @override
  Future<bool> remove(String key) async =>
      throw StateError('simulated local I/O failure');
}

class Gate {
  final started = Completer<void>();
  final release = Completer<void>();
  Future<void> block() {
    started.complete();
    return release.future;
  }

  void open() {
    if (!release.isCompleted) release.complete();
  }
}

Map<String, Object> row(int id, {bool read = false}) => {
  'id': id,
  'title': 'Test $id',
  'isRead': read,
};

class MemoryHttp implements HttpClientAdapter {
  List<Map<String, Object>> rows = [row(1)];
  int invites = 0;
  int lists = 0;
  int counts = 0;
  int invitations = 0;
  int puts = 0;
  int productivityCalls = 0;
  int taskGetCalls = 0;
  int taskCreateCalls = 0;
  int taskDeleteCalls = 0;
  int nextTaskId = 100;
  bool holdReads = false;
  bool sawAuthorization = false;
  String status = 'TODO';
  String title = 'original';
  List<bool> putSuccessPlan = [false, false];
  Map<String, dynamic>? parseTaskReply;
  List<Map<String, dynamic>>? overrideTasks;
  Map<String, dynamic>? lastPutPayload;
  Gate? productivityGate;
  Gate? tasksGetGate;
  final reads = List.generate(12, (_) => Gate());
  final writes = List.generate(3, (_) => Gate());
  final change = Gate();

  ResponseBody reply(Object data, [int code = 200]) => ResponseBody.fromString(
    jsonEncode(data),
    code,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    final key = '${o.method} ${o.path}';
    if (key == 'GET /notifications') {
      final index = lists++;
      final captured = rows;
      if (holdReads) await reads[index].block();
      return reply(captured);
    }
    if (key == 'GET /notifications/unread-count') {
      counts++;
      return reply({
        'unreadCount': rows.where((r) => r['isRead'] == false).length,
      });
    }
    if (key == 'GET /schedule-shares/invitations/pending-count') {
      invitations++;
      return reply({'pendingCount': invites});
    }
    if (key == 'PUT /notifications/1/read') {
      rows = [for (final r in rows) r['id'] == 1 ? row(1, read: true) : r];
      return reply({});
    }
    if (key == 'DELETE /notifications/1') {
      rows = rows.where((r) => r['id'] != 1).toList();
      return reply({});
    }
    if (key == 'PUT /notifications/read-all' ||
        key == 'DELETE /notifications/clear-all') {
      rows = o.method == 'DELETE'
          ? []
          : [for (final r in rows) row(r['id'] as int, read: true)];
      await change.block();
      return reply({});
    }
    if (key == 'GET /workspaces') {
      return reply([
        {'id': 1, 'name': 'test'},
      ]);
    }
    if (key == 'GET /categories' || key == 'GET /habit-logs') {
      return reply([]);
    }
    if (key == 'GET /tasks') {
      taskGetCalls++;
      if (tasksGetGate != null) {
        final gate = tasksGetGate!;
        tasksGetGate = null;
        await gate.block();
      }
      return reply(
        overrideTasks ??
            [
              {'id': 1, 'workspaceId': 1, 'title': title, 'status': status},
            ],
      );
    }
    if (key == 'POST /tasks') {
      taskCreateCalls++;
      final payload = Map<String, dynamic>.from(o.data as Map);
      final id = nextTaskId++;
      final created = <String, dynamic>{
        ...payload,
        'id': id,
        'workspaceId': payload['workspaceId'] ?? 1,
        'status': payload['status'] ?? 'TODO',
      };
      if (overrideTasks != null) {
        overrideTasks = [...overrideTasks!, created];
      }
      return reply(created);
    }
    if (o.method == 'DELETE' && o.path.startsWith('/tasks/')) {
      taskDeleteCalls++;
      final id = int.tryParse(o.path.split('/').last);
      if (id != null && overrideTasks != null) {
        overrideTasks =
            overrideTasks!.where((t) => t['id'] != id).toList();
      }
      return reply({}, 204);
    }
    if (key == 'GET /productivity/daily') {
      productivityCalls++;
      if (productivityGate != null) {
        await productivityGate!.block();
      }
      return reply({
        'reportDate': '2026-12-23',
        'totalCompletedTasks': 0,
        'totalTasks': 1,
        'totalFocusMinutes': 0,
        'totalFocusSessions': 0,
        'onTimeRate': 0,
        'overdueTaskCount': 0,
        'productivityScore': 80,
        'currentStreakDays': 0,
      });
    }
    if (key == 'PUT /tasks/1' || (o.method == 'PUT' && o.path.startsWith('/tasks/'))) {
      final payload = Map<String, dynamic>.from(o.data as Map);
      lastPutPayload = payload;
      if (overrideTasks != null) {
        final id = int.tryParse(o.path.split('/').last);
        final updated = <String, dynamic>{...payload, if (id != null) 'id': id};
        overrideTasks = [
          for (final t in overrideTasks!)
            t['id'] == id ? updated : t,
        ];
        return reply(updated);
      }
      final writeIdx = puts++;
      await writes[writeIdx].block();
      final shouldSucceed =
          writeIdx < putSuccessPlan.length && putSuccessPlan[writeIdx];
      if (!shouldSucceed) {
        return reply({'message': 'rejected'}, 400);
      }
      status = payload['status']?.toString() ?? status;
      return reply(payload);
    }
    if (key == 'POST /auth/login') {
      return reply({
        'email': 'person@example.invalid',
        'fullName': 'Example Person',
        'authProvider': 'LOCAL',
        'avatarUrl': '/uploads/example.png',
        'token': 'local-only-fixture',
      });
    }
    if (key == 'GET /auth/me') {
      sawAuthorization = o.headers.containsKey('Authorization');
      return reply({});
    }
    if (key == 'POST /ai/parse-task') {
      return reply(parseTaskReply ?? {});
    }
    if (key == 'GET /team-workspaces') {
      return reply([
        {
          'id': 10,
          'ownerId': 1,
          'name': 'DACN Team',
          'projectKey': 'DACN11',
          'myRole': 'OWNER',
          'memberCount': 1,
          'totalIssues': 0,
          'doneIssues': 0,
          'inviteCode': 'DACN11-648AA8',
          'inviteDefaultRole': 'MEMBER',
          'aiAllowed': true,
          'members': [
            {
              'userId': 1,
              'fullName': 'Nguyễn Hoàng Hảo',
              'email': 'admin@gmail.com',
              'role': 'OWNER',
            },
          ],
        },
      ]);
    }
    if (key == 'GET /team-workspaces/10/issues') {
      return reply([]);
    }
    return reply({});
  }
}

Future<void> releaseRead(NotificationProvider n, Gate g) async {
  final signal = Completer<void>();
  void onChange() {
    if (!signal.isCompleted) signal.complete();
  }

  n.addListener(onChange);
  g.open();
  await signal.future;
  n.removeListener(onChange);
}

Future<void> drain() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryHttp h;
  late NotificationProvider n;
  late TaskProvider t;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.setToken(null);
    ApiClient.instance.dio.httpClientAdapter = h = MemoryHttp();
    n = NotificationProvider();
    t = TaskProvider();
  });

  tearDown(() async {
    n.clearOnLogout();
    for (final g in [
      ...h.reads,
      ...h.writes,
      h.change,
      if (h.productivityGate != null) h.productivityGate!,
      if (h.tasksGetGate != null) h.tasksGetGate!,
    ]) {
      g.open();
    }
    await drain();
    n.dispose();
    t.dispose();
    ApiClient.instance.setToken(null);
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'FIFO: two concurrent reads must settle without producing an endless chain',
    () async {
      h.holdReads = true;
      final first = n.fetchAll(silent: true);
      await h.reads[0].started.future;
      final second = n.fetchAll(silent: true);
      await h.reads[1].started.future;
      for (var i = 0; i < 6 && h.reads[i].started.isCompleted; i++) {
        await releaseRead(n, h.reads[i]);
        await drain();
      }
      await Future.wait([first, second]);
      expect(h.lists, 2);
      expect(n.notifications.length, 1);
    },
  );

  test(
    'slow old read must not restore a stale pending invitation badge',
    () async {
      h.holdReads = true;
      h.invites = 7;
      final old = n.fetchAll(silent: true);
      await h.reads[0].started.future;
      await drain();
      h.invites = 2;
      final latest = n.fetchAll(silent: true);
      await h.reads[1].started.future;
      h.reads[1].open();
      await latest;
      expect(n.pendingInvitationCount, 2);
      h.reads[0].open();
      await old;
      await drain();
      expect(n.pendingInvitationCount, 2);
    },
  );

  for (final deleting in [false, true]) {
    test(
      'item mutation delete=$deleting: older SSE snapshot reconciles #99 and #1',
      () async {
        await n.fetchAll(silent: true);
        h.rows = [row(99), row(1)];
        h.holdReads = true;
        final old = n.fetchAll(silent: true);
        await h.reads[1].started.future;
        if (deleting) {
          await n.deleteNotification(1);
        } else {
          await n.markAsRead(1);
        }
        h.reads[1].open();
        await old;
        await drain();
        if (h.reads[2].started.isCompleted) await releaseRead(n, h.reads[2]);
        expect(
          n.notifications.map((i) => i.id).toList(),
          deleting ? [99] : [99, 1],
        );
        if (!deleting) expect(n.notifications.last.isRead, true);
        expect(n.unreadCount, 1);
        expect(n.notifications.first.isRead, false);
      },
    );

    test(
      'bulk mutation delete=$deleting: an SSE item created AFTER commit must survive unread',
      () async {
        await n.fetchAll(silent: true);
        final action = deleting ? n.clearAll() : n.markAllAsRead();
        await h.change.started.future;
        h.rows = [row(99), ...h.rows];
        await n.fetchAll(silent: true);
        h.change.open();
        await action;
        await drain();
        final visible = n.notifications
            .map((r) => '${r.id}:${r.isRead}')
            .toList();
        expect(visible, contains('99:false'));
        expect(n.unreadCount, 1);
      },
    );
  }

  for (final serverStatus in ['TODO', 'IN_PROGRESS', 'COMPLETED']) {
    test(
      'failed toggle preserves latest server snapshot: $serverStatus',
      () async {
        await t.fetchAllData(silent: true);
        expect(t.tasks.single.status, 'TODO');
        final put = t.toggleTaskCompleted(t.tasks.single);
        await h.writes[0].started.future;
        h.status = serverStatus;
        h.title = 'new';
        await t.fetchAllData(silent: true);
        expect(t.tasks.single.status, 'COMPLETED');
        expect(t.tasks.single.title, 'new');
        h.writes[0].open();
        expect(await put, false);
        expect(t.tasks.single.title, h.title);
        expect(t.tasks.single.status, h.status);
        expect(t.errorMessage, isNotNull);
      },
    );
  }

  for (final refresh in [false, true]) {
    test(
      'two failed toggles, refresh between=$refresh: must return to TODO',
      () async {
        await t.fetchAllData(silent: true);
        final a = t.toggleTaskCompleted(t.tasks.single);
        await h.writes[0].started.future;
        if (refresh) await t.fetchAllData(silent: true);
        final b = t.toggleTaskCompleted(t.tasks.single);
        await h.writes[1].started.future;
        expect(t.tasks.single.status, 'TODO');
        h.writes[0].open();
        expect(await a, false);
        h.writes[1].open();
        expect(await b, false);
        expect(t.tasks.single.status, h.status);
      },
    );
  }

  test(
    'first toggle succeeds then second fails keeps accepted COMPLETED status',
    () async {
      h.putSuccessPlan = [true, false];
      await t.fetchAllData(silent: true);
      final a = t.toggleTaskCompleted(t.tasks.single);
      await h.writes[0].started.future;
      final b = t.toggleTaskCompleted(t.tasks.single);
      await h.writes[1].started.future;
      h.writes[0].open();
      expect(await a, true);
      expect(t.tasks.single.status, 'TODO');
      h.writes[1].open();
      expect(await b, false);
      expect(t.tasks.single.status, 'COMPLETED');
    },
  );

  test(
    'remember off: inspect active prefs and separate login history',
    () async {
      final a = AuthProvider();
      addTearDown(a.dispose);
      expect(
        await a.login('person@example.invalid', 'placeholder', remember: false),
        true,
      );
      final prefs = await SharedPreferences.getInstance();
      final history = (await AuthService().getLoginHistory()).single;
      final active = [
        ApiConstants.keyEmail,
        ApiConstants.keyToken,
        ApiConstants.keyFullName,
        ApiConstants.keyAvatar,
        ApiConstants.keyPhone,
        ApiConstants.keyAuthProvider,
        ApiConstants.keyHasPassword,
        ApiConstants.keyEmailVerified,
        ApiConstants.keyRoles,
        ApiConstants.keyIsAdmin,
      ].where(prefs.containsKey);
      expect(active, isEmpty);
      expect(history.savedToken, isNull);
      expect(await AuthService().loadSavedSession(), isNull);
      await a.logout(silent: true);
      expect(ApiClient.instance.token == null, true);
    },
  );

  test('logout when local storage throws: clear both UI and outgoing authentication', () async {
    final a = AuthProvider();
    addTearDown(a.dispose);
    expect(
      await a.login('person@example.invalid', 'placeholder', remember: false),
      true,
    );
    expect(ApiClient.instance.token != null, true);
    SharedPreferencesStorePlatform.instance = BrokenRemoval();
    var ioError = false;
    try {
      await a.logout(silent: true);
    } on StateError {
      ioError = true;
    }
    await ApiClient.instance.dio.get('/auth/me');
    expect(ioError, true);
    expect(a.isLoggedIn, false);
    expect(a.isLoggingOut, false);
    expect(h.sawAuthorization, false);
  });

  test('multiline PNG: normalize, decode and compare bytes', () {
    const png =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=';
    final url = ApiConstants.resolveMediaUrl(
      'data:image/png;base64,${png.substring(0, 32)}\r\n  ${png.substring(32)}',
    );
    expect(url, isNotNull);
    expect(decodeSmartBase64Image(url!), orderedEquals(base64Decode(png)));
  });

  test('location sanitizer strips fake labels and logout clears cached coords',
      () async {
    expect(LocationService.sanitizeRealAreaName('Vị trí của bạn'), '');
    expect(LocationService.sanitizeRealAreaName('Đã định vị GPS'), '');
    expect(
      LocationService.sanitizeRealAreaName('Phường Đông Hòa, TP. Dĩ An'),
      'Phường Đông Hòa, TP. Dĩ An',
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      ApiConstants.keyCachedCoords,
      jsonEncode({'lat': 10.88, 'lng': 106.79, 'areaName': 'Đông Hòa'}),
    );
    expect(prefs.containsKey(ApiConstants.keyCachedCoords), true);
    await AuthService().clearSession();
    expect(prefs.containsKey(ApiConstants.keyCachedCoords), false);
  });

  test('resolveMediaUrl strips stale localhost port when baseUrl uses https', () {
    final resolved = ApiConstants.resolveMediaUrl(
      'http://localhost:8085/uploads/avatars/a.png',
      baseUrl: 'https://api.example.com/api',
    );
    expect(resolved, 'https://api.example.com/api/uploads/avatars/a.png');
  });

  testWidgets(
    'SettingsScreen hides Change Password button and requires 5s hold on Settings text for admin dialog',
    (tester) async {
      final auth = AuthProvider();
      final note = NoteProvider();
      final team = TeamProvider();
      addTearDown(auth.dispose);
      addTearDown(note.dispose);
      addTearDown(team.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<TaskProvider>.value(value: t),
            ChangeNotifierProvider<NotificationProvider>.value(value: n),
            ChangeNotifierProvider<NoteProvider>.value(value: note),
            ChangeNotifierProvider<TeamProvider>.value(value: team),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đổi mật khẩu'), findsNothing);
      expect(find.text('Change password'), findsNothing);
      expect(find.text('Hệ thống và kết nối'), findsNothing);
      expect(find.text('System & Connection'), findsNothing);

      final settingsLabel = find.text('Cài đặt');
      expect(settingsLabel, findsOneWidget);

      // Holding for 4s must not open the admin password dialog.
      final gesture = await tester.startGesture(tester.getCenter(settingsLabel));
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Xác thực quản trị'), findsNothing);

      // Holding past 5s must open the admin password dialog for admin@gmail.com.
      await tester.pump(const Duration(seconds: 1, milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('Xác thực quản trị'), findsOneWidget);
      expect(find.textContaining('admin@gmail.com'), findsOneWidget);
    },
  );

  testWidgets(
    'AiAssistantScreen renders friendly chat reply instead of generic error in English mode',
    (tester) async {
      h.parseTaskReply = {
        'isValidTask': false,
        'validationType': 'CHAT',
        'validationMessage':
            'Chào bạn! SmartTask AI rất vui được hỗ trợ bạn. Bạn có công việc gì cần mình xếp lịch hôm nay không?',
      };

      final note = NoteProvider();
      addTearDown(note.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TaskProvider>.value(value: t),
            ChangeNotifierProvider<NoteProvider>.value(value: note),
            ChangeNotifierProvider<NotificationProvider>.value(value: n),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            builder: (_, child) => AppLocaleScope(
              isEnglish: true,
              child: child!,
            ),
            home: const AiAssistantScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'hello ban!');
      await tester.tap(find.text('Analyze with AI'));
      await tester.pumpAndSettle();

      expect(
        find.text('The action could not be completed. Please try again.'),
        findsNothing,
      );
      expect(find.text('SmartTask AI'), findsOneWidget);
      expect(
        find.text(
          'Hello! SmartTask AI is happy to help. What task would you like me to schedule today?',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'TeamWorkspaceScreen Members tab aligns invite card and renders invite code on a single line',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final auth = AuthProvider();
      final team = TeamProvider();
      addTearDown(auth.dispose);
      addTearDown(team.dispose);

      await tester.runAsync(() => team.fetchTeamWorkspaces(silent: true));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<TaskProvider>.value(value: t),
            ChangeNotifierProvider<TeamProvider>.value(value: team),
            ChangeNotifierProvider<NotificationProvider>.value(value: n),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            builder: (_, child) => AppLocaleScope(
              isEnglish: true,
              child: child!,
            ),
            home: TeamWorkspaceScreen(onOpenMenu: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Team'));
      await tester.pumpAndSettle();

      expect(find.text('Invite members & team link'), findsOneWidget);
      expect(find.text('DACN11-648AA8'), findsOneWidget);
      expect(find.text('Default join role'), findsOneWidget);
      expect(find.text('Invite'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  testWidgets(
    'GlassmorphicBottomBar does not throw clamp exception under zero or narrow constraints',
    (tester) async {
      for (final size in [const Size(0, 0), const Size(160, 80)]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: GlassmorphicBottomBar(
                    currentIndex: 0,
                    onTap: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'CalendarScreen auto-scrolls timeline and updates drop slot when dragging near bottom bar',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final ymd =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      h.overrideTasks = [
        {
          'id': 1,
          'workspaceId': 1,
          'title': 'di sieu thi',
          'status': 'TODO',
          'startTime': '${ymd}T08:00:00',
          'endTime': '${ymd}T09:00:00',
          'estimatedDurationMinutes': 60,
        },
      ];
      await tester.runAsync(() => t.fetchAllData(silent: true));

      final auth = AuthProvider();
      final note = NoteProvider();
      final team = TeamProvider();
      addTearDown(auth.dispose);
      addTearDown(note.dispose);
      addTearDown(team.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<TaskProvider>.value(value: t),
            ChangeNotifierProvider<NoteProvider>.value(value: note),
            ChangeNotifierProvider<NotificationProvider>.value(value: n),
            ChangeNotifierProvider<TeamProvider>.value(value: team),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            builder: (_, child) => MediaQuery(
              data: const MediaQueryData(
                size: Size(400, 800),
                padding: EdgeInsets.only(bottom: 120),
              ),
              child: child!,
            ),
            home: const Scaffold(body: CalendarScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollableFinder = find.descendant(
        of: find.byType(CalendarScreen),
        matching: find.byType(SingleChildScrollView),
      );
      final initialScrollable = tester.widget<SingleChildScrollView>(
        scrollableFinder,
      );
      final ctrl = initialScrollable.controller!;

      // Scroll to 08:00 so the 08:00-09:00 task card is near the top of viewport.
      ctrl.jumpTo(8 * 160.0);
      await tester.pump();
      final beforeDragOffset = ctrl.offset;

      final cardFinder = find.text('di sieu thi');
      expect(cardFinder, findsOneWidget);

      final gesture = await tester.startGesture(tester.getCenter(cardFinder));
      // LongPressDraggable delay is 260ms.
      await tester.pump(const Duration(milliseconds: 350));

      // Drag down into the visible bottom hot zone (above the 120px bottom bar overlay).
      await gesture.moveTo(const Offset(220, 640));
      await tester.pump();

      // Hold steady while the 16ms auto-scroll timer scrolls the timeline downward.
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(ctrl.offset, greaterThan(beforeDragOffset + 100));
      expect(find.textContaining('Thả vào '), findsOneWidget);
      // Must have scrolled well past 08:00!
      expect(find.textContaining('Thả vào 08:00'), findsNothing);

      // Release without wiggling the finger: must still drop on the live scrolled slot!
      await gesture.up();
      await tester.pumpAndSettle();

      expect(h.lastPutPayload, isNotNull);
      expect(h.lastPutPayload!['startTime'], isNot('${ymd}T08:00:00'));
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  testWidgets(
    'AutoDismissScaffoldMessenger hides all SnackBars (even with action) after 5 seconds',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          builder: (_, child) => AutoDismissScaffoldMessenger(child: child!),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Column(
                children: [
                  TextButton(
                    onPressed: () {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: const Text('Moved task'),
                          action: SnackBarAction(
                            label: 'Undo',
                            onPressed: () {},
                          ),
                        ),
                      );
                    },
                    child: const Text('WithAction'),
                  ),
                  TextButton(
                    onPressed: () =>
                        showValidationSnackBar(ctx, 'Saved OK', isError: false),
                    child: const Text('Validation'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 1. SnackBar with SnackBarAction must auto-hide after 5s (not persist).
      await tester.tap(find.text('WithAction'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300)); // enter animation
      expect(find.text('Moved task'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4, milliseconds: 500));
      expect(find.text('Moved task'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Moved task'), findsNothing);

      // 2. showValidationSnackBar must also stay visible ~5s and then auto-hide.
      await tester.tap(find.text('Validation'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Saved OK'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4, milliseconds: 500));
      expect(find.text('Saved OK'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Saved OK'), findsNothing);
    },
  );

  testWidgets(
    'showTaskFormModal guards invalid dropdown values and shows location field cleanly on narrow 360px screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      SharedPreferences.setMockInitialValues({});
      final authProvider = AuthProvider();
      final taskProvider = TaskProvider();

      final task = TaskModel(
        title: 'Đi siêu thị mua đồ',
        priority: 'unknown_prio',
        status: 'UNKNOWN_STATUS',
        eisenhowerQuadrant: '',
        startTime: '2026-12-18T13:00:00+07:00',
        endTime: '2026-12-18T14:00:00+07:00',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
            ChangeNotifierProvider<TaskProvider>.value(value: taskProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTaskFormModal(context, task: task),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('task_form_location_field')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'createTask, updateTask, deleteTask and fetchAllData return immediately without blocking on slow /productivity/daily or background sync',
    () async {
      h.overrideTasks = [
        {
          'id': 1,
          'workspaceId': 1,
          'title': 'Existing task',
          'status': 'TODO',
          'eisenhowerQuadrant': 'SCHEDULE',
        },
      ];
      final slowProductivity = Gate();
      h.productivityGate = slowProductivity;

      // Initial load must complete immediately even though /productivity/daily is stuck.
      await t.fetchAllData(silent: false).timeout(const Duration(seconds: 2));
      expect(t.tasks.map((e) => e.title).toList(), ['Existing task']);
      expect(slowProductivity.release.isCompleted, false);

      // Even if the follow-up background GET /tasks is slow, createTask must return
      // immediately after POST /tasks with the created task already visible in state.
      final slowFollowUpSync = Gate();
      h.tasksGetGate = slowFollowUpSync;
      final created = await t
          .createTask(
            const TaskModel(
              workspaceId: 1,
              title: 'AI created task',
              eisenhowerQuadrant: 'DO_FIRST',
            ),
          )
          .timeout(const Duration(seconds: 2));

      expect(created, isNotNull);
      expect(created!.id, isNotNull);
      expect(
        t.tasks.any((task) => task.id == created.id && task.title == 'AI created task'),
        true,
      );
      expect(
        t.eisenhowerMatrix['DO_FIRST']!.any((task) => task.id == created.id),
        true,
      );
      // Task write must NEVER trigger another /productivity/daily Gemini call.
      final prodCallsAfterCreate = h.productivityCalls;

      // Update must also return immediately without waiting for slowFollowUpSync.
      final updated = await t
          .updateTask(
            created.id!,
            created.copyWith(title: 'AI renamed task'),
          )
          .timeout(const Duration(seconds: 2));
      expect(updated?.title, 'AI renamed task');
      expect(
        t.tasks.any((task) => task.id == created.id && task.title == 'AI renamed task'),
        true,
      );

      // Delete must also return immediately and remove the task from both tasks & matrix.
      await t.deleteTask(created.id!).timeout(const Duration(seconds: 2));
      expect(t.tasks.any((task) => task.id == created.id), false);
      expect(
        t.eisenhowerMatrix['DO_FIRST']!.any((task) => task.id == created.id),
        false,
      );
      expect(h.productivityCalls, prodCallsAfterCreate);

      slowFollowUpSync.open();
      slowProductivity.open();
      await drain();
    },
  );
}
