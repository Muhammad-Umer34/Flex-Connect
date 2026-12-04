import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:home_widget/home_widget.dart';
import '../../main.dart';
import '../../services/home_widget_service.dart';
import '../../services/marks_storage.dart';
import '../../services/update_service.dart';
import '../navigation/main_screen.dart';
import '../timetable/today_timetable_screen.dart';
import 'onboarding_screen.dart';
import 'package:app/theme/app_palette.dart';

class AppEntry extends StatefulWidget {
  const AppEntry({super.key});

  static final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.system);
  static GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  static Future<void> logoutAndReset(BuildContext context) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.clear();
    await preferences.setBool('flex_onboarding_completed', true);
    MarksStorage.highlightedCoursesNotifier.value = [];
    try {
      await HomeWidgetService.updateNextClassWidget();
    } catch (_) {}

    if (context.mounted) {
      RestartWidget.restartApp(context);
    }
  }

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  static const String credentialsKey = 'uni_credentials';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _rollNumberController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isLoading = true;
  bool _hasCredentials = false;
  bool _onboardingCompleted = false;
  bool _isSaving = false;
  bool _obscurePassword = true;
  StreamSubscription<Uri?>? _widgetSubscription;
  Uri? _pendingWidgetLaunchUri;
  bool _isNavigatingToTimetable = false;

  @override
  void initState() {
    super.initState();
    _loadCredentialsState();
    _initHomeWidgetListener();
  }

  void _initHomeWidgetListener() {
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_handleWidgetLaunch);
    _widgetSubscription = HomeWidget.widgetClicked.listen(_handleWidgetLaunch);
  }

  void _handleWidgetLaunch(Uri? uri) {
    if (uri == null) return;
    if (_isLoading) {
      _pendingWidgetLaunchUri = uri;
      return;
    }
    _navigateToTimetable(uri);
  }

  void _navigateToTimetable(Uri uri) {
    if (!_hasCredentials || _isNavigatingToTimetable) return;

    if (uri.host == 'today_timetable' ||
        uri.path.contains('today_timetable') ||
        uri.scheme == 'flexconnect') {
      _isNavigatingToTimetable = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          _isNavigatingToTimetable = false;
          return;
        }
        AppEntry.navigatorKey.currentState?.push(
          MaterialPageRoute(builder: (_) => const TodayTimetableScreen()),
        ).then((_) {
          _isNavigatingToTimetable = false;
        });
      });
    }
  }

  @override
  void dispose() {
    _widgetSubscription?.cancel();
    _rollNumberController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadCredentialsState() async {
    final preferences = await SharedPreferences.getInstance();
    final storedCredentials = preferences.getString(credentialsKey);
    final hasCredentials = _isValidStoredCredentials(storedCredentials);
    final onboardingCompleted = preferences.getBool('flex_onboarding_completed') ?? false;

    final themeString = preferences.getString('app_theme') ?? 'system';
    ThemeMode savedThemeMode = ThemeMode.system;
    if (themeString == 'light') {
      savedThemeMode = ThemeMode.light;
    } else if (themeString == 'dark') {
      savedThemeMode = ThemeMode.dark;
    }
    AppEntry.themeNotifier.value = savedThemeMode;

    if (!mounted) {
      return;
    }

    setState(() {
      _hasCredentials = hasCredentials;
      _onboardingCompleted = onboardingCompleted;
      _isLoading = false;
    });

    if (hasCredentials && _pendingWidgetLaunchUri != null) {
      final pendingUri = _pendingWidgetLaunchUri!;
      _pendingWidgetLaunchUri = null;
      _navigateToTimetable(pendingUri);
    }
  }

  bool _isValidStoredCredentials(String? storedCredentials) {
    if (storedCredentials == null || storedCredentials.isEmpty) {
      return false;
    }

    try {
      final decoded = jsonDecode(storedCredentials);
      if (decoded is! Map<String, dynamic>) {
        return false;
      }

      final rollNumber = decoded['roll_number'];
      final password = decoded['password'];
      return rollNumber is String &&
          rollNumber.isNotEmpty &&
          password is String &&
          password.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  String? _validateRollNumber(String? value) {
    final rollNumber = value?.trim() ?? '';
    if (rollNumber.isEmpty) {
      return 'Enter your university roll number';
    }

    final isValid = RegExp(r'^\d{2}[a-zA-Z]-\d{4}$').hasMatch(rollNumber);
    if (!isValid) {
      return 'Use format like 23L-0000';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    if ((value ?? '').isEmpty) {
      return 'Enter your password';
    }

    return null;
  }

  Future<void> _saveCredentials() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final preferences = await SharedPreferences.getInstance();
    final rollNumber = _rollNumberController.text.trim().toUpperCase();
    final password = _passwordController.text;

    await preferences.setString(
      credentialsKey,
      jsonEncode({'roll_number': rollNumber, 'password': password}),
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _hasCredentials = true;
      _isSaving = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        body: Center(
          child: CircularProgressIndicator(
            color: AppPalette.accentNow,
          ),
        ),
      );
    }

    if (!_onboardingCompleted) {
      return OnboardingScreen(
        onFinished: () {
          setState(() {
            _onboardingCompleted = true;
          });
        },
      );
    }

    if (_hasCredentials) {
      return const MainScreen();
    }

    return Scaffold(
      body: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final isDark = theme.brightness == Brightness.dark;

          WidgetsBinding.instance.addPostFrameCallback((_) {
            UpdateService.checkForUpdates(context);
          });

          return SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // App Logo & Brand Header
                      Center(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Image.asset(
                              'assets/logo.jpg',
                              width: 80,
                              height: 80,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Flex Connect',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppPalette.dText : AppPalette.ink,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your academic hub',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppPalette.accentNow,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Login Form Container Card
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? AppPalette.dSurface : Colors.white,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Set up university account',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppPalette.dMuted : AppPalette.muted,
                                  letterSpacing: 0,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Enter your credentials to sync your dashboard.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: isDark ? AppPalette.dFaint : AppPalette.faint,
                                ),
                              ),
                              const SizedBox(height: 24),

                              // Roll Number Field
                              _buildLabel('University roll number', isDark),
                              TextFormField(
                                controller: _rollNumberController,
                                style: TextStyle(color: isDark ? AppPalette.dText : AppPalette.ink),
                                decoration: _buildInputDecoration('e.g. 23L-0000', isDark),
                                textInputAction: TextInputAction.next,
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\-]')),
                                  const RollNumberFormatter(),
                                ],
                                validator: _validateRollNumber,
                              ),
                              const SizedBox(height: 18),

                              // Password Field
                              _buildLabel('Portal password', isDark),
                              TextFormField(
                                controller: _passwordController,
                                style: TextStyle(color: isDark ? AppPalette.dText : AppPalette.ink),
                                decoration: _buildInputDecoration('Enter your password', isDark).copyWith(
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                      color: isDark ? Colors.white70 : AppPalette.muted,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _obscurePassword = !_obscurePassword;
                                      });
                                    },
                                  ),
                                ),
                                obscureText: _obscurePassword,
                                validator: _validatePassword,
                              ),
                              const SizedBox(height: 20),

                              // Action Button
                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppPalette.accentNow,
                                    foregroundColor: AppPalette.onAccentNow,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: _isSaving ? null : _saveCredentials,
                                  child: _isSaving
                                      ? SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            color: AppPalette.onAccentNow,
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                      : const Text(
                                          'Continue',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLabel(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isDark ? AppPalette.dMuted : AppPalette.muted,
          letterSpacing: 0,
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration(String hint, bool isDark) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: isDark ? AppPalette.dFaint : AppPalette.faint,
        fontSize: 13,
      ),
      fillColor: isDark ? AppPalette.dBg : AppPalette.bg,
      filled: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppPalette.accentNow, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppPalette.danger, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppPalette.danger, width: 1.5),
      ),
    );
  }
}

class RollNumberFormatter extends TextInputFormatter {
  const RollNumberFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // 1. Force uppercase
    String text = newValue.text.toUpperCase();
    int selectionIndex = newValue.selection.end;

    // If deleting text, let it be deleted normally
    if (newValue.text.length < oldValue.text.length) {
      return newValue.copyWith(
        text: text,
        selection: TextSelection.collapsed(offset: selectionIndex),
      );
    }

    // Auto-formatting rule 1: If length is 3 (e.g. "23L"), append "-"
    if (text.length == 3) {
      final reg = RegExp(r'^\d{2}[A-Z]$');
      if (reg.hasMatch(text)) {
        text = '$text-';
        selectionIndex = text.length;
      }
    } 
    // Auto-formatting rule 2: If typed without hyphen (e.g., pasting "23L3038" or typing "23L3")
    else if (text.length > 3 && !text.contains('-')) {
      final reg = RegExp(r'^(\d{2})([A-Z])(.*)$');
      final match = reg.firstMatch(text);
      if (match != null) {
        text = '${match.group(1)}${match.group(2)}-${match.group(3)}';
        selectionIndex = text.length;
      }
    }

    // Max length constraint: 8 characters ("23L-0000")
    if (text.length > 8) {
      text = text.substring(0, 8);
      if (selectionIndex > 8) selectionIndex = 8;
    }

    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: selectionIndex),
    );
  }
}
