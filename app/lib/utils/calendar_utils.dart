import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../services/datesheet_parser.dart';
import '../models/timetable_models.dart';
import '../widgets/custom_toast.dart';
import 'package:app/theme/app_palette.dart';

class CalendarUtils {
  static DateTime _parseDateString(String dateStr) {
    try {
      final clean = dateStr.trim();
      final parts = clean.split(RegExp(r'[-/\s,]+'));

      final List<String> cleanParts = [];
      for (final p in parts) {
        final pLower = p.toLowerCase();
        if (pLower == 'monday' ||
            pLower == 'tuesday' ||
            pLower == 'wednesday' ||
            pLower == 'thursday' ||
            pLower == 'friday' ||
            pLower == 'saturday' ||
            pLower == 'sunday' ||
            pLower == 'mon' ||
            pLower == 'tue' ||
            pLower == 'wed' ||
            pLower == 'thu' ||
            pLower == 'fri' ||
            pLower == 'sat' ||
            pLower == 'sun') {
          continue;
        }
        cleanParts.add(p);
      }

      if (cleanParts.length >= 3) {
        final day = int.tryParse(cleanParts[0]) ?? 1;
        final monthName = cleanParts[1].toLowerCase();
        final year = int.tryParse(cleanParts[2]) ?? DateTime.now().year;

        const months = {
          'jan': 1,
          'january': 1,
          'feb': 2,
          'february': 2,
          'mar': 3,
          'march': 3,
          'apr': 4,
          'april': 4,
          'may': 5,
          'jun': 6,
          'june': 6,
          'jul': 7,
          'july': 7,
          'aug': 8,
          'august': 8,
          'sep': 9,
          'september': 9,
          'oct': 10,
          'october': 10,
          'nov': 11,
          'november': 11,
          'dec': 12,
          'december': 12,
        };

        final month = months[monthName] ?? 1;
        return DateTime(year, month, day);
      }
    } catch (_) {}
    return DateTime(2099, 12, 31);
  }

  static DateTime? _parseEventDateTime(String dateStr, String timeStr,
      {bool isStart = true}) {
    try {
      final date = _parseDateString(dateStr);
      if (date.year == 2099) return null;

      final timeParts = timeStr.split(RegExp(r'[-–—]'));
      if (timeParts.isEmpty) return date;

      final timePart = isStart ? timeParts.first.trim() : timeParts.last.trim();
      final timeMatch =
          RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)?', caseSensitive: false)
              .firstMatch(timePart);
      if (timeMatch != null) {
        int hour = int.parse(timeMatch.group(1)!);
        final int minute = int.parse(timeMatch.group(2)!);
        final String? meridiem = timeMatch.group(3);

        if (meridiem != null) {
          if (meridiem.toLowerCase() == 'pm' && hour != 12) hour += 12;
          if (meridiem.toLowerCase() == 'am' && hour == 12) hour = 0;
        } else {
          if (hour < 8) hour += 12;
        }
        return DateTime(date.year, date.month, date.day, hour, minute);
      }
      return DateTime(date.year, date.month, date.day, isStart ? 9 : 12, 0);
    } catch (_) {
      return null;
    }
  }

  static String _formatToIcsDateTime(DateTime dt) {
    final year = dt.year.toString().padLeft(4, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final day = dt.day.toString().padLeft(2, '0');
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    final second = dt.second.toString().padLeft(2, '0');
    return '$year$month${day}T$hour$minute$second';
  }

  static String _escapeText(String text) {
    return text
        .replaceAll('\\', '\\\\')
        .replaceAll(',', '\\,')
        .replaceAll(';', '\\;')
        .replaceAll('\n', '\\n');
  }

  static String generateDatesheetIcs(List<DatesheetEvent> events) {
    final buffer = StringBuffer();
    buffer.writeln('BEGIN:VCALENDAR');
    buffer.writeln('VERSION:2.0');
    buffer.writeln('PRODID:-//Flex Connect//Exam Datesheet//EN');
    buffer.writeln('CALSCALE:GREGORIAN');
    buffer.writeln('METHOD:PUBLISH');

    final nowStr = _formatToIcsDateTime(DateTime.now().toUtc());

    for (final event in events) {
      final start = _parseEventDateTime(event.date, event.time, isStart: true);
      final end = _parseEventDateTime(event.date, event.time, isStart: false);

      if (start == null || end == null) continue;

      final summary =
          '${event.type == "LAB" ? "Lab Exam" : "Theory Exam"}: ${event.courseName}';
      final description =
          'Course Code: ${event.courseCode}\\nType: ${event.type}\\nSection: ${event.section}';
      final uid =
          'datesheet_${event.courseCode.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')}_${_formatToIcsDateTime(start)}@flexconnect';

      buffer.writeln('BEGIN:VEVENT');
      buffer.writeln('UID:$uid');
      buffer.writeln('DTSTAMP:${nowStr}Z');
      buffer.writeln('DTSTART:${_formatToIcsDateTime(start)}');
      buffer.writeln('DTEND:${_formatToIcsDateTime(end)}');
      buffer.writeln('SUMMARY:${_escapeText(summary)}');
      buffer.writeln('DESCRIPTION:$description');
      buffer.writeln('LOCATION:Main Campus');
      buffer.writeln('STATUS:CONFIRMED');
      buffer.writeln('BEGIN:VALARM');
      buffer.writeln('TRIGGER:-PT15M');
      buffer.writeln('ACTION:DISPLAY');
      buffer.writeln('DESCRIPTION:Exam Reminder (15m before)');
      buffer.writeln('END:VALARM');
      buffer.writeln('END:VEVENT');
    }

    buffer.writeln('END:VCALENDAR');
    return buffer.toString();
  }

  static String generateRecheckingIcs(List<TimetableDayEvent> events) {
    final buffer = StringBuffer();
    buffer.writeln('BEGIN:VCALENDAR');
    buffer.writeln('VERSION:2.0');
    buffer.writeln('PRODID:-//Flex Connect//Paper Rechecking Schedule//EN');
    buffer.writeln('CALSCALE:GREGORIAN');
    buffer.writeln('METHOD:PUBLISH');

    final nowStr = _formatToIcsDateTime(DateTime.now().toUtc());

    for (final event in events) {
      final start = _parseEventDateTime(event.day, event.time, isStart: true);
      final end = _parseEventDateTime(event.day, event.time, isStart: false);

      if (start == null || end == null) continue;

      final summary = 'Paper Rechecking: ${event.course}';
      final description =
          'Teacher: ${event.teacher}\\nRoom: ${event.room}\\nSection: ${event.section}\\nOriginal Section: ${event.originalSection}\\nDegree: ${event.degree}';
      final uid =
          'rechecking_${event.course.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')}_${_formatToIcsDateTime(start)}@flexconnect';

      buffer.writeln('BEGIN:VEVENT');
      buffer.writeln('UID:$uid');
      buffer.writeln('DTSTAMP:${nowStr}Z');
      buffer.writeln('DTSTART:${_formatToIcsDateTime(start)}');
      buffer.writeln('DTEND:${_formatToIcsDateTime(end)}');
      buffer.writeln('SUMMARY:${_escapeText(summary)}');
      buffer.writeln('DESCRIPTION:$description');
      buffer.writeln('LOCATION:${_escapeText(event.room)}');
      buffer.writeln('STATUS:CONFIRMED');
      buffer.writeln('BEGIN:VALARM');
      buffer.writeln('TRIGGER:-PT15M');
      buffer.writeln('ACTION:DISPLAY');
      buffer.writeln('DESCRIPTION:Paper Showing Reminder (15m before)');
      buffer.writeln('END:VALARM');
      buffer.writeln('END:VEVENT');
    }

    buffer.writeln('END:VCALENDAR');
    return buffer.toString();
  }

  static Future<void> exportAndShare(
    BuildContext context,
    String icsContent,
    String filename, {
    String? title,
  }) async {
    showCalendarExportDialog(
      context,
      icsContent: icsContent,
      filename: filename,
      title: title ?? 'Add to Calendar',
    );
  }

  static void showCalendarExportDialog(
    BuildContext context, {
    required String icsContent,
    required String filename,
    required String title,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppPalette.dText : AppPalette.ink;
    final muted = isDark ? AppPalette.dMuted : AppPalette.muted;
    final sheetBg = isDark ? AppPalette.dSurface : Colors.white;
    final accent = AppPalette.accentNow;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppPalette.dBorderStrong
                          : AppPalette.borderStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isDark
                            ? accent.withValues(alpha: 0.15)
                            : AppPalette.accentSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.calendar_month_rounded,
                        color: accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Import all schedule events directly into your calendar',
                            style: TextStyle(
                              color: muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: muted, size: 20),
                      onPressed: () => Navigator.of(sheetContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // Option 1: Open in Calendar
                InkWell(
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    try {
                      HapticFeedback.selectionClick();
                    } catch (_) {}
                    await _shareCalendarFile(context, icsContent, filename);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? accent.withValues(alpha: 0.12)
                          : AppPalette.accentSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.calendar_today_rounded,
                            color: AppPalette.onAccentNow,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Import to Calendar App',
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Google Calendar, Outlook, Samsung Calendar',
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios_rounded,
                            size: 14, color: muted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Option 2: Save to Storage
                InkWell(
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await _saveCalendarToStorage(context, icsContent, filename);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppPalette.dBg
                          : AppPalette.bg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppPalette.success
                                .withValues(alpha: isDark ? 0.2 : 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.download_rounded,
                            color: AppPalette.success,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Save .ICS File to Storage',
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Save file to Downloads or Documents folder',
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios_rounded,
                            size: 14, color: muted),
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
  }

  static Future<void> _shareCalendarFile(
    BuildContext context,
    String icsContent,
    String filename,
  ) async {
    try {
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/$filename');
      await file.writeAsString(icsContent);

      // Using explicit MIME type text/calendar so Android & iOS intent filters match Google Calendar & Calendar apps
      final xFile = XFile(
        file.path,
        mimeType: 'text/calendar',
        name: filename,
      );

      await Share.shareXFiles(
        [xFile],
        text: 'Import schedule into Google Calendar or your default calendar.',
        subject: 'Academic Calendar Schedule (.ics)',
      );
    } catch (e) {
      if (context.mounted) {
        CustomToast.showError(context, 'Failed to open calendar: $e');
      }
    }
  }

  static Future<void> _saveCalendarToStorage(
    BuildContext context,
    String icsContent,
    String filename,
  ) async {
    try {
      Directory? targetDir;

      if (Platform.isAndroid) {
        final downloadDir = Directory('/storage/emulated/0/Download');
        if (downloadDir.existsSync()) {
          targetDir = downloadDir;
        } else {
          targetDir = await getExternalStorageDirectory();
        }
      } else {
        targetDir = await getApplicationDocumentsDirectory();
      }

      targetDir ??= await getTemporaryDirectory();

      final file = File('${targetDir.path}/$filename');
      await file.writeAsString(icsContent);

      if (context.mounted) {
        CustomToast.showSuccess(
          context,
          'Saved $filename to ${Platform.isAndroid ? "Downloads" : "Documents"}',
        );
      }
    } catch (e) {
      if (context.mounted) {
        CustomToast.showError(context, 'Failed to save file: $e');
      }
    }
  }
}
