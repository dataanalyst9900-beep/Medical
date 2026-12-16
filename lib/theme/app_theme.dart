import 'package:material_ui/material_ui.dart';

/// The app's whole colour palette. Calm, light neutrals with one teal accent.
class AppColors {
  static const bg = Color(0xFFF5F6F4); // warm off-white page
  static const surface = Colors.white; // cards and fields
  static const line = Color(0xFFE5E9E7); // hairline borders
  static const lineStrong = Color(0xFFD3DAD7);
  static const ink = Color(0xFF14211F); // main text
  static const muted = Color(0xFF596663); // secondary text (passes 4.5:1 on white and bg)
  static const teal = Color(0xFF0B7A6D); // brand accent, buttons
  static const tealDark = Color(0xFF075A50); // totals, pressed states
  static const tealSoft = Color(0xFFE3F1EE); // soft fills behind teal icons
  static const tealSofter = Color(0xFFF0F7F5);
  static const danger = Color(0xFFB3362E);
  static const dangerSoft = Color(0xFFFBECEA);
  static const amber = Color(0xFF855600);
  static const amberSoft = Color(0xFFFFF3DC);
  static const toast = Color(0xFF1C2A28);

  // "Adding a medicine" uses a warm amber family, so it never looks like the
  // teal bill and Generate Bill.
  static const add = Color(0xFFB45309); // buttons (white text passes 4.5:1)
  static const addDark = Color(0xFF8A3F06); // text on soft amber
  static const addSoft = Color(0xFFFFF4E3); // card and bar background
  static const addLine = Color(0xFFF3C98B); // borders
}

class AppRadius {
  static const card = 22.0;
  static const field = 18.0;
  static const button = 18.0;
  static const sheet = 28.0;
}

class AppSpace {
  static const page = 20.0;
}

const softShadow = [
  BoxShadow(color: Color(0x0A14211F), blurRadius: 14, offset: Offset(0, 3)),
  BoxShadow(color: Color(0x0614211F), blurRadius: 2, offset: Offset(0, 1)),
];

const tabular = [FontFeature.tabularFigures()];

/// Text styles used across every screen so hierarchy stays consistent.
class AppText {
  static const _f = 'Figtree';
  static const hero = TextStyle(
    fontFamily: _f,
    fontSize: 30,
    height: 1.15,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
    letterSpacing: -0.6,
  );
  static const title = TextStyle(
    fontFamily: _f,
    fontSize: 22,
    height: 1.2,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
    letterSpacing: -0.3,
  );
  static const section = TextStyle(fontFamily: _f, fontSize: 17, height: 1.25, fontWeight: FontWeight.w700, color: AppColors.ink);
  static const body = TextStyle(fontFamily: _f, fontSize: 16, height: 1.35, fontWeight: FontWeight.w500, color: AppColors.ink);
  static const bodyStrong = TextStyle(fontFamily: _f, fontSize: 16, height: 1.3, fontWeight: FontWeight.w700, color: AppColors.ink);
  static const secondary = TextStyle(fontFamily: _f, fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w500, color: AppColors.muted);
  static const label = TextStyle(
    fontFamily: _f,
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: AppColors.muted,
    letterSpacing: 0.1,
  );
  static const money = TextStyle(fontFamily: _f, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink, fontFeatures: tabular);
  static const bigMoney = TextStyle(
    fontFamily: _f,
    fontSize: 30,
    height: 1.1,
    fontWeight: FontWeight.w800,
    color: AppColors.tealDark,
    letterSpacing: -0.5,
    fontFeatures: tabular,
  );
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.teal).copyWith(
    primary: AppColors.teal,
    onPrimary: Colors.white,
    secondary: AppColors.teal,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    error: AppColors.danger,
    surfaceTint: Colors.transparent,
  );
  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.field),
    borderSide: const BorderSide(color: AppColors.lineStrong, width: 1.4),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Figtree',
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    splashFactory: InkSparkle.splashFactory,
    textTheme: const TextTheme(
      bodyLarge: AppText.body,
      bodyMedium: AppText.body,
      titleLarge: AppText.title,
      titleMedium: AppText.section,
      labelLarge: AppText.bodyStrong,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      hintStyle: AppText.body.copyWith(color: AppColors.muted, fontWeight: FontWeight.w500),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.teal, width: 2)),
      errorBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.danger, width: 1.6)),
      focusedErrorBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.danger, width: 2)),
      errorStyle: AppText.secondary.copyWith(color: AppColors.danger, fontSize: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.teal,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFE1E6E4),
        disabledForegroundColor: AppColors.muted,
        minimumSize: const Size(64, 58),
        textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 18, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.teal,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.bg,
      showDragHandle: true,
      dragHandleColor: AppColors.lineStrong,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.toast,
      actionTextColor: const Color(0xFF7FE0CF),
      contentTextStyle: AppText.bodyStrong.copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.tealSoft,
      height: 72,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Figtree',
          fontSize: 13,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          color: s.contains(WidgetState.selected) ? AppColors.tealDark : AppColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 26, color: s.contains(WidgetState.selected) ? AppColors.tealDark : AppColors.muted),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()}),
  );
}
