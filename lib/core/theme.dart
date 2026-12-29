import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

class TxColors {
  static const bg = Color(0xFF07101F);
  static const surface = Color(0xFF101A2B);
  static const card = surface;
  static const surface2 = Color(0xFF162238);
  static const red = Color(0xFFFF3131);
  static const green = Color(0xFF19D37E);
  static const blue = Color(0xFF1769FF);
  static const purple = Color(0xFF7B2CFF);
  static const gold = Color(0xFFFFC62A);
  static const muted = Color(0xFF93A3BC);
}

const _button = TextStyle(fontFamily: 'Overpass', fontWeight: FontWeight.w800, fontSize: 16);

ThemeData buildTeoriXTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: TxColors.red,
    brightness: Brightness.dark,
    surface: TxColors.surface,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Overpass',
    brightness: Brightness.dark,
    colorScheme: scheme.copyWith(
      primary: TxColors.red,
      secondary: TxColors.blue,
      surface: TxColors.surface,
      onSurface: Colors.white,
      onSurfaceVariant: const Color(0xFFB9C4D6),
      outline: const Color(0xFF3A475C),
      surfaceTint: Colors.transparent,
      secondaryContainer: const Color(0xFF3A1820),
      onSecondaryContainer: Colors.white,
    ),
    scaffoldBackgroundColor: TxColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: TxColors.bg,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'Overpass', fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: TxColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xFF0A1424),
      indicatorColor: TxColors.red.withValues(alpha: .16),
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
        color: states.contains(WidgetState.selected) ? Colors.white : TxColors.muted,
        fontFamily: 'Overpass',
        fontSize: 12,
        fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
      )),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: TxColors.red,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFF1C2738),
        disabledForegroundColor: TxColors.muted,
        minimumSize: const Size(48, 54),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: _button,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 54),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        side: const BorderSide(color: Color(0xFF3A475C), width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: _button,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFFFF7A74),
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: 'Overpass', fontWeight: FontWeight.w800, fontSize: 15),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: TxColors.surface2,
      labelStyle: const TextStyle(color: TxColors.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: TxColors.red, width: 1.6)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : const Color(0xFF93A3BC)),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? TxColors.red : TxColors.surface2),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? TxColors.red : const Color(0xFF3A475C)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF22304A),
      contentTextStyle: const TextStyle(fontFamily: 'Overpass', color: Colors.white, fontSize: 15, height: 1.35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(backgroundColor: TxColors.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: TxColors.surface, showDragHandle: true),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: TxColors.red, linearTrackColor: Colors.white10),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: TxColors.bg),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    textTheme: const TextTheme(
      headlineMedium: TextStyle(fontWeight: FontWeight.w900, letterSpacing: -.6),
      titleLarge: TextStyle(fontWeight: FontWeight.w800),
      titleMedium: TextStyle(fontWeight: FontWeight.w800),
      bodyMedium: TextStyle(height: 1.35),
    ),
  );
}
