import 'dart:io';

import 'package:app/services/flex_watch_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('next run is later today, or tomorrow once the time has passed', () {
    const t = TimeOfDay(hour: 20, minute: 0);
    expect(FlexWatch.delayUntil(t, DateTime(2026, 12, 3, 18, 30)), const Duration(hours: 1, minutes: 30));
    expect(FlexWatch.delayUntil(t, DateTime(2026, 12, 3, 20, 0)), const Duration(hours: 24));
    expect(FlexWatch.delayUntil(t, DateTime(2026, 12, 3, 21, 0)), const Duration(hours: 23));
  });

  test('only table cells count, and login or captcha pages mean expired', () {
    const a = '<input name="__RequestVerificationToken" value="x1"><table><tr><td> Quiz 1 </td><td><b>8</b></td></tr></table>';
    const b = '<input name="__RequestVerificationToken" value="y2"><table><tr><td>Quiz 1</td><td>8</td></tr></table>';
    expect(FlexWatch.tableText(a), 'Quiz 1|8');
    expect(FlexWatch.tableText(a), FlexWatch.tableText(b));
    expect(FlexWatch.tableText('<form><input id="Password"></form><td>x</td>'), isNull);
    expect(FlexWatch.tableText('<div class="g-recaptcha"></div>'), isNull);
    expect(FlexWatch.tableText('<p>nothing here</p>'), isNull);
  });

  test('hash is stable and changes with content', () {
    expect(FlexWatch.stableHash('Quiz 1|8'), FlexWatch.stableHash('Quiz 1|8'));
    expect(FlexWatch.stableHash('Quiz 1|8'), isNot(FlexWatch.stableHash('Quiz 1|9')));
  });

  group('runCheck against a fake Flex server', () {
    late HttpServer server;
    var marks = '<table><tr><td>Quiz 1</td><td>8</td></tr></table>';
    var loggedIn = true;
    final shown = <String>[];

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      HttpOverrides.global = null; // the test binding blocks real sockets; this server is local
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      shown.clear();
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((req) {
        final ok = loggedIn && req.headers.value('cookie') == 'ASP.NET_SessionId=abc';
        if (!ok) {
          req.response
            ..statusCode = 302
            ..headers.set('location', '/Login');
        } else {
          req.response.write(req.uri.path.contains('Marks') ? marks : '<table><tr><td>Lecture 1</td><td>P</td></tr></table>');
        }
        req.response.close();
      });
      SharedPreferences.setMockInitialValues({
        'flex_watch_cookie': 'ASP.NET_SessionId=abc',
        'student_link_marks': 'http://127.0.0.1:${server.port}/Student/StudentMarks',
        'student_link_attendance': 'http://127.0.0.1:${server.port}/Student/StudentAttendance',
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
          if (call.method == 'show') shown.add((call.arguments as Map)['title'] as String);
          return true;
        },
      );
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      return server.close(force: true);
    });

    test('first run sets a baseline, a later change notifies, no change stays quiet', () async {
      await FlexWatch.runCheck();
      expect(shown, isEmpty);
      await FlexWatch.runCheck();
      expect(shown, isEmpty);
      marks = '<table><tr><td>Quiz 1</td><td>8</td></tr><tr><td>Quiz 2</td><td>9</td></tr></table>';
      await FlexWatch.runCheck();
      expect(shown, ['New marks on Flex']);
      expect((await FlexWatch.lastRun())?.$2, 'new marks');
    });

    test('an expired session asks the student to refresh', () async {
      loggedIn = false;
      await FlexWatch.runCheck();
      expect(shown, ['Refresh your Flex data']);
      loggedIn = true;
    });

    test('silent run after an in-app sync never notifies', () async {
      loggedIn = false;
      await FlexWatch.runCheck(silent: true);
      expect(shown, isEmpty);
      loggedIn = true;
    });
  });
}
