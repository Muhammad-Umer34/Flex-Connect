import 'package:flutter/material.dart';
import 'package:app/theme/app_palette.dart';

enum _ToastKind { success, error, warning }

/// A small inverted pill: ink on Porcelain, pearl on Midnight.
class CustomToast {
  static void showSuccess(BuildContext context, String message) =>
      _show(context, message, Icons.check_circle_outline_rounded, _ToastKind.success);

  static void showError(BuildContext context, String message) =>
      _show(context, message, Icons.error_outline_rounded, _ToastKind.error);

  static void showWarning(BuildContext context, String message) =>
      _show(context, message, Icons.warning_amber_outlined, _ToastKind.warning);

  static void _show(BuildContext context, String message, IconData icon, _ToastKind kind) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppPalette.dText : AppPalette.lInk;
    final fg = isDark ? AppPalette.dBg : AppPalette.lSurface;
    // The surface is inverted, so status colors come from the opposite theme.
    final iconColor = switch (kind) {
      _ToastKind.success => isDark ? AppPalette.lSuccess : AppPalette.dSuccess,
      _ToastKind.error => isDark ? AppPalette.lDanger : AppPalette.dDanger,
      _ToastKind.warning => isDark ? AppPalette.lWarningDeep : AppPalette.dWarning,
    };

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.all(20),
        padding: EdgeInsets.zero,
        duration: const Duration(seconds: 3),
        content: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 340),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: iconColor, size: 18),
                const SizedBox(width: 10),
                Flexible(child: Text(message, style: TextStyle(color: fg, fontSize: 13, height: 1.35))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
