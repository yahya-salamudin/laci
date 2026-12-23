import 'package:flutter/material.dart';

/// Palet warna hangat minimalis (warm cream neo-fintech) untuk aplikasi Laci.
abstract final class LaciColors {
  static const Color background = Color(0xFFF6F1EA);
  static const Color backgroundWarm = Color(0xFFEDE4D8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF2ECE3);
  static const Color surfaceSoft = Color(0xFFFAF6F0);

  static const Color border = Color(0xFFE7DEC9);
  static const Color divider = Color(0xFFEFE8DD);

  static const Color ink = Color(0xFF181715);
  static const Color inkSecondary = Color(0xFF726B62);
  static const Color inkTertiary = Color(0xFF9C9388);

  static const Color positive = Color(0xFF47B04F);
  static const Color positiveSoft = Color(0xFFE6F5E7);
  static const Color positiveDark = Color(0xFF2B7A31);

  static const Color orange = Color(0xFFF49D2A);
  static const Color orangeDeep = Color(0xFFEC6F2D);
  static const Color orangeSoft = Color(0xFFFDF0DD);
  static const Color orangeDark = Color(0xFFB55A16);

  static const Color danger = Color(0xFFD94A38);
  static const Color dangerSoft = Color(0xFFFCEBE8);
  static const Color dangerDark = Color(0xFFAA3224);

  static const Color info = Color(0xFF3E6FB0);
  static const Color infoSoft = Color(0xFFEBF1F8);

  static const Color lavenderSoft = Color(0xFFEDE6F8);
  static const Color peachSoft = Color(0xFFF8E6D8);

  static const LinearGradient warmAccentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF6AC3B), Color(0xFFED712E)],
  );

  static const LinearGradient canvasGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF9F4ED), Color(0xFFF2EBE1)],
  );

  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Color(0x0A181715),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> softShadow = [
    BoxShadow(
      color: Color(0x10181715),
      blurRadius: 10,
      offset: Offset(0, 2),
    ),
  ];
}

/// Helper gaya angka tabular agar nominal rupiah rapi & mudah dibandingkan.
TextStyle laciNumberStyle(
  BuildContext context, {
  double fontSize = 28,
  FontWeight fontWeight = FontWeight.w700,
  Color color = LaciColors.ink,
  double letterSpacing = -0.8,
  double height = 1.15,
}) {
  return TextStyle(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

String formatFriendlyHeaderDate(DateTime date) {
  const days = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
  const months = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];
  final dayName = days[(date.weekday.clamp(1, 7)) - 1];
  final monthName = months[date.month - 1];
  return '$dayName, ${date.day} $monthName';
}

String firstNameOf(String? fullName) {
  final trimmed = (fullName ?? '').trim();
  if (trimmed.isEmpty) return 'Teman';
  return trimmed.split(RegExp(r'\s+')).first;
}

ThemeData buildLaciTheme() {
  const colorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: LaciColors.ink,
    onPrimary: Colors.white,
    primaryContainer: LaciColors.surfaceMuted,
    onPrimaryContainer: LaciColors.ink,
    secondary: LaciColors.orange,
    onSecondary: Colors.white,
    secondaryContainer: LaciColors.orangeSoft,
    onSecondaryContainer: LaciColors.orangeDark,
    tertiary: LaciColors.positive,
    onTertiary: Colors.white,
    tertiaryContainer: LaciColors.positiveSoft,
    onTertiaryContainer: LaciColors.positiveDark,
    error: LaciColors.danger,
    onError: Colors.white,
    errorContainer: LaciColors.dangerSoft,
    onErrorContainer: LaciColors.dangerDark,
    surface: LaciColors.surface,
    onSurface: LaciColors.ink,
    onSurfaceVariant: LaciColors.inkSecondary,
    surfaceContainerLowest: LaciColors.surface,
    surfaceContainerLow: LaciColors.surfaceSoft,
    surfaceContainer: LaciColors.surfaceMuted,
    surfaceContainerHigh: LaciColors.backgroundWarm,
    surfaceContainerHighest: LaciColors.surfaceMuted,
    outline: LaciColors.border,
    outlineVariant: LaciColors.divider,
    shadow: Color(0x14181715),
    scrim: Color(0x66181715),
    inverseSurface: LaciColors.ink,
    onInverseSurface: Colors.white,
    inversePrimary: LaciColors.orange,
  );

  final baseTextTheme = ThemeData.light().textTheme.apply(
        bodyColor: LaciColors.ink,
        displayColor: LaciColors.ink,
      );

  final textTheme = baseTextTheme.copyWith(
    headlineLarge: baseTextTheme.headlineLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.9,
      color: LaciColors.ink,
    ),
    headlineMedium: baseTextTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.7,
      color: LaciColors.ink,
    ),
    titleLarge: baseTextTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      color: LaciColors.ink,
    ),
    titleMedium: baseTextTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
      color: LaciColors.ink,
    ),
    titleSmall: baseTextTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: LaciColors.ink,
    ),
    bodyMedium: baseTextTheme.bodyMedium?.copyWith(
      height: 1.42,
      color: LaciColors.ink,
    ),
    bodySmall: baseTextTheme.bodySmall?.copyWith(
      height: 1.38,
      color: LaciColors.inkSecondary,
    ),
    labelLarge: baseTextTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
      color: LaciColors.ink,
    ),
    labelMedium: baseTextTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
      color: LaciColors.inkSecondary,
    ),
    labelSmall: baseTextTheme.labelSmall?.copyWith(
      color: LaciColors.inkSecondary,
    ),
  );

  final outlineInput = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: LaciColors.border, width: 1),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: LaciColors.background,
    textTheme: textTheme,
    splashColor: LaciColors.ink.withValues(alpha: 0.05),
    highlightColor: LaciColors.ink.withValues(alpha: 0.03),
    dividerTheme: const DividerThemeData(
      color: LaciColors.divider,
      thickness: 1,
      space: 1,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: LaciColors.background,
      foregroundColor: LaciColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: LaciColors.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: LaciColors.border, width: 0.8),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: LaciColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: LaciColors.border, width: 0.8),
      ),
      titleTextStyle: textTheme.titleLarge,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: LaciColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      dragHandleColor: LaciColors.border,
      dragHandleSize: Size(40, 4),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: LaciColors.ink,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: LaciColors.surfaceSoft,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      labelStyle: const TextStyle(color: LaciColors.inkSecondary),
      hintStyle: const TextStyle(color: LaciColors.inkTertiary),
      prefixIconColor: LaciColors.inkSecondary,
      suffixIconColor: LaciColors.inkSecondary,
      border: outlineInput,
      enabledBorder: outlineInput,
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: LaciColors.border.withValues(alpha: 0.6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: LaciColors.ink, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: LaciColors.danger, width: 1.1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: LaciColors.danger, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: LaciColors.ink,
        foregroundColor: Colors.white,
        disabledBackgroundColor: LaciColors.ink.withValues(alpha: 0.25),
        disabledForegroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: LaciColors.surface,
        foregroundColor: LaciColors.ink,
        side: const BorderSide(color: LaciColors.border, width: 1),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: LaciColors.ink,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: LaciColors.ink,
      foregroundColor: Colors.white,
      elevation: 4,
      highlightElevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      extendedTextStyle: const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 14.5,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: LaciColors.surface,
      selectedColor: LaciColors.ink,
      disabledColor: LaciColors.surfaceMuted,
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return BorderSide(
            color: LaciColors.border.withValues(alpha: 0.6),
            width: 0.8,
          );
        }
        if (states.contains(WidgetState.selected)) {
          return const BorderSide(color: LaciColors.ink, width: 0.9);
        }
        return const BorderSide(color: LaciColors.border, width: 0.9);
      }),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      labelStyle: const TextStyle(
        color: LaciColors.ink,
        fontWeight: FontWeight.w500,
        fontSize: 13,
      ),
      secondaryLabelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      checkmarkColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      iconTheme: const IconThemeData(color: LaciColors.ink, size: 16),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return LaciColors.surface;
          }
          return LaciColors.surfaceMuted;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return LaciColors.ink;
          }
          return LaciColors.inkSecondary;
        }),
        side: const WidgetStatePropertyAll(
          BorderSide(color: LaciColors.border, width: 0.8),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: LaciColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 70,
      indicatorColor: LaciColors.ink,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const IconThemeData(color: Colors.white, size: 22);
        }
        return const IconThemeData(color: LaciColors.inkSecondary, size: 22);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: LaciColors.ink,
          );
        }
        return const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: LaciColors.inkSecondary,
        );
      }),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: LaciColors.ink,
      linearTrackColor: LaciColors.surfaceMuted,
      linearMinHeight: 6,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: LaciColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: const Color(0x1F181715),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: LaciColors.border, width: 0.8),
      ),
    ),
  );
}
