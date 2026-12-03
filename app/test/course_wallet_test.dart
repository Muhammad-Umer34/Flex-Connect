import 'package:app/features/home/widgets/course_wallet.dart';
import 'package:app/models/attendance_models.dart';
import 'package:app/models/course_bunk_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AttendanceCourse course(String code, String title, {int present = 0, int absent = 0}) => AttendanceCourse(
      paneId: code,
      courseCode: code,
      courseTitle: title,
      heading: '',
      rows: [
        for (var i = 0; i < present; i++) AttendanceRow(lectureNo: '$i', date: '', durationHours: '1.5', presence: 'P'),
        for (var i = 0; i < absent; i++) AttendanceRow(lectureNo: 'a$i', date: '', durationHours: '1.5', presence: 'A'),
      ],
    );

void main() {
  test('cleanCourseName strips the Flex code prefix and section suffix', () {
    expect(cleanCourseName(course('EE3009', 'EE3009-Computer Architecture (BCS-6B)')), 'Computer Architecture');
    expect(cleanCourseName(course('AL2002', 'AL2002-Artificial Intelligence - Lab (BCS-6B)')), 'Artificial Intelligence - Lab');
    expect(cleanCourseName(course('CS4001', 'Professional Practices in IT')), 'Professional Practices in IT');
    expect(cleanCourseName(course('CS3009', '')), 'CS3009');
  });

  testWidgets('wallet opens the front course and brings a back card forward on tap', (tester) async {
    final statuses = [
      CourseBunkStatus.calculate(course('EE3009', 'EE3009-Computer Architecture (BCS-6B)', present: 26, absent: 5)),
      CourseBunkStatus.calculate(course('AI2002', 'AI2002-Artificial Intelligence (BCS-6B)', present: 26, absent: 4)),
    ];
    AttendanceCourse? opened;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CourseWallet(statuses: statuses, marksFor: (_) => null, onOpen: (c) => opened = c),
        ),
      ),
    ));

    // Most at-risk course is in front, showing its details.
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Absence left'), findsOneWidget); // 26/31 -> one more miss keeps it at 81.3%

    // Tapping the card behind brings it forward instead of opening it.
    await tester.tap(find.text('Artificial Intelligence'));
    await tester.pumpAndSettle();
    expect(opened, isNull);
    expect(find.text('Absences left'), findsOneWidget);

    // Tapping the front card opens that course.
    await tester.tap(find.text('Open'));
    expect(opened?.courseCode, 'AI2002');
  });
}
