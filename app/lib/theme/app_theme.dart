import 'package:flutter/material.dart';

import 'app_palette.dart';

/// Wallet theme: borderless surfaces, large radii, no elevation shadows.
class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(
        brightness: Brightness.light,
        scheme: const ColorScheme.light(
          primary: AppPalette.lAccent,
          onPrimary: AppPalette.lSurface,
          primaryContainer: AppPalette.lAccentSoft,
          onPrimaryContainer: AppPalette.lAccentDeep,
          secondary: AppPalette.lInk,
          onSecondary: AppPalette.lSurface,
          error: AppPalette.lDanger,
          onError: AppPalette.lSurface,
          surface: AppPalette.lSurface,
          onSurface: AppPalette.lInk,
          onSurfaceVariant: AppPalette.lMuted,
          surfaceContainerLowest: AppPalette.lSurface,
          surfaceContainerLow: AppPalette.lSurface,
          surfaceContainer: AppPalette.lSurface,
          surfaceContainerHigh: AppPalette.lSurface,
          surfaceContainerHighest: AppPalette.lFill,
          outline: AppPalette.lBorderStrong,
          outlineVariant: AppPalette.lBorder,
          inverseSurface: AppPalette.lInk,
          onInverseSurface: AppPalette.lSurface,
        ),
        bg: AppPalette.lBg,
        border: AppPalette.lBorder,
        text: AppPalette.lInk,
        muted: AppPalette.lMuted,
        fill: AppPalette.lFill,
      );

  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        scheme: const ColorScheme.dark(
          primary: AppPalette.dAccent,
          onPrimary: AppPalette.dBg,
          primaryContainer: AppPalette.dAccentSoft,
          onPrimaryContainer: AppPalette.dAccent,
          secondary: AppPalette.dText,
          onSecondary: AppPalette.dBg,
          error: AppPalette.dDanger,
          onError: AppPalette.dBg,
          surface: AppPalette.dSurface,
          onSurface: AppPalette.dText,
          onSurfaceVariant: AppPalette.dMuted,
          surfaceContainerLowest: AppPalette.dBg,
          surfaceContainerLow: AppPalette.dSurface,
          surfaceContainer: AppPalette.dSurface,
          surfaceContainerHigh: AppPalette.dRaised,
          surfaceContainerHighest: AppPalette.dRaised,
          outline: AppPalette.dBorderStrong,
          outlineVariant: AppPalette.dBorder,
          inverseSurface: AppPalette.dText,
          onInverseSurface: AppPalette.dBg,
        ),
        bg: AppPalette.dBg,
        border: AppPalette.dBorder,
        text: AppPalette.dText,
        muted: AppPalette.dMuted,
        fill: AppPalette.dRaised,
      );

  static ThemeData _build({
    required Brightness brightness,
    required ColorScheme scheme,
    required Color bg,
    required Color border,
    required Color text,
    required Color muted,
    required Color fill,
  }) {
    final radius = BorderRadius.circular(22);
    final base = ThemeData(brightness: brightness, colorScheme: scheme, useMaterial3: true, fontFamily: 'Manrope');

    return base.copyWith(
      scaffoldBackgroundColor: bg,
      primaryColor: scheme.primary,
      dividerColor: border,
      splashFactory: InkSparkle.splashFactory,
      textTheme: base.textTheme
          .apply(bodyColor: text, displayColor: text)
          .copyWith(
            displaySmall: base.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.2, color: text),
            headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.8, color: text),
            titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.3, color: text),
            bodySmall: base.textTheme.bodySmall?.copyWith(color: muted),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: 'Manrope', fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: text),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: scheme.surface,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: border,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(fontFamily: 'Manrope', color: scheme.onInverseSurface, fontSize: 14),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.dark ? fill : scheme.surface,
        hintStyle: TextStyle(fontFamily: 'Manrope', color: muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          backgroundColor: scheme.surface,
          side: BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          textStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: fill,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(fontFamily: 'Manrope', color: text, fontSize: 12),
      ),
      switchTheme: SwitchThemeData(
        // The default "off" thumb and track vanish into the page.
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? null : muted),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? null : border),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, linearTrackColor: border, circularTrackColor: border),
      listTileTheme: ListTileThemeData(iconColor: muted, textColor: text),
      tabBarTheme: TabBarThemeData(
        labelColor: text,
        unselectedLabelColor: muted,
        indicatorColor: scheme.primary,
        dividerColor: border,
      ),
    );
  }
}
