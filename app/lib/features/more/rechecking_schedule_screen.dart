import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import '../../models/timetable_models.dart';
import '../../services/pdf_schedule_parser.dart';
import '../../services/transcript_storage.dart';
import '../../widgets/custom_toast.dart';
import '../../utils/calendar_utils.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/hero_card.dart';

class RecheckingScheduleScreen extends StatefulWidget {
  const RecheckingScheduleScreen({super.key});

  @override
  State<RecheckingScheduleScreen> createState() => _RecheckingScheduleScreenState();
}

class _RecheckingScheduleScreenState extends State<RecheckingScheduleScreen> {
  final GlobalKey _tableBoundaryKey = GlobalKey();
  Uint8List? _coursePdfBytes;
  String? _coursePdfName;
  Uint8List? _labPdfBytes;
  String? _labPdfName;

  List<TimetableDayEvent>? _events;
  bool _isLoading = false;
  String? _error;
  String _activeFilter = 'All'; // 'All', 'Theory', 'Lab'

  static Color get _accent => AppPalette.accentNow; // Royal Blue
  static Color get _ink => AppPalette.isDarkNow ? AppPalette.dText : AppPalette.ink; // Dark Slate
  static Color get _muted => AppPalette.isDarkNow ? AppPalette.dMuted : AppPalette.muted; // Cool Gray

  Future<void> _pickFile(bool isLab) async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        Uint8List? bytes = file.bytes;

        // On mobile, bytes might be null. Try reading path if available
        if (bytes == null && file.path != null) {
          bytes = await File(file.path!).readAsBytes();
        }

        if (bytes != null) {
          setState(() {
            if (isLab) {
              _labPdfBytes = bytes;
              _labPdfName = file.name;
            } else {
              _coursePdfBytes = bytes;
              _coursePdfName = file.name;
            }
            _error = null;
          });
        } else {
          setState(() {
            _error = 'Could not read file contents. Please try again.';
          });
        }
      }
    } catch (e) {
      setState(() {
        _error = 'Error picking file: $e';
      });
    }
  }

  void _clearFile(bool isLab) {
    setState(() {
      if (isLab) {
        _labPdfBytes = null;
        _labPdfName = null;
      } else {
        _coursePdfBytes = null;
        _coursePdfName = null;
      }
      _error = null;
    });
  }

  Future<void> _generateSchedule() async {
    if (_coursePdfBytes == null && _labPdfBytes == null) {
      setState(() {
        _error = 'Please upload at least one PDF schedule first.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final transcript = await TranscriptStorage.load();
      if (transcript == null || transcript.semesters.isEmpty) {
        setState(() {
          _isLoading = false;
          _error = 'No transcript data found. Please sync your portal/transcript first.';
        });
        return;
      }

      final latestSemester = transcript.semesters.last;
      final registeredCourses = latestSemester.courses;

      if (registeredCourses.isEmpty) {
        setState(() {
          _isLoading = false;
          _error = 'No registered courses found in your latest semester (${latestSemester.name}).';
        });
        return;
      }

      final List<TimetableDayEvent> parsedEvents = [];

      if (_coursePdfBytes != null) {
        final courseEvents = PdfScheduleParser.parse(
          pdfBytes: _coursePdfBytes!,
          registeredCourses: registeredCourses,
        );
        parsedEvents.addAll(courseEvents);
      }

      if (_labPdfBytes != null) {
        final labEvents = PdfScheduleParser.parse(
          pdfBytes: _labPdfBytes!,
          registeredCourses: registeredCourses,
        );
        parsedEvents.addAll(labEvents);
      }

      // De-duplicate final list by day, time, course, and room
      final Map<String, TimetableDayEvent> uniqueMap = {};
      for (final e in parsedEvents) {
        final key = '${e.day}_${e.time}_${e.course}_${e.room}';
        uniqueMap[key] = e;
      }
      final uniqueEvents = uniqueMap.values.toList();

      // Sort chronologically using our helpers
      uniqueEvents.sort((a, b) {
        final dateA = _parseDateString(a.day);
        final dateB = _parseDateString(b.day);
        final dateCompare = dateA.compareTo(dateB);
        if (dateCompare != 0) return dateCompare;

        final timeA = _parseStartTimeMinutes(a.time);
        final timeB = _parseStartTimeMinutes(b.time);
        return timeA.compareTo(timeB);
      });

      setState(() {
        _events = uniqueEvents;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = 'Error processing PDF: $e';
      });
    }
  }

  DateTime _parseDateString(String dayStr) {
    try {
      final datePart = dayStr.split('|').first.trim();
      final parts = datePart.split(RegExp(r'[\s,]+'));
      if (parts.length >= 4) {
        final day = int.tryParse(parts[1]) ?? 1;
        final monthName = parts[2].toLowerCase();
        final year = int.tryParse(parts[3]) ?? DateTime.now().year;

        const months = {
          'jan': 1, 'january': 1,
          'feb': 2, 'february': 2,
          'mar': 3, 'march': 3,
          'apr': 4, 'april': 4,
          'may': 5,
          'jun': 6, 'june': 6,
          'jul': 7, 'july': 7,
          'aug': 8, 'august': 8,
          'sep': 9, 'september': 9,
          'oct': 10, 'october': 10,
          'nov': 11, 'november': 11,
          'dec': 12, 'december': 12,
        };

        final month = months[monthName] ?? 1;
        return DateTime(year, month, day);
      }
    } catch (_) {}
    return DateTime(2099, 12, 31);
  }

  int _parseStartTimeMinutes(String timeStr) {
    try {
      final startPart = timeStr.split('-').first.trim();
      final isPM = timeStr.toLowerCase().contains('pm') && !startPart.toLowerCase().contains('am');
      final timeParts = startPart.split(':');
      if (timeParts.length == 2) {
        int hour = int.tryParse(timeParts[0]) ?? 0;
        final minute = int.tryParse(timeParts[1]) ?? 0;
        if (isPM && hour != 12) hour += 12;
        if (!isPM && hour == 12) hour = 0;
        return hour * 60 + minute;
      }
    } catch (_) {}
    return 0;
  }

  String _getMonthAbbr(String dayStr) {
    try {
      final datePart = dayStr.split('|').first.trim();
      final parts = datePart.split(RegExp(r'[\s,]+'));
      if (parts.length >= 3) {
        final month = parts[2];
        if (month.length > 3) {
          return month.substring(0, 3).toUpperCase();
        }
        return month.toUpperCase();
      }
    } catch (_) {}
    return 'EXAM';
  }

  String _getDayNum(String dayStr) {
    try {
      final datePart = dayStr.split('|').first.trim();
      final parts = datePart.split(RegExp(r'[\s,]+'));
      if (parts.length >= 2) {
        return parts[1].padLeft(2, '0');
      }
    } catch (_) {}
    return '--';
  }

  String _getYear(String dayStr) {
    try {
      final datePart = dayStr.split('|').first.trim();
      final parts = datePart.split(RegExp(r'[\s,]+'));
      if (parts.length >= 4) {
        return parts[3];
      }
    } catch (_) {}
    return '';
  }

  String _getDayName(String dayStr) {
    try {
      final datePart = dayStr.split('|').first.trim();
      final parts = datePart.split(RegExp(r'[\s,]+'));
      if (parts.isNotEmpty) {
        return parts[0];
      }
    } catch (_) {}
    return dayStr.split('|').first;
  }

  void _resetScreen() {
    setState(() {
      _coursePdfBytes = null;
      _coursePdfName = null;
      _labPdfBytes = null;
      _labPdfName = null;
      _events = null;
      _error = null;
      _activeFilter = 'All';
    });
  }

  static bool _isLabEvent(TimetableDayEvent e) =>
      e.course.toLowerCase().contains('lab') || e.room.toLowerCase().contains('lab');

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final list = _events ?? [];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text('Rechecking', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
        actions: [
          if (_events != null)
            IconButton(
              tooltip: 'Use different PDFs',
              icon: Icon(Icons.upload_file_rounded, color: t.ink),
              onPressed: _confirmReset,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          _isLoading
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: t.accent),
                      const SizedBox(height: 16),
                      Text('Finding your slots…', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                      const SizedBox(height: 4),
                      Text('Matching the PDFs with your courses.', style: TextStyle(fontSize: 13, color: t.muted)),
                    ],
                  ),
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _events == null ? _buildUploadView(t) : _buildTimelineView(t),
                    ),
                  ],
                ),
          if (_events != null && _events!.isNotEmpty)
            Positioned(
              left: -9999,
              top: -9999,
              child: RepaintBoundary(
                key: _tableBoundaryKey,
                child: _buildExportTableWidget(Theme.of(context).brightness == Brightness.dark, list),
              ),
            ),
        ],
      ),
    );
  }

  void _confirmReset() {
    final t = _Tones.of(context);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Use different PDFs?'),
        content: Text('Your current rechecking list will be cleared so you can upload new files.', style: TextStyle(color: t.muted)),
        actions: [
          TextButton(child: const Text('Cancel'), onPressed: () => Navigator.pop(context)),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: t.danger),
            onPressed: () {
              Navigator.pop(context);
              _resetScreen();
            },
            child: const Text('Clear and upload'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportToCalendar() async {
    if (_events == null || _events!.isEmpty) return;

    final icsContent = CalendarUtils.generateRecheckingIcs(_events!);
    await CalendarUtils.exportAndShare(context, icsContent, 'rechecking_schedule.ics');
  }

  Widget _filePicker(_Tones t, {required String label, required String? fileName, required bool isLab}) {
    final picked = fileName != null;
    return Material(
      color: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: picked ? BorderSide(color: t.accent, width: 1.5) : BorderSide.none),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: picked ? null : () => _pickFile(isLab),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            children: [
              Icon(picked ? Icons.picture_as_pdf_outlined : Icons.upload_file_rounded, size: 22, color: picked ? t.accent : t.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: t.ink)),
                    Text(
                      picked ? fileName : 'Tap to choose a PDF',
                      style: TextStyle(fontSize: 12, color: picked ? t.accent : t.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (picked)
                IconButton(
                  tooltip: 'Remove $label',
                  icon: Icon(Icons.close_rounded, size: 20, color: t.muted),
                  onPressed: () => _clearFile(isLab),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUploadView(_Tones t) {
    final hasAny = _coursePdfBytes != null || _labPdfBytes != null;
    return Column(
      key: const ValueKey('upload_view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          'Find your rechecking slots',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.15, color: t.ink),
        ),
        const SizedBox(height: 6),
        Text(
          'Upload the rechecking PDFs the university shares. Flex Connect picks out the slots for your courses.',
          style: TextStyle(fontSize: 14, color: t.muted, height: 1.5),
        ),
        const SizedBox(height: 24),
        _Step(
          number: 1,
          title: 'Choose one or both PDFs',
          tones: t,
          child: Column(
            children: [
              _filePicker(t, label: 'Theory courses', fileName: _coursePdfName, isLab: false),
              const SizedBox(height: 8),
              _filePicker(t, label: 'Labs', fileName: _labPdfName, isLab: true),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _Step(
          number: 2,
          title: 'Match them with your courses',
          tones: t,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Uses the courses from your latest synced semester.', style: TextStyle(fontSize: 13, color: t.muted)),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: t.dangerSoft, borderRadius: BorderRadius.circular(14)),
                  child: Text(_error!, style: TextStyle(fontSize: 13, color: t.danger, height: 1.4)),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: hasAny ? _generateSchedule : () => _pickFile(false),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
                child: Text(hasAny ? 'Find my slots' : 'Choose a PDF first'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineView(_Tones t) {
    final all = _events ?? [];
    final filtered = all.where((e) {
      if (_activeFilter == 'Theory') return !_isLabEvent(e);
      if (_activeFilter == 'Lab') return _isLabEvent(e);
      return true;
    }).toList();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final unknown = DateTime(2099, 12, 31);
    final dates = [for (final e in all) _parseDateString(e.day.split('|').first)];
    final known = dates.where((d) => d != unknown).toList()..sort();
    TimetableDayEvent? next;
    DateTime? nextDate;
    for (var i = 0; i < all.length; i++) {
      if (dates[i] != unknown && !dates[i].isBefore(today)) {
        next = all[i];
        nextDate = dates[i];
        break; // events are already sorted by date
      }
    }
    final doneCount = known.where((d) => d.isBefore(today)).length;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String short(DateTime d) => '${d.day} ${months[d.month - 1]}';

    return Column(
      key: const ValueKey('timeline_view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        _buildNextSlot(t, next, nextDate, today, all.isEmpty),
        if (known.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            '${all.length} ${all.length == 1 ? 'slot' : 'slots'}, ${short(known.first)} to ${short(known.last)}'
            '${doneCount > 0 ? '   $doneCount done' : ''}',
            style: TextStyle(fontSize: 13, color: t.muted),
          ),
        ],
        if (all.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exportToCalendar,
                  icon: const Icon(Icons.event_available_outlined, size: 18),
                  label: const Text('Add to calendar'),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 13, fontWeight: FontWeight.w500)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exportTableToGallery,
                  icon: const Icon(Icons.image_outlined, size: 18),
                  label: const Text('Save as image'),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 13, fontWeight: FontWeight.w500)),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text('All slots', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: t.ink)),
            ),
            _buildTabsFilter(t),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
            child: Column(
              children: [
                Icon(Icons.event_busy_outlined, size: 32, color: t.muted),
                const SizedBox(height: 10),
                Text(
                  all.isEmpty ? 'None of your courses are in these PDFs' : 'No ${_activeFilter.toLowerCase()} slots',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  all.isEmpty ? 'Check that you uploaded the right files.' : 'Switch the filter to see the others.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
            child: Column(
              children: [
                for (var i = 0; i < filtered.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: t.border, indent: 76),
                  _buildSlotRow(t, filtered[i], today),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildNextSlot(_Tones t, TimetableDayEvent? next, DateTime? date, DateTime today, bool none) {
    if (next == null || date == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
        child: Row(
          children: [
            Icon(none ? Icons.event_busy_outlined : Icons.check_circle_outline_rounded, size: 22, color: t.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                none ? 'No rechecking slots found for your courses' : 'All your rechecking slots are done',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink),
              ),
            ),
          ],
        ),
      );
    }

    final days = date.difference(today).inDays;
    final when = days == 0 ? 'Rechecking today' : (days == 1 ? 'Next rechecking tomorrow' : 'Next rechecking in $days days');
    const fg = HeroCard.fg;
    final showing = next.day.split('|').first.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: HeroCard.fill(Theme.of(context).brightness == Brightness.dark), borderRadius: BorderRadius.circular(26)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(when, style: TextStyle(fontSize: 13, color: fg.withValues(alpha: 0.72))),
          const SizedBox(height: 6),
          Text(next.course, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.2, color: fg)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              for (final (label, value) in [
                ('Date', '${_getDayName(showing)}, ${int.tryParse(_getDayNum(showing)) ?? _getDayNum(showing)} ${_capitalized(_getMonthAbbr(showing))}'),
                ('Time', next.time),
                if (next.room.isNotEmpty) ('Venue', next.room),
                if (next.teacher.isNotEmpty) ('Teacher', next.teacher),
              ])
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(fontSize: 12, color: fg.withValues(alpha: 0.72))),
                    const SizedBox(height: 2),
                    Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: fg)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _capitalized(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();

  Widget _buildTabsFilter(_Tones t) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tab in const ['All', 'Theory', 'Lab'])
            Semantics(
              selected: _activeFilter == tab,
              button: true,
              child: InkWell(
                onTap: () => setState(() => _activeFilter = tab),
                borderRadius: BorderRadius.circular(999),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _activeFilter == tab ? t.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    tab,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _activeFilter == tab ? t.onAccent : t.muted),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSlotRow(_Tones t, TimetableDayEvent event, DateTime today) {
    final parts = event.day.split('|');
    final showing = parts.first.trim();
    final examDate = parts.length > 1 ? parts[1].trim() : null;
    final date = _parseDateString(showing);
    final isPast = date != DateTime(2099, 12, 31) && date.isBefore(today);
    final ink = isPast ? t.muted : t.ink;
    final section = event.originalSection.isNotEmpty ? event.originalSection : event.section;
    final details = [
      _getDayName(showing),
      event.time,
      if (event.room.isNotEmpty) event.room,
    ].join('   ');
    final people = [
      if (section.isNotEmpty) 'Section $section',
      if (event.teacher.isNotEmpty) event.teacher,
    ].join('   ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                Text(
                  '${int.tryParse(_getDayNum(showing)) ?? _getDayNum(showing)}',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.1, color: ink),
                ),
                Text(_capitalized(_getMonthAbbr(showing)), style: TextStyle(fontSize: 12, color: t.muted)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(event.course, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.25, color: ink)),
                    if (_isLabEvent(event))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(999)),
                        child: Text('Lab', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: t.accent)),
                      ),
                    if (isPast) Text('Done', style: TextStyle(fontSize: 12, color: t.muted)),
                  ],
                ),
                const SizedBox(height: 3),
                Text(details, style: TextStyle(fontSize: 12, color: t.muted)),
                if (people.isNotEmpty) Text(people, style: TextStyle(fontSize: 12, color: t.muted)),
                if (examDate != null && examDate.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Exam was on $examDate', style: TextStyle(fontSize: 12, color: t.faint)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportTableWidget(bool isDark, List<TimetableDayEvent> events) {
    final bgColor = isDark ? AppPalette.dBg : AppPalette.bg;
    final cardColor = isDark ? AppPalette.dSurface : Colors.white;
    final headerBg = isDark ? AppPalette.dSurface : AppPalette.fill;
    final textColor = isDark ? AppPalette.dText : _ink;
    final subtitleColor = isDark ? AppPalette.dFaint : _muted;
    final borderColor = isDark ? AppPalette.dBorder : AppPalette.border;

    return Container(
      width: 1000,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: bgColor,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FLEX CONNECT',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Exam rechecking schedule',
                    style: TextStyle(
                      color: AppPalette.warningDeep, // Amber-orange highlight
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Generated on',
                    style: TextStyle(
                      color: subtitleColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateTime.now().toString().substring(0, 16),
                    style: TextStyle(
                      color: textColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 28),

          // Schedule Table
          Container(
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(22),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Table(
                columnWidths: const {
                  0: FlexColumnWidth(1.6), // Date
                  1: FlexColumnWidth(1.5), // Time
                  2: FlexColumnWidth(3.2), // Course Info
                  3: FlexColumnWidth(1.3), // Venue
                  4: FlexColumnWidth(1.8), // Original Exam
                },
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  // Table Header Row
                  TableRow(
                    decoration: BoxDecoration(
                      color: headerBg,
                    ),
                    children: [
                      _buildTableHeaderCell('Date', isDark),
                      _buildTableHeaderCell('Time', isDark),
                      _buildTableHeaderCell('Course / details', isDark),
                      _buildTableHeaderCell('Venue', isDark),
                      _buildTableHeaderCell('Original exam', isDark),
                    ],
                  ),
                  // Table Body Rows
                  ...events.asMap().entries.map((entry) {
                    final index = entry.key;
                    final event = entry.value;
                    final isEven = index % 2 == 0;
                    final rowBg = isEven 
                        ? Colors.transparent 
                        : (isDark ? AppPalette.dSurface : AppPalette.bg);

                    return TableRow(
                      decoration: BoxDecoration(
                        color: rowBg,
                        border: Border(
                          bottom: BorderSide(
                            color: borderColor,
                            width: index == events.length - 1 ? 0 : 1.0,
                          ),
                        ),
                      ),
                      children: [
                        // Date Column
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _getDayName(event.day.split('|')[0]),
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${_getDayNum(event.day.split('|')[0])} ${_getMonthAbbr(event.day.split('|')[0])} ${_getYear(event.day.split('|')[0])}',
                                style: TextStyle(
                                  color: subtitleColor,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Time Column
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          child: Text(
                            event.time,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        // Course & Teacher
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      event.course,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildTypeBadge(event.course, event.room),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Sec: ${event.originalSection.isNotEmpty ? event.originalSection : event.section}  •  ${event.teacher}',
                                style: TextStyle(
                                  color: subtitleColor,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Venue
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppPalette.danger.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              event.room,
                              style: TextStyle(
                                color: AppPalette.danger,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        // Original Exam
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          child: Text(
                            event.day.split('|').length > 1 ? event.day.split('|')[1].trim() : 'N/A',
                            style: TextStyle(
                              color: isDark ? AppPalette.dAccent : AppPalette.accentDeep,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          // Footer
          Align(
            alignment: Alignment.center,
            child: Text(
              'Flex Connect Utility System - Keep track of your exam schedules efficiently.',
              style: TextStyle(
                color: subtitleColor,
                fontSize: 11,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableHeaderCell(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Text(
        text,
        style: TextStyle(
          color: isDark ? AppPalette.dFaint : AppPalette.text2,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
      ),
    );
  }

  Widget _buildTypeBadge(String courseName, String roomName) {
    final isLab = courseName.toLowerCase().contains('lab') ||
        courseName.toLowerCase().contains('laboratory') ||
        roomName.toLowerCase().contains('lab');

    final color = isLab ? AppPalette.success : AppPalette.accentNow;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        isLab ? 'Lab' : 'Theory',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Future<void> _exportTableToGallery() async {
    try {
      // Check for permission first
      bool hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        hasAccess = await Gal.requestAccess();
      }
      if (!mounted) return;
      if (!hasAccess) {
        CustomToast.showError(context, 'Gallery save permission is required to download the schedule.');
        return;
      }

      // Show progress dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: _accent),
                  SizedBox(height: 12),
                  Text('Generating schedule image...'),
                ],
              ),
            ),
          ),
        ),
      );

      // Delay to ensure the repaint boundary is rendered
      await Future.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;

      final boundary = _tableBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        Navigator.pop(context);
        throw Exception("Could not locate schedule table boundary renderer.");
      }

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        if (mounted) Navigator.pop(context);
        throw Exception("Failed to extract image byte data.");
      }
      final pngBytes = byteData.buffer.asUint8List();

      // Close loading dialog
      if (mounted) Navigator.pop(context);

      // Save to gallery
      await Gal.putImageBytes(pngBytes);

      if (mounted) {
        CustomToast.showSuccess(context, 'Schedule saved to your gallery');
      }
    } catch (e) {
      debugPrint("Export table to gallery error: $e");
      if (mounted) {
        CustomToast.showError(context, 'Failed to save to gallery: $e');
      }
    }
  }
}

/// Resolved colors for the active theme.
class _Tones {
  _Tones(bool d)
      : ink = d ? AppPalette.dText : AppPalette.ink,
        muted = d ? AppPalette.dMuted : AppPalette.muted,
        faint = d ? AppPalette.dFaint : AppPalette.faint,
        surface = d ? AppPalette.dSurface : AppPalette.surface,
        fill = d ? AppPalette.dBg : AppPalette.fill,
        border = d ? AppPalette.dBorder : AppPalette.border,
        accent = AppPalette.accent(d),
        accentSoft = d ? AppPalette.dAccentSoft : AppPalette.accentSoft,
        onAccent = AppPalette.onAccent(d),
        danger = d ? AppPalette.dDanger : AppPalette.danger,
        dangerSoft = d ? AppPalette.dDangerSoft : AppPalette.dangerSoft;

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, faint, surface, fill, border, accent, accentSoft, onAccent, danger, dangerSoft;
}

/// A numbered step in the upload flow (the steps really are a sequence).
class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.child, required this.tones});

  final int number;
  final String title;
  final Widget child;
  final _Tones tones;

  @override
  Widget build(BuildContext context) {
    final t = tones;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: t.surface),
              child: Text('$number', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: t.ink)),
            ),
            const SizedBox(width: 10),
            Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}
