import 'dart:convert';

import 'package:app/features/more/free_room_finder_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('filters rooms by free, occupied and all', (tester) async {
    Map<String, String> event(String time, String room) =>
        {'day': 'Monday', 'time': time, 'room': room, 'section': 'BCS-6B', 'originalSection': 'BCS-6B', 'course': 'AI', 'teacher': '', 'degree': 'BS'};
    SharedPreferences.setMockInitialValues({
      'flex_timetable_data': jsonEncode({
        'campus': 'Lahore',
        'degree': 'bachelors',
        'departments': ['CS'],
        'sections': {'CS': ['BCS-6B']},
        'schedule': [event('08:30-10:00', 'E-101'), event('13:00-14:30', 'F-305')],
        'capturedAt': DateTime.now().toIso8601String(),
      }),
    });
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: FreeRoomFinderScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mon'));
    await tester.tap(find.text('8:30 AM'));
    await tester.pumpAndSettle();

    // Free is the default.
    expect(find.text('F-305'), findsOneWidget);
    expect(find.text('E-101'), findsNothing);

    await tester.tap(find.text('Occupied 1'));
    await tester.pumpAndSettle();
    expect(find.text('E-101'), findsOneWidget);
    expect(find.text('F-305'), findsNothing);

    await tester.tap(find.text('All 2'));
    await tester.pumpAndSettle();
    expect(find.text('E-101'), findsOneWidget);
    expect(find.text('F-305'), findsOneWidget);
  });
}
