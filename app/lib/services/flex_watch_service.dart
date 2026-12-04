import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

const _task = 'flex-watch';

@pragma('vm:entry-point')
void flexWatchDispatcher() {
  Workmanager().executeTask((task, _) async {
    DartPluginRegistrant.ensureInitialized();
    try {
      await FlexWatch.runCheck();
    } finally {
      await FlexWatch.scheduleNext();
    }
    return true;
  });
}

/// Checks Flex at a time the student picks and notifies on new marks or
/// attendance. Reuses the session from the student's own sign-in (they solve
/// the captcha themselves); when that session has expired it asks them to
/// open the app instead of trying to sign in.
class FlexWatch {
  static const _cookies = MethodChannel('com.example.app/flex_cookies');
  static const _timeKey = 'flex_watch_time';
  static const _cookieKey = 'flex_watch_cookie';
  static const _hashKey = 'flex_watch_hash_';
  static const _lastKey = 'flex_watch_last';

  /// When the background check last ran and what it found, e.g. (time, 'no changes').
  static Future<(DateTime, String)?> lastRun() async {
    final raw = (await SharedPreferences.getInstance()).getString(_lastKey);
    final i = raw?.indexOf('|') ?? -1;
    if (i < 0) return null;
    final at = DateTime.tryParse(raw!.substring(0, i));
    return at == null ? null : (at, raw.substring(i + 1));
  }

  static Future<void> _recordRun(SharedPreferences prefs, String result) =>
      prefs.setString(_lastKey, '${DateTime.now().toIso8601String()}|$result');

  static Future<void> init() => Workmanager().initialize(flexWatchDispatcher);

  static Future<TimeOfDay?> time() async {
    final raw = (await SharedPreferences.getInstance()).getString(_timeKey);
    if (raw == null) return null;
    final p = raw.split(':');
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  /// Turns the daily check on at [t], or off when [t] is null.
  static Future<void> setTime(TimeOfDay? t) async {
    final prefs = await SharedPreferences.getInstance();
    if (t == null) {
      await prefs.remove(_timeKey);
      await Workmanager().cancelByUniqueName(_task);
      return;
    }
    await prefs.setString(_timeKey, '${t.hour}:${t.minute}');
    await _notifications().then((n) => n
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission());
    await scheduleNext();
  }

  static Future<void> scheduleNext() async {
    final t = await time();
    if (t == null) return;
    await Workmanager().registerOneOffTask(
      _task,
      _task,
      initialDelay: delayUntil(t, DateTime.now()),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  }

  static Duration delayUntil(TimeOfDay t, DateTime now) {
    var next = DateTime(now.year, now.month, now.day, t.hour, t.minute);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    return next.difference(now);
  }

  /// Call after a successful in-app sync: keeps the fresh session and resets
  /// the baseline so changes the student already saw don't notify later.
  static Future<void> rememberSession() async {
    try {
      final cookie = await _cookies.invokeMethod<String>('get');
      if (cookie == null || cookie.isEmpty) return;
      await (await SharedPreferences.getInstance()).setString(_cookieKey, cookie);
      await runCheck(silent: true);
    } catch (_) {
      // Not on Android, or the portal is unreachable: the next check will try again.
    }
  }

  static Future<void> runCheck({bool silent = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final cookie = prefs.getString(_cookieKey);
    final pages = {
      'marks': prefs.getString('student_link_marks') ?? 'https://flexstudent.nu.edu.pk/Student/StudentMarks',
      'attendance': prefs.getString('student_link_attendance') ?? 'https://flexstudent.nu.edu.pk/Student/StudentAttendance',
    };
    final changed = <String>[];
    for (final entry in pages.entries) {
      final text = cookie == null ? null : await _fetchTables(entry.value, cookie);
      if (text == null) {
        await _recordRun(prefs, 'sign-in expired');
        if (!silent) await _notify('Refresh your Flex data', 'Your Flex sign-in has expired. Open Flex Connect to check for new marks and attendance.');
        return;
      }
      final hash = stableHash(text).toString();
      final old = prefs.getString(_hashKey + entry.key);
      if (old != null && old != hash) changed.add(entry.key);
      await prefs.setString(_hashKey + entry.key, hash);
    }
    await _recordRun(prefs, changed.isEmpty ? 'no changes' : 'new ${changed.join(' and ')}');
    if (changed.isNotEmpty && !silent) {
      await _notify('New ${changed.join(' and ')} on Flex', 'Open Flex Connect to see what changed.');
    }
  }

  /// Returns the text of the page's table cells, or null when the session is
  /// gone (redirect to login, captcha or Cloudflare challenge, error).
  static Future<String?> _fetchTables(String url, String cookie) async {
    try {
      final req = http.Request('GET', Uri.parse(url))
        ..followRedirects = false
        ..headers['Cookie'] = cookie;
      final res = await http.Response.fromStream(await req.send()).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return null;
      return tableText(res.body);
    } catch (_) {
      return null;
    }
  }

  /// Cell text only, so tokens and timestamps elsewhere on the page don't count as changes.
  static String? tableText(String html) {
    if (html.contains('g-recaptcha') || html.contains('cf-chl') || html.contains('id="Password"')) return null;
    final cells = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true, caseSensitive: false)
        .allMatches(html)
        .map((m) => m.group(1)!.replaceAll(RegExp(r'<[^>]*>'), '').replaceAll(RegExp(r'\s+'), ' ').trim())
        .toList();
    return cells.isEmpty ? null : cells.join('|');
  }

  /// FNV-1a: String.hashCode isn't stable across app runs.
  static int stableHash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h;
  }

  static Future<FlutterLocalNotificationsPlugin> _notifications() async {
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    return plugin;
  }

  static Future<void> _notify(String title, String body) async {
    final n = await _notifications();
    await n.show(
      7,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails('flex_updates', 'Flex updates', channelDescription: 'New marks and attendance from Flex'),
      ),
    );
  }
}
