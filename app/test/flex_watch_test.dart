import 'package:app/services/flex_watch_service.dart';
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
}
