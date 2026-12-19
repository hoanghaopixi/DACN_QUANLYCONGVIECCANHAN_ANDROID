import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/localization/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/note_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/task_provider.dart';
import 'providers/team_provider.dart';
import 'ui/screens/auth/login_screen.dart';
import 'ui/screens/main_shell.dart';
import 'ui/widgets/common/app_animations.dart';
import 'ui/widgets/common/brand_logo.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartTaskApp());
}

class SmartTaskApp extends StatelessWidget {
  const SmartTaskApp({super.key});

  static final ThemeData _lightTheme = AppTheme.lightTheme();
  static final ThemeData _darkTheme = AppTheme.darkTheme();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()..init()),
        ChangeNotifierProvider(
            create: (_) => TaskProvider()..loadLocalSettings()),
        ChangeNotifierProvider(create: (_) => TeamProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => NoteProvider()),
      ],
      child: const _SessionCleanupCoordinator(
        child: _SmartTaskMaterialApp(),
      ),
    );
  }
}

/// Đảm bảo mọi trạng thái dữ liệu người dùng (Tasks, Team, Notifications, Notes & Widgets)
/// đều được dọn sạch ngay lập tức khi đăng xuất chủ động HOẶC khi phiên hết hạn 401.
class _SessionCleanupCoordinator extends StatefulWidget {
  final Widget child;
  const _SessionCleanupCoordinator({required this.child});

  @override
  State<_SessionCleanupCoordinator> createState() =>
      _SessionCleanupCoordinatorState();
}

class _SessionCleanupCoordinatorState extends State<_SessionCleanupCoordinator> {
  StreamSubscription<void>? _sessionClearedSub;
  late final TaskProvider _tasks;
  late bool _isEnglish;

  void _syncNoteWidgetLanguage() {
    final isEnglish = _tasks.isEnglish;
    if (!mounted || _isEnglish == isEnglish) return;
    _isEnglish = isEnglish;
    context.read<NoteProvider>().updateWidgetLanguage(
          isEnglish,
          signedIn: context.read<AuthProvider>().isLoggedIn,
        );
  }

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _tasks = context.read<TaskProvider>();
    _isEnglish = _tasks.isEnglish;
    _tasks.addListener(_syncNoteWidgetLanguage);
    _sessionClearedSub = auth.onSessionCleared.listen((_) {
      if (!mounted) return;
      context.read<TaskProvider>().clearOnLogout();
      context.read<TeamProvider>().clearOnLogout();
      context.read<NotificationProvider>().clearOnLogout();
      context.read<NoteProvider>().clear();
    });
  }

  @override
  void dispose() {
    _tasks.removeListener(_syncNoteWidgetLanguage);
    _sessionClearedSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SmartTaskMaterialApp extends StatelessWidget {
  const _SmartTaskMaterialApp();

  @override
  Widget build(BuildContext context) {
    return Selector<TaskProvider, ({bool isDarkTheme, bool isEnglish})>(
      selector: (_, taskProvider) => (
        isDarkTheme: taskProvider.isDarkTheme,
        isEnglish: taskProvider.isEnglish,
      ),
      builder: (context, appCfg, _) {
        final overlayStyle = appCfg.isDarkTheme
            ? AppTheme.darkOverlayStyle
            : AppTheme.lightOverlayStyle;
        return MaterialApp(
          title: 'SmartTask AI',
          locale: appCfg.isEnglish ? const Locale('en') : const Locale('vi'),
          supportedLocales: const [Locale('vi'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          theme: SmartTaskApp._lightTheme,
          darkTheme: SmartTaskApp._darkTheme,
            themeMode: appCfg.isDarkTheme ? ThemeMode.dark : ThemeMode.light,
            navigatorObservers: [KeyboardDismissNavigatorObserver()],
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlayStyle,
              child: AutoDismissScaffoldMessenger(
                child: AppLocaleScope(
                  isEnglish: appCfg.isEnglish,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
            home: Selector2<
                AuthProvider,
                TaskProvider,
                ({
                  bool initialized,
                  bool isLoggedIn,
                  bool isLoggingOut,
                  bool isEnglish,
                })>(
              selector: (_, auth, tp) => (
                initialized: auth.initialized,
                isLoggedIn: auth.isLoggedIn,
                isLoggingOut: auth.isLoggingOut,
                isEnglish: tp.isEnglish,
              ),
              builder: (context, state, _) {
                final palette = context.palette;
                return Stack(
                  children: [
                    SmoothAnimatedSwitcher(
                      duration: const Duration(milliseconds: 360),
                      child: !state.initialized
                          ? const _SplashScreen(key: ValueKey('splash'))
                          : (state.isLoggedIn
                              ? const MainShell(key: ValueKey('main_shell'))
                              : const LoginScreen(key: ValueKey('login'))),
                    ),
                    if (state.isLoggingOut)
                      Positioned.fill(
                        child: AbsorbPointer(
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                            child: Container(
                              color: Colors.black.withValues(alpha: 0.42),
                              alignment: Alignment.center,
                              child: Container(
                                width: 280,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 24, vertical: 22),
                                decoration: BoxDecoration(
                                  color: palette.glassSurface
                                      .withValues(alpha: 0.96),
                                  borderRadius: BorderRadius.circular(20),
                                  border:
                                      Border.all(color: palette.glassBorder),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.24),
                                      blurRadius: 24,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color: palette.primaryBg,
                                        shape: BoxShape.circle,
                                      ),
                                      padding: const EdgeInsets.all(13),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.8,
                                        color: palette.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      state.isEnglish
                                          ? 'Signing out...'
                                          : 'Đang đăng xuất...',
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      state.isEnglish
                                          ? 'Ending your session securely'
                                          : 'Đang kết thúc phiên làm việc an toàn',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          );
        },
      );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: palette.backgroundGradient),
        child: Center(
          child: StaggeredEntrance(
            index: 0,
            duration: const Duration(milliseconds: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandLogo(
                  variant: BrandLogoVariant.stacked,
                  height: 112,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: palette.primary,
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
