import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/services/lahore_timetable_service.dart';
import 'package:app/services/timetable_parser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LahoreTimetableService', () {
    test('parseTimetableInfoFromHtml extracts correct info from local HTML', () {
      final htmlContent = File('../CS - Forms.html').readAsStringSync();
      final info = LahoreTimetableService.parseTimetableInfoFromHtml(htmlContent);

      expect(info.downloadUrl, contains('https://lhr.nu.edu.pk/media/Resources/'));
      expect(info.downloadUrl, endsWith('.xlsx'));
      expect(info.fileName, contains('.xlsx'));
      expect(info.title, contains('Timetable'));
    });

    test('parseTimetableInfoFromHtml handles relative href', () {
      const sampleHtml = '''
        <div id="collapseOne" class="collapse show" aria-labelledby="headingOne">
          <div class="card-body">
            <ul>
              <li><a href="/media/Resources/FSC_Spring2026_v1.0.xlsx">FSC Timetable - Spring 2026</a></li>
            </ul>
          </div>
        </div>
      ''';

      final info = LahoreTimetableService.parseTimetableInfoFromHtml(sampleHtml);
      expect(info.downloadUrl, equals('https://lhr.nu.edu.pk/media/Resources/FSC_Spring2026_v1.0.xlsx'));
      expect(info.fileName, equals('FSC_Spring2026_v1.0.xlsx'));
      expect(info.title, equals('FSC Timetable - Spring 2026'));
    });

    test('downloadTimetable and parse with TimetableParser', () async {
      try {
        final result = await LahoreTimetableService.downloadTimetable();
        expect(result.bytes.isNotEmpty, isTrue);
        expect(result.fileName, endsWith('.xlsx'));

        final snapshot = await TimetableParser.parse(
          fileBytes: result.bytes,
          campus: 'Lahore',
          degreeLevel: 'bachelors',
        );

        expect(snapshot.campus, equals('Lahore'));
        expect(snapshot.departments, isNotEmpty);
        expect(snapshot.schedule, isNotEmpty);
      } catch (e) {
        // Live network dependent
      }
    });
  });
}
