import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import '../../services/datesheet_parser.dart';
import '../../services/datesheet_storage.dart';
import '../../services/home_widget_service.dart';
import '../../services/transcript_storage.dart';
import '../../widgets/custom_toast.dart';
import '../../utils/calendar_utils.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/hero_card.dart';

class DatesheetScreen extends StatefulWidget {
  const DatesheetScreen({super.key});

  @override
  State<DatesheetScreen> createState() => _DatesheetScreenState();
}

class _DatesheetScreenState extends State<DatesheetScreen> {
  Uint8List? _fileBytes;
  String? _fileName;

  List<DatesheetEvent>? _events;
  bool _isLoading = false;
  String? _error;
  String _activeFilter = 'All'; // 'All', 'Theory', 'Lab'

  final GlobalKey _tableBoundaryKey = GlobalKey();

  static Color get _accent => AppPalette.accentNow; // Emerald Green
  static Color get _ink => AppPalette.isDarkNow ? AppPalette.dText : AppPalette.ink; // Dark Slate
  static Color get _muted => AppPalette.isDarkNow ? AppPalette.dMuted : AppPalette.muted; // Cool Gray

  @override
  void initState() {
    super.initState();
    _loadSavedDatesheet();
  }

  Future<void> _loadSavedDatesheet() async {
    final events = await DatesheetStorage.load();
    if (events != null && mounted) {
      setState(() {
        _events = events;
      });
    }
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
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
            _fileBytes = bytes;
            _fileName = file.name;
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

  void _clearFile() {
    setState(() {
      _fileBytes = null;
      _fileName = null;
      _error = null;
    });
  }

  Future<void> _generateDatesheet() async {
    if (_fileBytes == null) {
      setState(() {
        _error = 'Please upload a datesheet Excel file first.';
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

      final parsedEvents = DatesheetParser.parse(
        fileBytes: _fileBytes!,
        registeredCourses: registeredCourses,
      );

      setState(() {
        _events = parsedEvents;
        _isLoading = false;
      });
      
      await DatesheetStorage.save(parsedEvents);
      await HomeWidgetService.updateNextClassWidget();
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = 'Error processing datesheet: $e';
      });
    }
  }

  void _resetScreen() async {
    setState(() {
      _fileBytes = null;
      _fileName = null;
      _events = null;
      _error = null;
      _activeFilter = 'All';
    });
    
    await DatesheetStorage.clear();
    await HomeWidgetService.updateNextClassWidget();
  }

  static const _monthIndex = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };
  static const _monthShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// Parses "12-Dec-2026", "12 December 2026" or "12/12/2026". Null when unreadable.
  static DateTime? _parseExamDate(String raw) {
    final parts = raw.trim().split(RegExp(r'[-/\s,]+'));
    if (parts.length < 2) return null;
    final day = int.tryParse(parts[0]);
    final monthRaw = parts[1].toLowerCase();
    final month = int.tryParse(monthRaw) ?? _monthIndex[monthRaw.length >= 3 ? monthRaw.substring(0, 3) : monthRaw];
    if (day == null || month == null || month < 1 || month > 12) return null;
    var year = parts.length >= 3 ? int.tryParse(parts[2]) ?? DateTime.now().year : DateTime.now().year;
    if (year < 100) year += 2000;
    return DateTime(year, month, day);
  }

  static String _shortDate(DateTime d) => '${d.day} ${_monthShort[d.month - 1]}';

  Future<void> _exportTableToGallery() async {
    try {
      bool hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        hasAccess = await Gal.requestAccess();
      }
      if (!mounted) return;
      if (!hasAccess) {
        CustomToast.showError(context, 'Gallery save permission is required to download the datesheet.');
        return;
      }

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
                  Text('Saving image…'),
                ],
              ),
            ),
          ),
        ),
      );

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

      if (mounted) Navigator.pop(context);

      await Gal.putImageBytes(pngBytes);

      if (mounted) {
        CustomToast.showSuccess(context, 'Datesheet saved to your gallery');
      }
    } catch (e) {
      debugPrint("Export table to gallery error: $e");
      if (mounted) {
        CustomToast.showError(context, 'Failed to save to gallery: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final list = _events ?? [];
    final filteredList = list.where((event) {
      final isLab = event.type == 'LAB';
      if (_activeFilter == 'Theory') return !isLab;
      if (_activeFilter == 'Lab') return isLab;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text('Exam datesheet', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
        actions: [
          if (_events != null)
            IconButton(
              tooltip: 'Use a different datesheet',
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
                      Text('Finding your exams…', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                      const SizedBox(height: 4),
                      Text('Matching the datesheet with your courses.', style: TextStyle(fontSize: 13, color: t.muted)),
                    ],
                  ),
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _events == null ? _buildUploadView(t) : _buildTimelineView(t, list, filteredList),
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
        title: const Text('Use a different datesheet?'),
        content: Text('Your current exam list will be cleared so you can upload a new file.', style: TextStyle(color: t.muted)),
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

    final icsContent = CalendarUtils.generateDatesheetIcs(_events!);
    await CalendarUtils.exportAndShare(context, icsContent, 'exam_datesheet.ics');
  }

  Widget _buildUploadView(_Tones t) {
    final picked = _fileName != null;
    return Column(
      key: const ValueKey('upload_view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          'Find your exams',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.15, color: t.ink),
        ),
        const SizedBox(height: 6),
        Text(
          "Upload the university's Excel datesheet. Flex Connect picks out the exams for the courses on your transcript.",
          style: TextStyle(fontSize: 14, color: t.muted, height: 1.5),
        ),
        const SizedBox(height: 24),
        _Step(
          number: 1,
          title: 'Choose the datesheet file',
          tones: t,
          child: Material(
            color: t.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: picked ? BorderSide(color: t.accent, width: 1.5) : BorderSide.none),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: picked ? null : _pickFile,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                child: Row(
                  children: [
                    Icon(picked ? Icons.description_outlined : Icons.upload_file_rounded, size: 22, color: picked ? t.accent : t.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            picked ? _fileName! : 'Tap to choose a file',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: t.ink),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(picked ? 'Ready to scan' : '.xlsx or .xls', style: TextStyle(fontSize: 12, color: t.muted)),
                        ],
                      ),
                    ),
                    if (picked)
                      IconButton(
                        tooltip: 'Remove file',
                        icon: Icon(Icons.close_rounded, size: 20, color: t.muted),
                        onPressed: _clearFile,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _Step(
          number: 2,
          title: 'Match it with your courses',
          tones: t,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Uses the courses from your latest synced semester.',
                style: TextStyle(fontSize: 13, color: t.muted),
              ),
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
                onPressed: picked ? _generateDatesheet : _pickFile,
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                child: Text(picked ? 'Find my exams' : 'Choose a file first'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineView(_Tones t, List<DatesheetEvent> all, List<DatesheetEvent> filteredList) {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final dated = [for (final e in all) (e, _parseExamDate(e.date))];
    final upcoming = dated.where((p) => p.$2 != null && !p.$2!.isBefore(todayDate)).toList()
      ..sort((a, b) => a.$2!.compareTo(b.$2!));
    final allDates = dated.map((p) => p.$2).whereType<DateTime>().toList()..sort();

    return Column(
      key: const ValueKey('timeline_view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        _buildNextExam(t, upcoming.isEmpty ? null : upcoming.first, todayDate, all.isEmpty),
        if (allDates.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            '${all.length} ${all.length == 1 ? 'exam' : 'exams'}, ${_shortDate(allDates.first)} to ${_shortDate(allDates.last)}'
            '${upcoming.length < all.length ? '   ${all.length - upcoming.length} done' : ''}',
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
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: Text('All exams', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: t.ink)),
            ),
            _buildTabsFilter(t),
          ],
        ),
        const SizedBox(height: 12),
        if (filteredList.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
            child: Column(
              children: [
                Icon(Icons.event_busy_outlined, size: 32, color: t.muted),
                const SizedBox(height: 10),
                Text(
                  all.isEmpty ? 'None of your courses are on this datesheet' : 'No ${_activeFilter.toLowerCase()} exams',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  all.isEmpty ? 'Check that you uploaded the right file.' : 'Switch the filter to see the others.',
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
                for (var i = 0; i < filteredList.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: t.border, indent: 76),
                  _buildExamRow(t, filteredList[i], todayDate),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildNextExam(_Tones t, (DatesheetEvent, DateTime?)? next, DateTime today, bool none) {
    if (next == null) {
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
                none ? 'No exams found for your courses' : 'All your exams are done',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink),
              ),
            ),
          ],
        ),
      );
    }

    final (event, date) = next;
    final days = date!.difference(today).inDays;
    final when = days == 0 ? 'Exam today' : (days == 1 ? 'Next exam tomorrow' : 'Next exam in $days days');
    const fg = HeroCard.fg;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: HeroCard.fill(Theme.of(context).brightness == Brightness.dark), borderRadius: BorderRadius.circular(26)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(when, style: TextStyle(fontSize: 13, color: fg.withValues(alpha: 0.72))),
          const SizedBox(height: 6),
          Text(event.courseName, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.2, color: fg)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              for (final (label, value) in [
                ('Date', '${event.day.isNotEmpty ? '${event.day}, ' : ''}${_shortDate(date)}'),
                ('Time', event.time),
                if (event.section.isNotEmpty) ('Section', event.section),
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

  Widget _buildExamRow(_Tones t, DatesheetEvent event, DateTime today) {
    final date = _parseExamDate(event.date);
    final isPast = date != null && date.isBefore(today);
    final isLab = event.type == 'LAB';
    final ink = isPast ? t.muted : t.ink;
    final details = [
      if (event.courseCode.isNotEmpty) event.courseCode,
      if (event.section.isNotEmpty) 'Section ${event.section}',
      event.time,
    ].join('   ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                Text(
                  date != null ? '${date.day}' : event.date,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.1, color: ink),
                ),
                if (date != null) Text(_monthShort[date.month - 1], style: TextStyle(fontSize: 12, color: t.muted)),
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
                    Text(event.courseName, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.25, color: ink)),
                    if (isLab)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(999)),
                        child: Text('Lab', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: t.accent)),
                      ),
                    if (isPast) Text('Done', style: TextStyle(fontSize: 12, color: t.muted)),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${event.day.isNotEmpty ? '${event.day}   ' : ''}$details',
                  style: TextStyle(fontSize: 12, color: t.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportTableWidget(bool isDark, List<DatesheetEvent> events) {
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
                    'Official exam datesheet',
                    style: TextStyle(
                      color: _accent,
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
          const SizedBox(height: 40),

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
                  1: FlexColumnWidth(1.4), // Day
                  2: FlexColumnWidth(1.6), // Time
                  3: FlexColumnWidth(1.4), // Code
                  4: FlexColumnWidth(3.0), // Subject Name
                  5: FlexColumnWidth(1.0), // Sec
                },
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  TableRow(
                    decoration: BoxDecoration(
                      color: headerBg,
                    ),
                    children: [
                      _buildTableHeaderCell('Date', isDark),
                      _buildTableHeaderCell('Day', isDark),
                      _buildTableHeaderCell('Time', isDark),
                      _buildTableHeaderCell('Code', isDark),
                      _buildTableHeaderCell('Course / type', isDark),
                      _buildTableHeaderCell('Section', isDark),
                    ],
                  ),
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
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          child: Text(
                            event.date,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          child: Text(
                            event.day,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          child: Text(
                            event.time,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          child: Text(
                            event.courseCode,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  event.courseName,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildTypeBadge(event.type),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          child: Text(
                            event.section,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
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

  Widget _buildTypeBadge(String type) {
    final isLab = type == 'LAB';
    final color = isLab ? AppPalette.success : AppPalette.accentNow;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        type,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

/// Resolved colors for the active theme.
class _Tones {
  _Tones(bool d)
      : ink = d ? AppPalette.dText : AppPalette.ink,
        muted = d ? AppPalette.dMuted : AppPalette.muted,
        surface = d ? AppPalette.dSurface : AppPalette.surface,
        fill = d ? AppPalette.dBg : AppPalette.fill,
        border = d ? AppPalette.dBorder : AppPalette.border,
        accent = AppPalette.accent(d),
        accentSoft = d ? AppPalette.dAccentSoft : AppPalette.accentSoft,
        onAccent = AppPalette.onAccent(d),
        danger = d ? AppPalette.dDanger : AppPalette.danger,
        dangerSoft = d ? AppPalette.dDangerSoft : AppPalette.dangerSoft;

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, surface, fill, border, accent, accentSoft, onAccent, danger, dangerSoft;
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
