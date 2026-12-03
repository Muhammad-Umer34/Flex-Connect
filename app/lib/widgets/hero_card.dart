import 'package:flutter/material.dart';

import '../theme/app_palette.dart';

/// The deep blue summary card from the Home wallet's front card, reused as the
/// main card on every screen so the app reads as one family.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.child, this.padding = const EdgeInsets.all(20)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Card fill: the light accent, or a brighter blue that stands off the navy page.
  static Color fill(bool isDark) => isDark ? const Color(0xFF3D5BC2) : AppPalette.lAccent;

  /// Text and marks on the card.
  static const Color fg = Colors.white;
  static Color get sub => Colors.white.withValues(alpha: 0.74);
  static Color get track => Colors.white.withValues(alpha: 0.24);

  /// Soft orange for "needs care", readable on the blue.
  static const Color care = Color(0xFFFFC9A8);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(color: fill(isDark), borderRadius: BorderRadius.circular(26)),
      child: child,
    );
  }
}
