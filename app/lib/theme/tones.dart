import 'package:flutter/material.dart';

import 'app_palette.dart';

/// Palette colors resolved for the active theme, so a widget reads `t.ink`
/// instead of repeating `isDark ? dX : lX` everywhere.
class Tones {
  Tones(bool d)
      : isDark = d,
        ink = d ? AppPalette.dText : AppPalette.lInk,
        muted = d ? AppPalette.dMuted : AppPalette.lMuted,
        faint = d ? AppPalette.dFaint : AppPalette.lFaint,
        surface = d ? AppPalette.dSurface : AppPalette.lSurface,
        fill = d ? AppPalette.dRaised : AppPalette.lFill,
        well = d ? AppPalette.dBg : AppPalette.lFill,
        border = d ? AppPalette.dBorder : AppPalette.lBorder,
        accent = AppPalette.accent(d),
        accentSoft = d ? AppPalette.dAccentSoft : AppPalette.lAccentSoft,
        onAccent = AppPalette.onAccent(d),
        success = d ? AppPalette.dSuccess : AppPalette.lSuccess,
        successSoft = d ? AppPalette.dSuccessSoft : AppPalette.lSuccessSoft,
        warning = d ? AppPalette.dWarning : AppPalette.lWarning,
        warningSoft = d ? AppPalette.dWarningSoft : AppPalette.lWarningSoft,
        danger = d ? AppPalette.dDanger : AppPalette.lDanger,
        dangerSoft = d ? AppPalette.dDangerSoft : AppPalette.lDangerSoft;

  factory Tones.of(BuildContext context) => Tones(Theme.of(context).brightness == Brightness.dark);

  final bool isDark;
  final Color ink, muted, faint, surface, fill, well, border;
  final Color accent, accentSoft, onAccent;
  final Color success, successSoft, warning, warningSoft, danger, dangerSoft;
}
