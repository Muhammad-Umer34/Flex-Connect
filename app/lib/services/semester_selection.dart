import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The one semester the whole app is showing. Home owns the switcher; every
/// other screen listens to [code] and reloads when it changes.
class SemesterSelection {
  SemesterSelection._();

  static const prefsKey = 'flex_selected_sync_semester';

  /// Selected semester code (for example "20253"), or null before the first load.
  static final ValueNotifier<String?> code = ValueNotifier<String?>(null);

  /// The saved choice, read without notifying anyone (safe inside a listener).
  static Future<String?> saved() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(prefsKey);
  }

  /// Saves [value] and tells every listening screen.
  static Future<void> select(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, value);
    code.value = value;
  }
}
