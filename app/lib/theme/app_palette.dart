import 'package:flutter/material.dart';

/// Wallet blues, light and dark. Every color in the app comes from here.
/// `l*` = light mode, `d*` = dark mode.
class AppPalette {
  AppPalette._();

  // Light: cool blue-grey canvas, white sheets, navy ink, one deep blue accent.
  static const lBg = Color(0xFFEEF2F8);
  static const lSurface = Color(0xFFFFFFFF);
  static const lFill = Color(0xFFF3F6FB);
  static const lBorder = Color(0xFFDCE3EF);
  static const lBorderStrong = Color(0xFFC3CDDE);
  static const lInk = Color(0xFF0E1B2E);
  static const lInk2 = Color(0xFF24344D);
  static const lText2 = Color(0xFF44536B);
  static const lMuted = Color(0xFF66748A);
  static const lFaint = Color(0xFF97A3B6);
  static const lAccent = Color(0xFF2747A8);
  static const lAccentDeep = Color(0xFF1C3483);
  static const lAccentSoft = Color(0xFFD9E2F5);
  static const lAccentLine = Color(0xFFB4C4EC);
  static const lDanger = Color(0xFFB4383F);
  static const lDangerDeep = Color(0xFF8E2A30);
  static const lDangerSoft = Color(0xFFFBECEC);
  static const lDangerLine = Color(0xFFF2C9CB);
  static const lSuccess = Color(0xFF2E7D5F);
  static const lSuccessDeep = Color(0xFF23604A);
  static const lSuccessSoft = Color(0xFFE8F3EE);
  static const lSuccessLine = Color(0xFFC3E0D2);
  static const lWarning = Color(0xFF956400);
  static const lWarningDeep = Color(0xFF7A5200);
  static const lWarningSoft = Color(0xFFFBF3DB);
  static const lWarningLine = Color(0xFFF0DDA4);

  // Dark: deep navy canvas, layered panels, pale text, soft blue accent.
  static const dBg = Color(0xFF0B1220);
  static const dSurface = Color(0xFF121A2D);
  static const dRaised = Color(0xFF172036);
  static const dBorder = Color(0xFF1E2A47);
  static const dBorderStrong = Color(0xFF2A3A5E);
  static const dText = Color(0xFFEEF2F8);
  static const dText2 = Color(0xFFC9D3E6);
  static const dMuted = Color(0xFF8C99B0);
  static const dFaint = Color(0xFF5E6B84);
  static const dAccent = Color(0xFF8FA8F0);
  static const dAccentSoft = Color(0xFF1C2A4A);
  static const dDanger = Color(0xFFE08A86);
  static const dDangerSoft = Color(0xFF2E1E22);
  static const dSuccess = Color(0xFF8CC5A6);
  static const dSuccessSoft = Color(0xFF1B2A24);
  static const dWarning = Color(0xFFE3C07A);
  static const dWarningSoft = Color(0xFF2A2418);

  static Color accent(bool isDark) => isDark ? dAccent : lAccent;
  static Color onAccent(bool isDark) => isDark ? dBg : lSurface;

  // shortcut: global mirror of the active brightness, set in MaterialApp.builder so
  // context-free code (static fields, helpers) can pick the right accent. Swap for
  // Theme.of(context) if a screen ever needs two themes at once.
  static bool isDarkNow = false;
  static Color get accentNow => accent(isDarkNow);
  static Color get onAccentNow => onAccent(isDarkNow);

  // Theme-aware twins of every light token: identical in Porcelain, Midnight's role in dark.
  static Color _pick(Color light, Color dark) => isDarkNow ? dark : light;
  static Color get bg => _pick(lBg, dBg);
  static Color get surface => _pick(lSurface, dSurface);
  static Color get fill => _pick(lFill, dRaised);
  static Color get border => _pick(lBorder, dBorder);
  static Color get borderStrong => _pick(lBorderStrong, dBorderStrong);
  static Color get ink => _pick(lInk, dText);
  static Color get ink2 => _pick(lInk2, dText2);
  static Color get text2 => _pick(lText2, dText2);
  static Color get muted => _pick(lMuted, dMuted);
  static Color get faint => _pick(lFaint, dFaint);
  static Color get accentDeep => _pick(lAccentDeep, dAccent);
  static Color get accentSoft => _pick(lAccentSoft, dAccentSoft);
  static Color get accentLine => _pick(lAccentLine, dBorderStrong);
  static Color get danger => _pick(lDanger, dDanger);
  static Color get dangerDeep => _pick(lDangerDeep, dDanger);
  static Color get dangerSoft => _pick(lDangerSoft, dDangerSoft);
  static Color get dangerLine => _pick(lDangerLine, dDanger.withValues(alpha: 0.35));
  static Color get success => _pick(lSuccess, dSuccess);
  static Color get successDeep => _pick(lSuccessDeep, dSuccess);
  static Color get successSoft => _pick(lSuccessSoft, dSuccessSoft);
  static Color get successLine => _pick(lSuccessLine, dSuccess.withValues(alpha: 0.35));
  static Color get warning => _pick(lWarning, dWarning);
  static Color get warningDeep => _pick(lWarningDeep, dWarning);
  static Color get warningSoft => _pick(lWarningSoft, dWarningSoft);
  static Color get warningLine => _pick(lWarningLine, dWarning.withValues(alpha: 0.35));
}
