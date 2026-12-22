import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_strings.dart';
import '../../data/services/home_widget_sync_service.dart';
import '../../data/services/realtime_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/note_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/team_provider.dart';
import '../widgets/common/app_animations.dart';
import '../widgets/common/app_background.dart';
import '../widgets/common/glassmorphic_bottom_bar.dart';
import '../widgets/task/task_form_modal.dart';
import 'ai/ai_assistant_screen.dart';
import 'ai/team_assistant_screen.dart';
import 'analytics/analytics_screen.dart';
import 'calendar/calendar_screen.dart';
import 'notes/notes_screen.dart';
import 'settings/settings_screen.dart';
import 'tasks/tasks_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  late final PageController _pageController;
  final ValueNotifier<double> _pagePosition = ValueNotifier<double>(0.0);
  StreamSubscription<String>? _widgetRouteSub;
  StreamSubscription<RealtimeSyncEvent>? _realtimeSub;
  final Map<String, Timer> _realtimeDebounce = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageController = PageController(initialPage: _currentIndex);
    _pageController.addListener(_onPageScroll);

    HomeWidgetSyncService.ensureInitialized();
    _widgetRouteSub =
        HomeWidgetSyncService.routeStream.listen(_handleWidgetRoute);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final tp = context.read<TaskProvider>();
      final np = context.read<NotificationProvider>();
      final team = context.read<TeamProvider>();

      tp.fetchAllData().then((_) {
        if (!mounted) return;
        final wsId = tp.selectedWorkspaceId;
        context.read<NoteProvider>().fetchNotes(
              workspaceId: wsId,
              workspaceName: tp.findWorkspaceById(wsId)?.name,
            );
      });
      np.fetchAll(evaluate: true);
      team.fetchTeamWorkspaces(silent: true);

      // Event-driven Realtime Sync (Server-Sent Events) thay cho vòng lặp polling
      RealtimeService.instance.start();
      _realtimeSub?.cancel();
      _realtimeSub = RealtimeService.instance.events.listen(_handleRealtimeEvent);

      final initialRoute = await HomeWidgetSyncService.consumeInitialRoute();
      if (mounted && initialRoute != null) {
        _handleWidgetRoute(initialRoute);
      }
    });
  }

  void _onPageScroll() {
    if (!_pageController.hasClients) return;
    final page = _pageController.page;
    if (page != null && (_pagePosition.value - page).abs() > 0.0005) {
      _pagePosition.value = page;
    }
  }

  void _selectTab(int index) {
    if (index < 0 || index > 4) return;
    dismissKeyboard(context);
    if (_currentIndex != index) {
      setState(() => _currentIndex = index);
    }
    if (_pageController.hasClients) {
      final distance = (_pagePosition.value - index).abs();
      final durationMs = (240 + distance * 45).clamp(240, 380).round();
      _pageController.animateToPage(
        index,
        duration: Duration(milliseconds: durationMs),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pagePosition.value = index.toDouble();
    }
  }

  void _handleWidgetRoute(String route) {
    if (!mounted) return;
    if (route.startsWith('note:')) {
      final id = int.tryParse(route.substring(5));
      _selectTab(3);
      if (id != null && id > 0) {
        context.read<NoteProvider>().requestOpenNoteFromWidget(id);
      }
      return;
    }
    switch (route) {
      case 'tasks':
        _selectTab(1);
        break;
      case 'calendar':
        _selectTab(0);
        break;
      case 'notes':
        _selectTab(3);
        break;
      case 'add_note':
        _selectTab(3);
        context.read<NoteProvider>().requestCreateNoteFromWidget();
        break;
      case 'add_task':
        _selectTab(0);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            showTaskFormModal(context, initialDate: DateTime.now());
          }
        });
        break;
      case 'analytics':
        pushSmoothPage(context, const AnalyticsScreen());
        break;
    }
  }

  void _handleRealtimeEvent(RealtimeSyncEvent event) {
    if (!mounted) return;
    void debounce(String key, VoidCallback action) {
      _realtimeDebounce[key]?.cancel();
      _realtimeDebounce[key] = Timer(const Duration(milliseconds: 250), () {
        _realtimeDebounce.remove(key);
        if (mounted) action();
      });
    }

    switch (event.domain) {
      case 'TASKS':
        debounce('tasks', () {
          context.read<TaskProvider>().refreshTasksOnly();
        });
        break;
      case 'HABITS':
        debounce('tasks', () {
          context.read<TaskProvider>().refreshTasksOnly(includeHabitLogs: true);
        });
        break;
      case 'CATEGORIES':
      case 'WORKSPACES':
      case 'PREFERENCES':
      case 'TIME_SLOTS':
        debounce('tasks', () {
          context.read<TaskProvider>().fetchAllData(silent: true);
        });
        break;
      case 'TEAM':
        debounce('team', () {
          // The workspace refresh also fetches issues for the resolved team.
          context.read<TeamProvider>().fetchTeamWorkspaces(silent: true);
        });
        break;
      case 'NOTES':
        debounce('notes', () {
          final wsId = context.read<TaskProvider>().selectedWorkspaceId;
          context.read<NoteProvider>().fetchNotes(workspaceId: wsId);
        });
        break;
      case 'NOTIFICATIONS':
        debounce('notifications', () {
          context
              .read<NotificationProvider>()
              .fetchAll(evaluate: false, silent: true);
        });
        break;
      case 'SHARES':
        debounce('shares', () {
          context
              .read<NotificationProvider>()
              .fetchAll(evaluate: false, silent: true);
          context.read<TaskProvider>().fetchAllData(silent: true);
        });
        break;
      case 'PROFILE':
        debounce('profile', () {
          context.read<AuthProvider>().refreshProfile();
        });
        break;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Android OS thường đóng socket nền khi app ngủ -> reconnect SSE + đồng bộ nhẹ
      RealtimeService.instance.stop();
      RealtimeService.instance.start();
      context.read<TaskProvider>().fetchAllData(silent: true);
      context.read<NotificationProvider>().fetchAll(evaluate: false, silent: true);
      context.read<TeamProvider>().fetchTeamWorkspaces(silent: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _realtimeSub?.cancel();
    for (final t in _realtimeDebounce.values) {
      t.cancel();
    }
    _realtimeDebounce.clear();
    RealtimeService.instance.stop();
    _widgetRouteSub?.cancel();
    _pageController.removeListener(_onPageScroll);
    _pageController.dispose();
    _pagePosition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = context.isEn;
    final mq = MediaQuery.of(context);
    final viewInsetsBottom = mq.viewInsets.bottom;
    final keyboardOpen = viewInsetsBottom > 0;
    // Use viewPadding.bottom so the resting bottom bar clearance never snaps
    // while Android animates the IME up or down.
    final sysBottom = mq.viewPadding.bottom;
    const double navBarVisualHeight = 78.0; // 68px bar + 10px bottom margin
    final restingNavClearance = sysBottom + navBarVisualHeight;
    final effectiveBottomPadding =
        (restingNavClearance - viewInsetsBottom).clamp(0.0, restingNavClearance);
    final barHideProgress = restingNavClearance > 0
        ? (viewInsetsBottom / restingNavClearance).clamp(0.0, 1.0)
        : 0.0;
    final snackBarNavClearance = keyboardOpen ? 0.0 : navBarVisualHeight;
    final baseTheme = Theme.of(context);

    return AppBackground(
      child: BottomNavInsetScope(
        bottomNavClearance: snackBarNavClearance,
        child: Theme(
          data: baseTheme.copyWith(
            snackBarTheme: baseTheme.snackBarTheme.copyWith(
              behavior: SnackBarBehavior.floating,
              insetPadding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                14 + snackBarNavClearance,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            resizeToAvoidBottomInset: true,
            body: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Builder(
                  builder: (bodyContext) {
                    final bodyMq = MediaQuery.of(bodyContext);
                    return MediaQuery(
                      data: bodyMq.copyWith(
                        padding: bodyMq.padding.copyWith(
                          bottom: effectiveBottomPadding,
                        ),
                      ),
                      child: KeyboardVisibilityScope(
                        isKeyboardOpen: keyboardOpen,
                        child: PageView(
                          controller: _pageController,
                          physics: const BouncingScrollPhysics(),
                          onPageChanged: (index) {
                            dismissKeyboard(context);
                            if (_currentIndex != index) {
                              setState(() => _currentIndex = index);
                            }
                          },
                          children: const [
                            _KeepAliveTab(child: CalendarScreen()),
                            _KeepAliveTab(child: TasksScreen()),
                            _KeepAliveTab(child: _AssistantTab()),
                            _KeepAliveTab(child: NotesScreen()),
                            _KeepAliveTab(child: SettingsScreen()),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: -viewInsetsBottom,
                  child: IgnorePointer(
                    ignoring: keyboardOpen,
                    child: MediaQuery(
                      data: mq.copyWith(
                        padding: mq.padding.copyWith(bottom: sysBottom),
                      ),
                      child: Opacity(
                        opacity: (1.0 - barHideProgress * 1.35).clamp(0.0, 1.0),
                        child: GlassmorphicBottomBar(
                          currentIndex: _currentIndex,
                          pagePosition: _pagePosition,
                          isEnglish: isEnglish,
                          onTap: _selectTab,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AssistantTab extends StatelessWidget {
  const _AssistantTab();

  @override
  Widget build(BuildContext context) {
    final teamMode = context.select<TeamProvider, bool>((t) => t.isTeamMode);
    if (!teamMode) return const AiAssistantScreen();
    final workspace = context.select((TeamProvider t) => t.activeWorkspace);
    return TeamAssistantScreen(key: ValueKey(workspace?.id), workspace: workspace);
  }
}

class _KeepAliveTab extends StatefulWidget {
  final Widget child;
  const _KeepAliveTab({required this.child});

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
