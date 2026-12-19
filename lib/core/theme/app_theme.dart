import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../ui/widgets/common/app_animations.dart';

class AppColors {
  // Nordic Slate & Sage (Đồng bộ 100% Web Light & Dark CSS tokens)
  static const Color sagePrimaryLight = Color(0xFF426C67);
  static const Color sageDarkLight = Color(0xFF345954);
  static const Color sageLight = Color(0xFF8BAAA4);
  static const Color sageBgLight = Color(0xFFE3EEEC);
  static const Color sageSurfaceLight = Color(0xFFF1F6F5);

  static const Color sagePrimaryDark = Color(0xFF9ABAB4);
  static const Color sageDarkThemeDark = Color(0xFF7B9E98);
  static const Color sageBgDark = Color(0xFF223539);
  static const Color sageSurfaceDark = Color(0xFF1B2834);
  static const Color onSageDark = Color(0xFF17252A);

  // Alias giữ tương thích các widget cũ, trỏ về hệ Sage chủ đạo của Web
  static const Color emeraldPrimary = sagePrimaryLight;
  static const Color emeraldDark = sageDarkLight;
  static const Color emeraldLight = sageLight;
  static const Color mintAccent = sagePrimaryDark;
  static const Color limeHighlight = Color(0xFFA3E635);

  // Màu Danh mục chuẩn Web (Nordic)
  static const Color catStudy = Color(0xFF527CA0);
  static const Color catWork = Color(0xFF74678D);
  static const Color catHealth = Color(0xFF4F806B);
  static const Color catEnt = Color(0xFFA47743);

  // Màu Trạng thái & Ngữ nghĩa (Base / Fill)
  static const Color statusSuccess = Color(0xFF10B981);
  static const Color statusRose = Color(0xFFEF4444);
  static const Color statusAmber = Color(0xFFF59E0B);
  static const Color statusCyan = Color(0xFF527CA0);
  static const Color statusPurple = Color(0xFF74678D);

  // Màu nút hành động nguy hiểm (nền đỏ đặc luôn đi kèm chữ trắng -> WCAG AA 4.8:1)
  static const Color dangerFill = Color(0xFFDC2626);

  // Màu Trạng thái thích ứng độ tương phản cao (WCAG AA >= 4.8:1 trên cả Light & Dark)
  static const Color lightSuccess = Color(0xFF046C4E);
  static const Color lightWarning = Color(0xFF9A4306);
  static const Color lightDanger = Color(0xFFC81E1E);
  static const Color lightInfo = Color(0xFF2B5B84);
  static const Color lightPurple = Color(0xFF5D478B);

  static const Color darkSuccess = Color(0xFF34D399);
  static const Color darkWarning = Color(0xFFFBBF24);
  static const Color darkDanger = Color(0xFFF87171);
  static const Color darkInfo = Color(0xFF7CB7EA);
  static const Color darkPurple = Color(0xFFC0ACEB);

  // Dark Mode Palette (Web [data-theme='dark'])
  static const Color darkBgTop = Color(0xFF151D28);
  static const Color darkBgMid = Color(0xFF111822);
  static const Color darkBgBot = Color(0xFF151D28);
  static const Color darkGlassSurface = Color(0xFF202B38);
  static const Color darkGlassCardBg = Color(0xFF202B38);
  static const Color darkGlassBorder = Color(0xFF364555);
  static const Color darkBorderLight = Color(0xFF2B3948);
  static const Color darkTextPrimary = Color(0xFFEAF0F6);
  static const Color darkTextSecondary = Color(0xFFBAC8D6);
  static const Color darkTextTertiary = Color(0xFF9AAABC);

  // Light Mode Palette (Web :root Nordic Slate)
  static const Color lightBgTop = Color(0xFFEDF2F6);
  static const Color lightBgMid = Color(0xFFE3E9EF);
  static const Color lightBgBot = Color(0xFFEDF2F6);
  static const Color lightGlassSurface = Color(0xFFF8FAFC);
  static const Color lightGlassCardBg = Color(0xFFF8FAFC);
  static const Color lightGlassBorder = Color(0xFFD5DEE7);
  static const Color lightBorderLight = Color(0xFFE3E9EF);
  static const Color lightTextPrimary = Color(0xFF1E2936);
  static const Color lightTextSecondary = Color(0xFF47586A);
  static const Color lightTextTertiary = Color(0xFF56687A);
}

@immutable
class SmartTaskPalette extends ThemeExtension<SmartTaskPalette> {
  final Color bgTop;
  final Color bgMid;
  final Color bgBot;
  final Color glassSurface;
  final Color glassCardBg;
  final Color glassBorder;
  final Color borderLight;
  final Color glassBorderActive;
  final Color primary;
  final Color primaryDark;
  final Color primaryLight;
  final Color onPrimary;
  final Color primaryBg;
  final Color primarySurface;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;
  final Color purple;
  final bool isDark;

  const SmartTaskPalette({
    required this.bgTop,
    required this.bgMid,
    required this.bgBot,
    required this.glassSurface,
    required this.glassCardBg,
    required this.glassBorder,
    required this.borderLight,
    required this.glassBorderActive,
    required this.primary,
    required this.primaryDark,
    required this.primaryLight,
    required this.onPrimary,
    required this.primaryBg,
    required this.primarySurface,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.purple,
    required this.isDark,
  });

  static const SmartTaskPalette dark = SmartTaskPalette(
    bgTop: AppColors.darkBgTop,
    bgMid: AppColors.darkBgMid,
    bgBot: AppColors.darkBgBot,
    glassSurface: AppColors.darkGlassSurface,
    glassCardBg: AppColors.darkGlassCardBg,
    glassBorder: AppColors.darkGlassBorder,
    borderLight: AppColors.darkBorderLight,
    glassBorderActive: AppColors.sagePrimaryDark,
    primary: AppColors.sagePrimaryDark,
    primaryDark: AppColors.sageDarkThemeDark,
    primaryLight: AppColors.sageLight,
    onPrimary: AppColors.onSageDark,
    primaryBg: AppColors.sageBgDark,
    primarySurface: AppColors.sageSurfaceDark,
    textPrimary: AppColors.darkTextPrimary,
    textSecondary: AppColors.darkTextSecondary,
    textTertiary: AppColors.darkTextTertiary,
    success: AppColors.darkSuccess,
    warning: AppColors.darkWarning,
    danger: AppColors.darkDanger,
    info: AppColors.darkInfo,
    purple: AppColors.darkPurple,
    isDark: true,
  );

  static const SmartTaskPalette light = SmartTaskPalette(
    bgTop: AppColors.lightBgTop,
    bgMid: AppColors.lightBgMid,
    bgBot: AppColors.lightBgBot,
    glassSurface: AppColors.lightGlassSurface,
    glassCardBg: AppColors.lightGlassCardBg,
    glassBorder: AppColors.lightGlassBorder,
    borderLight: AppColors.lightBorderLight,
    glassBorderActive: AppColors.sagePrimaryLight,
    primary: AppColors.sagePrimaryLight,
    primaryDark: AppColors.sageDarkLight,
    primaryLight: AppColors.sageLight,
    onPrimary: Colors.white,
    primaryBg: AppColors.sageBgLight,
    primarySurface: AppColors.sageSurfaceLight,
    textPrimary: AppColors.lightTextPrimary,
    textSecondary: AppColors.lightTextSecondary,
    textTertiary: AppColors.lightTextTertiary,
    success: AppColors.lightSuccess,
    warning: AppColors.lightWarning,
    danger: AppColors.lightDanger,
    info: AppColors.lightInfo,
    purple: AppColors.lightPurple,
    isDark: false,
  );

  LinearGradient get backgroundGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [bgTop, bgMid, bgBot],
      );

  /// Tính tỷ lệ tương phản WCAG 2.1 giữa hai màu (thang 1.0 – 21.0).
  static double contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final lighter = la > lb ? la : lb;
    final darker = la > lb ? lb : la;
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Tự động chọn màu chữ/icon tương phản tốt nhất (Trắng hoặc Đen) đặt lên nền màu [background].
  static Color onColor(Color background) {
    final whiteCr = contrastRatio(Colors.white, background);
    final blackCr = contrastRatio(Colors.black, background);
    return whiteCr >= blackCr ? Colors.white : Colors.black;
  }

  /// Bảo đảm mọi màu nhấn / màu danh mục động luôn đạt chuẩn tương phản dễ đọc (>= [minContrast])
  /// khi dùng làm màu chữ hoặc icon trên bề mặt Light/Dark hiện tại.
  Color readableAccent(
    Color color, {
    Color? surface,
    double minContrast = 4.6,
  }) {
    final bg = surface ?? glassSurface;
    if (contrastRatio(color, bg) >= minContrast) return color;

    final darkBg = bg.computeLuminance() < 0.35;
    final hsl = HSLColor.fromColor(color);
    double lightness = hsl.lightness;

    for (int i = 0; i < 24; i++) {
      lightness = darkBg
          ? (lightness + 0.04).clamp(0.0, 0.94)
          : (lightness - 0.04).clamp(0.14, 1.0);
      final candidate = hsl.withLightness(lightness).toColor();
      if (contrastRatio(candidate, bg) >= minContrast) {
        return candidate;
      }
    }
    return darkBg ? textPrimary : AppColors.lightTextPrimary;
  }

  @override
  SmartTaskPalette copyWith({
    Color? bgTop,
    Color? bgMid,
    Color? bgBot,
    Color? glassSurface,
    Color? glassCardBg,
    Color? glassBorder,
    Color? borderLight,
    Color? glassBorderActive,
    Color? primary,
    Color? primaryDark,
    Color? primaryLight,
    Color? onPrimary,
    Color? primaryBg,
    Color? primarySurface,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? purple,
    bool? isDark,
  }) {
    return SmartTaskPalette(
      bgTop: bgTop ?? this.bgTop,
      bgMid: bgMid ?? this.bgMid,
      bgBot: bgBot ?? this.bgBot,
      glassSurface: glassSurface ?? this.glassSurface,
      glassCardBg: glassCardBg ?? this.glassCardBg,
      glassBorder: glassBorder ?? this.glassBorder,
      borderLight: borderLight ?? this.borderLight,
      glassBorderActive: glassBorderActive ?? this.glassBorderActive,
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      primaryLight: primaryLight ?? this.primaryLight,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryBg: primaryBg ?? this.primaryBg,
      primarySurface: primarySurface ?? this.primarySurface,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      purple: purple ?? this.purple,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  SmartTaskPalette lerp(ThemeExtension<SmartTaskPalette>? other, double t) {
    if (other is! SmartTaskPalette) return this;
    return SmartTaskPalette(
      bgTop: Color.lerp(bgTop, other.bgTop, t)!,
      bgMid: Color.lerp(bgMid, other.bgMid, t)!,
      bgBot: Color.lerp(bgBot, other.bgBot, t)!,
      glassSurface: Color.lerp(glassSurface, other.glassSurface, t)!,
      glassCardBg: Color.lerp(glassCardBg, other.glassCardBg, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      borderLight: Color.lerp(borderLight, other.borderLight, t)!,
      glassBorderActive:
          Color.lerp(glassBorderActive, other.glassBorderActive, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t)!,
      primaryLight: Color.lerp(primaryLight, other.primaryLight, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryBg: Color.lerp(primaryBg, other.primaryBg, t)!,
      primarySurface: Color.lerp(primarySurface, other.primarySurface, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      info: Color.lerp(info, other.info, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension SmartTaskThemeContext on BuildContext {
  SmartTaskPalette get palette =>
      Theme.of(this).extension<SmartTaskPalette>() ?? SmartTaskPalette.light;
}

class AppTheme {
  static const SystemUiOverlayStyle lightOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );

  static const SystemUiOverlayStyle darkOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  static const PageTransitionsTheme _pageTransitionsTheme =
      PageTransitionsTheme(
    builders: {
      TargetPlatform.android: SmartTaskPageTransitionsBuilder(),
      TargetPlatform.iOS: SmartTaskPageTransitionsBuilder(),
      TargetPlatform.linux: SmartTaskPageTransitionsBuilder(),
      TargetPlatform.macOS: SmartTaskPageTransitionsBuilder(),
      TargetPlatform.windows: SmartTaskPageTransitionsBuilder(),
      TargetPlatform.fuchsia: SmartTaskPageTransitionsBuilder(),
    },
  );

  static ThemeData lightTheme() {
    const scheme = ColorScheme.light(
      primary: AppColors.sagePrimaryLight,
      onPrimary: Colors.white,
      primaryContainer: AppColors.sageBgLight,
      onPrimaryContainer: AppColors.lightTextPrimary,
      secondary: AppColors.sageDarkLight,
      onSecondary: Colors.white,
      surface: AppColors.lightGlassSurface,
      onSurface: AppColors.lightTextPrimary,
      onSurfaceVariant: AppColors.lightTextSecondary,
      outline: AppColors.lightGlassBorder,
      outlineVariant: AppColors.lightBorderLight,
      error: AppColors.lightDanger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      pageTransitionsTheme: _pageTransitionsTheme,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.lightBgBot,
      dividerColor: AppColors.lightBorderLight,
      extensions: const [SmartTaskPalette.light],
      textTheme: const TextTheme(
        titleLarge: TextStyle(color: AppColors.lightTextPrimary),
        titleMedium: TextStyle(color: AppColors.lightTextPrimary),
        titleSmall: TextStyle(color: AppColors.lightTextPrimary),
        bodyLarge: TextStyle(color: AppColors.lightTextPrimary),
        bodyMedium: TextStyle(color: AppColors.lightTextPrimary),
        bodySmall: TextStyle(color: AppColors.lightTextSecondary),
        labelLarge: TextStyle(color: AppColors.lightTextPrimary),
        labelMedium: TextStyle(color: AppColors.lightTextSecondary),
        labelSmall: TextStyle(color: AppColors.lightTextSecondary),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.lightTextPrimary,
        systemOverlayStyle: lightOverlayStyle,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.lightGlassSurface,
        titleTextStyle: const TextStyle(
          color: AppColors.lightTextPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: const TextStyle(
          color: AppColors.lightTextSecondary,
          fontSize: 14,
          height: 1.45,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.lightGlassBorder),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.lightGlassSurface,
        textStyle: const TextStyle(
          color: AppColors.lightTextPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.lightGlassBorder),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.lightGlassSurface,
        selectedColor: AppColors.sagePrimaryLight.withValues(alpha: 0.16),
        disabledColor: AppColors.lightBgMid,
        checkmarkColor: AppColors.sagePrimaryLight,
        side: const BorderSide(color: AppColors.lightGlassBorder),
        labelStyle: const TextStyle(
          color: AppColors.lightTextPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: AppColors.sagePrimaryLight,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.sagePrimaryLight;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(Colors.white),
        side: const BorderSide(
          color: AppColors.lightTextSecondary,
          width: 1.7,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.sagePrimaryLight,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 42),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.sagePrimaryLight,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.sagePrimaryLight,
        foregroundColor: Colors.white,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.sagePrimaryLight,
          minimumSize: const Size(0, 42),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: const BorderSide(color: AppColors.lightGlassBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.lightTextTertiary.withValues(alpha: 0.45);
          }
          return Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.lightGlassBorder.withValues(alpha: 0.5);
          }
          if (states.contains(WidgetState.selected)) {
            return AppColors.sagePrimaryLight;
          }
          return AppColors.lightTextTertiary.withValues(alpha: 0.25);
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return AppColors.lightGlassBorder;
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightGlassSurface,
        hintStyle: const TextStyle(color: AppColors.lightTextTertiary),
        labelStyle: const TextStyle(color: AppColors.lightTextSecondary),
        floatingLabelStyle: const TextStyle(
          color: AppColors.sagePrimaryLight,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: AppColors.lightTextSecondary,
        suffixIconColor: AppColors.lightTextSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.lightGlassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.lightGlassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: AppColors.sagePrimaryLight, width: 1.5),
        ),
      ),
    );
  }

  static ThemeData darkTheme() {
    const scheme = ColorScheme.dark(
      primary: AppColors.sagePrimaryDark,
      onPrimary: AppColors.onSageDark,
      primaryContainer: AppColors.sageBgDark,
      onPrimaryContainer: AppColors.darkTextPrimary,
      secondary: AppColors.sageDarkThemeDark,
      onSecondary: AppColors.onSageDark,
      surface: AppColors.darkGlassSurface,
      onSurface: AppColors.darkTextPrimary,
      onSurfaceVariant: AppColors.darkTextSecondary,
      outline: AppColors.darkGlassBorder,
      outlineVariant: AppColors.darkBorderLight,
      error: AppColors.darkDanger,
      onError: AppColors.onSageDark,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      pageTransitionsTheme: _pageTransitionsTheme,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.darkBgBot,
      dividerColor: AppColors.darkBorderLight,
      extensions: const [SmartTaskPalette.dark],
      textTheme: const TextTheme(
        titleLarge: TextStyle(color: AppColors.darkTextPrimary),
        titleMedium: TextStyle(color: AppColors.darkTextPrimary),
        titleSmall: TextStyle(color: AppColors.darkTextPrimary),
        bodyLarge: TextStyle(color: AppColors.darkTextPrimary),
        bodyMedium: TextStyle(color: AppColors.darkTextPrimary),
        bodySmall: TextStyle(color: AppColors.darkTextSecondary),
        labelLarge: TextStyle(color: AppColors.darkTextPrimary),
        labelMedium: TextStyle(color: AppColors.darkTextSecondary),
        labelSmall: TextStyle(color: AppColors.darkTextSecondary),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.darkTextPrimary,
        systemOverlayStyle: darkOverlayStyle,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkGlassSurface,
        titleTextStyle: const TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: const TextStyle(
          color: AppColors.darkTextSecondary,
          fontSize: 14,
          height: 1.45,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.darkGlassBorder),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.darkGlassSurface,
        textStyle: const TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.darkGlassBorder),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.darkGlassSurface,
        selectedColor: AppColors.sagePrimaryDark.withValues(alpha: 0.20),
        disabledColor: AppColors.darkBgMid,
        checkmarkColor: AppColors.sagePrimaryDark,
        side: const BorderSide(color: AppColors.darkGlassBorder),
        labelStyle: const TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: AppColors.sagePrimaryDark,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.sagePrimaryDark;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(AppColors.onSageDark),
        side: const BorderSide(
          color: AppColors.darkTextSecondary,
          width: 1.7,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.sagePrimaryDark,
          foregroundColor: AppColors.onSageDark,
          minimumSize: const Size(0, 42),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.sagePrimaryDark,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.sagePrimaryDark,
        foregroundColor: AppColors.onSageDark,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.sagePrimaryDark,
          minimumSize: const Size(0, 42),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: const BorderSide(color: AppColors.darkGlassBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.darkTextSecondary.withValues(alpha: 0.45);
          }
          if (states.contains(WidgetState.selected)) {
            return AppColors.onSageDark;
          }
          return const Color(0xFFE2E8F0);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.darkGlassBorder.withValues(alpha: 0.45);
          }
          if (states.contains(WidgetState.selected)) {
            return AppColors.sagePrimaryDark;
          }
          return Colors.white.withValues(alpha: 0.14);
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return AppColors.darkGlassBorder;
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkGlassSurface,
        hintStyle: const TextStyle(color: AppColors.darkTextTertiary),
        labelStyle: const TextStyle(color: AppColors.darkTextSecondary),
        floatingLabelStyle: const TextStyle(
          color: AppColors.sagePrimaryDark,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: AppColors.darkTextSecondary,
        suffixIconColor: AppColors.darkTextSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.darkGlassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.darkGlassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: AppColors.sagePrimaryDark, width: 1.5),
        ),
      ),
    );
  }

  static Color parseHexColor(String? hex,
      {Color fallback = AppColors.sagePrimaryLight}) {
    if (hex == null || hex.trim().isEmpty) return fallback;
    try {
      var clean = hex.trim().replaceAll('#', '');
      if (clean.length == 6) clean = 'FF$clean';
      return Color(int.parse(clean, radix: 16));
    } catch (_) {
      return fallback;
    }
  }
}
