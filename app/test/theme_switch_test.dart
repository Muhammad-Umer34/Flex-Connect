import 'package:app/features/auth/credential_gate.dart';
import 'package:app/features/navigation/main_screen.dart';
import 'package:app/main.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('system navigation bar follows light and dark switches', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FlexConnectApp());
    for (final (mode, theme) in [(ThemeMode.dark, AppTheme.dark()), (ThemeMode.light, AppTheme.light()), (ThemeMode.dark, AppTheme.dark())]) {
      AppEntry.themeNotifier.value = mode;
      await tester.pumpAndSettle();
      expect(SystemChrome.latestStyle?.systemNavigationBarColor, theme.scaffoldBackgroundColor);
      expect(AppPalette.isDarkNow, mode == ThemeMode.dark);
    }
  });

  testWidgets('in-app bottom bar repaints when the theme switches', (tester) async {
    SharedPreferences.setMockInitialValues({});
    for (final ch in ['home_widget', 'home_widget/updates']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
    final mode = ValueNotifier(ThemeMode.dark);
    await tester.pumpWidget(ValueListenableBuilder<ThemeMode>(
      valueListenable: mode,
      builder: (_, m, _) => MaterialApp(theme: AppTheme.light(), darkTheme: AppTheme.dark(), themeMode: m, home: const MainScreen()),
    ));
    Color barColor() => (tester.widget<Container>(find.ancestor(of: find.text('Home'), matching: find.byType(Container)).last).decoration as BoxDecoration).color!;
    await tester.pump(const Duration(seconds: 1));
    expect(barColor(), AppPalette.dSurface);
    mode.value = ThemeMode.light;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(barColor(), AppPalette.lSurface);
  });
}
