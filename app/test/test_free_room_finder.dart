import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/services/timetable_parser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  int timeToMinutes(String timeStr) {
    final clean = timeStr.trim();
    final parts = clean.split(':');
    if (parts.length < 2) return 0;
    int h = int.tryParse(parts[0]) ?? 0;
    int m = int.tryParse(parts[1].split(RegExp(r'\D')).first) ?? 0;
    if (clean.toLowerCase().contains('pm') && h < 12) h += 12;
    if (clean.toLowerCase().contains('am') && h == 12) h = 0;
    return h * 60 + m;
  }

  bool isSlotOverlapping(String eventTime, String targetSlot) {
    final eParts = eventTime.split('-');
    final tParts = targetSlot.split('-');
    if (eParts.length != 2 || tParts.length != 2) return false;

    final eStart = timeToMinutes(eParts[0]);
    final eEnd = timeToMinutes(eParts[1]);
    final tStart = timeToMinutes(tParts[0]);
    final tEnd = timeToMinutes(tParts[1]);

    return eStart < tEnd && eEnd > tStart;
  }

  test('Slot overlapping logic works accurately', () {
    // 3-hour lab spanning 08:30-11:30 should overlap with 08:30-10:00 and 10:00-11:30
    expect(isSlotOverlapping('08:30-11:30', '08:30-10:00'), isTrue);
    expect(isSlotOverlapping('08:30-11:30', '10:00-11:30'), isTrue);
    expect(isSlotOverlapping('08:30-11:30', '11:30-13:00'), isFalse);

    // Standard 13:00-14:30 class
    expect(isSlotOverlapping('13:00-14:30', '13:00-14:30'), isTrue);
    expect(isSlotOverlapping('13:00-14:30', '14:30-16:00'), isFalse);
    expect(isSlotOverlapping('13:00-14:30', '11:30-13:00'), isFalse);
  });

  test('Test end-to-end room occupancy with updated parser and slot overlap', () async {
    File file = File('../FSC_F26_TT_v1.1.5_13092026_BaxJ02P.xlsx');
    if (!file.existsSync()) {
      file = File('FSC_F26_TT_v1.1.5_13092026_BaxJ02P.xlsx');
    }
    final bytes = file.readAsBytesSync();

    final snapshot = await TimetableParser.parse(
      fileBytes: bytes,
      campus: 'Lahore',
      degreeLevel: 'bachelors',
    );

    final allRooms = snapshot.schedule.map((e) => e.room.trim()).where((r) => r.isNotEmpty).toSet().toList()..sort();
    expect(allRooms.length, greaterThan(30));

    final standardSlots = [
      '08:30-10:00',
      '10:00-11:30',
      '11:30-13:00',
      '13:00-14:30',
      '14:30-16:00',
      '16:00-17:30',
      '17:30-19:00',
      '19:00-20:30',
    ];

    for (final day in ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']) {
      final dayEvents = snapshot.schedule.where((e) => e.day.toLowerCase() == day.toLowerCase()).toList();
      for (final slot in standardSlots) {
        final occupiedRooms = dayEvents
            .where((e) => isSlotOverlapping(e.time, slot))
            .map((e) => e.room.trim())
            .toSet();
        final freeRooms = allRooms.where((r) => !occupiedRooms.contains(r)).toList();
        print('$day • $slot -> Occupied: ${occupiedRooms.length}, Free: ${freeRooms.length} (Total: ${allRooms.length})');
      }
    }
  });
}
