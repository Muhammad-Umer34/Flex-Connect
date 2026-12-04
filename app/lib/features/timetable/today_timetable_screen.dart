import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/timetable_models.dart';
import '../../services/timetable_storage.dart';
import '../../services/datesheet_storage.dart';
import '../../services/datesheet_parser.dart';
import '../../services/home_widget_service.dart';
import 'timetable_screen.dart';
import 'utils/timetable_utils.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/hero_card.dart';

class TodayTimetableScreen extends StatefulWidget {
  const TodayTimetableScreen({
    super.key,
    this.initialDay,
  });

  final String? initialDay;

  @override
  State<TodayTimetableScreen> createState() => _TodayTimetableScreenState();
}

class _TodayTimetableScreenState extends State<TodayTimetableScreen> {
  bool _isLoading = true;
  String? _section;
  String? _dept;
  List<TimetableDayEvent> _allEvents = [];
  List<DatesheetEvent> _datesheetEvents = [];

  late String _selectedDay;
  late final Timer _tickerTimer;
  DateTime _now = DateTime.now();


  final List<String> _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  @override
  void initState() {
    super.initState();
    _selectedDay = widget.initialDay ?? _getCurrentWeekdayName();
    _loadData();

    // Refresh time ticker every 30 seconds for live progress bar
    _tickerTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {
          _now = DateTime.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _tickerTimer.cancel();
    super.dispose();
  }

  String _getCurrentWeekdayName() {
    final weekday = DateTime.now().weekday;
    if (weekday >= 1 && weekday <= 6) {
      return _weekdays[weekday - 1];
    }
    return 'Monday';
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    final snapshot = await TimetableStorage.load();
    final dept = await TimetableStorage.loadSelectedDept();
    final section = await TimetableStorage.loadSelectedSection();
    final customEvents = await TimetableStorage.loadCustomEvents();
    final datesheet = await DatesheetStorage.load() ?? [];

    final events = <TimetableDayEvent>[];
    if (customEvents.isNotEmpty) {
      events.addAll(customEvents);
    } else if (snapshot != null && section != null) {
      for (final ev in snapshot.schedule) {
        if (ev.section.trim().toUpperCase() == section.trim().toUpperCase()) {
          events.add(ev);
        }
      }
    }

    if (mounted) {
      setState(() {
        _section = section;
        _dept = dept;
        _allEvents = events;
        _datesheetEvents = datesheet;
        _isLoading = false;
      });
    }
  }

  String _normalizeDay(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.startsWith('mon')) return 'Monday';
    if (lower.startsWith('tue')) return 'Tuesday';
    if (lower.startsWith('wed')) return 'Wednesday';
    if (lower.startsWith('thu')) return 'Thursday';
    if (lower.startsWith('fri')) return 'Friday';
    if (lower.startsWith('sat')) return 'Saturday';
    return raw.trim();
  }

  List<_ParsedDayClass> _getClassesForSelectedDay() {
    final dayEvents = _allEvents.where((e) => _normalizeDay(e.day).toLowerCase() == _selectedDay.toLowerCase()).toList();

    final parsed = dayEvents.map((e) {
      final range = _parseClassTime(e.time);
      return _ParsedDayClass(
        event: e,
        startMinutes: range?['start'] ?? 0,
        endMinutes: range?['end'] ?? 0,
      );
    }).where((c) => c.startMinutes > 0 && c.endMinutes > 0).toList();

    parsed.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return parsed;
  }

  Map<String, int>? _parseClassTime(String timeStr) {
    try {
      final parts = timeStr.split('-');
      if (parts.length != 2) return null;

      final startClean = parts[0].replaceAll(RegExp(r'[ap]m', caseSensitive: false), '').trim();
      final endClean = parts[1].replaceAll(RegExp(r'[ap]m', caseSensitive: false), '').trim();

      final startParts = startClean.split(':');
      final endParts = endClean.split(':');
      if (startParts.length != 2 || endParts.length != 2) return null;

      var startH = int.parse(startParts[0].trim());
      final startM = int.parse(startParts[1].trim());
      var endH = int.parse(endParts[0].trim());
      final endM = int.parse(endParts[1].trim());

      if (startH >= 1 && startH <= 7) startH += 12;
      if (endH >= 1 && endH <= 7) endH += 12;

      return {
        'start': startH * 60 + startM,
        'end': endH * 60 + endM,
      };
    } catch (_) {
      return null;
    }
  }

  DatesheetEvent? _getTodayExam() {
    final todayDate = DateTime(_now.year, _now.month, _now.day);
    for (final exam in _datesheetEvents) {
      final clean = exam.date.trim();
      final parts = clean.split(RegExp(r'[-/\s,]+'));
      if (parts.length >= 3) {
        final day = int.tryParse(parts[0]) ?? 1;
        final monthName = parts[1].toLowerCase();
        final year = int.tryParse(parts[2]) ?? _now.year;

        const months = {
          'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4,
          'may': 5, 'jun': 6, 'jul': 7, 'aug': 8,
          'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
        };
        final month = months[monthName.substring(0, monthName.length.clamp(0, 3))] ?? 1;
        if (day == todayDate.day && month == todayDate.month && year == todayDate.year) {
          return exam;
        }
      }
    }
    return null;
  }

  Future<void> _refresh() async {
    await _loadData();
    await HomeWidgetService.updateNextClassWidget();
  }

  void _openWeek() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const TimetableScreen()));
  }

  static String _humanMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return '$m min';
    return m == 0 ? '$h h' : '$h h $m min';
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);

    final isActualToday = _selectedDay.toLowerCase() == _getCurrentWeekdayName().toLowerCase();
    final todayExam = isActualToday ? _getTodayExam() : null;
    final classes = _getClassesForSelectedDay();
    final currentMinutes = _now.hour * 60 + _now.minute;

    _ParsedDayClass? ongoingClass;
    _ParsedDayClass? nextClass;
    var maxEndMinutes = 0;
    for (final c in classes) {
      if (c.endMinutes > maxEndMinutes) maxEndMinutes = c.endMinutes;
      if (isActualToday) {
        if (currentMinutes >= c.startMinutes && currentMinutes < c.endMinutes) {
          ongoingClass = c;
        } else if (currentMinutes < c.startMinutes && nextClass == null) {
          nextClass = c;
        }
      }
    }
    final allDone = isActualToday && classes.isNotEmpty && ongoingClass == null && nextClass == null && currentMinutes >= maxEndMinutes;

    final subtitle = [
      if (_section != null) _section!,
      if (_dept != null) getDeptFullName(_dept!),
    ].join('   ');

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Timetable', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
            if (subtitle.isNotEmpty)
              Text(subtitle, style: TextStyle(fontSize: 12, color: t.muted), overflow: TextOverflow.ellipsis),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Weekly timetable',
            icon: Icon(Icons.calendar_view_week_rounded, color: t.ink),
            onPressed: _openWeek,
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: Icon(Icons.refresh_rounded, color: t.muted),
            onPressed: _refresh,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              color: t.accent,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _buildDaySelector(t),
                  const SizedBox(height: 20),
                  if (todayExam != null) ...[
                    _buildExamBanner(todayExam, t),
                    const SizedBox(height: 12),
                  ],
                  if (isActualToday) ...[
                    if (ongoingClass != null)
                      _buildHeroLiveCard(ongoingClass, currentMinutes, nextClass)
                    else if (nextClass != null)
                      _buildHeroNextUpCard(nextClass, currentMinutes)
                    else if (allDone)
                      _buildQuietCard(t, Icons.check_circle_outline_rounded, 'Done for today', "You've finished all your classes.")
                    else if (classes.isEmpty && todayExam == null)
                      _buildQuietCard(t, Icons.coffee_outlined, 'No classes today', 'Nothing on your timetable for today.'),
                    const SizedBox(height: 20),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          _selectedDay,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: t.ink),
                        ),
                      ),
                      Text(
                        '${classes.length} ${classes.length == 1 ? 'class' : 'classes'}',
                        style: TextStyle(fontSize: 13, color: t.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (classes.isEmpty)
                    _buildEmptyScheduleCard(t)
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: t.surface,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < classes.length; i++) ...[
                            if (i > 0) Divider(height: 1, color: t.border, indent: 84),
                            _buildClassRow(classes[i], isActualToday, currentMinutes, t),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton.icon(
                      onPressed: _openWeek,
                      icon: const Icon(Icons.calendar_view_week_rounded, size: 18),
                      label: const Text('Open the weekly grid'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildDaySelector(_Tones t) {
    final currentDay = _getCurrentWeekdayName();
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          for (final day in _weekdays)
            Expanded(
              child: Builder(builder: (context) {
                final selected = day.toLowerCase() == _selectedDay.toLowerCase();
                final isToday = day.toLowerCase() == currentDay.toLowerCase();
                final fg = selected ? t.onAccent : t.ink;
                return Semantics(
                  selected: selected,
                  button: true,
                  label: isToday ? '$day, today' : day,
                  child: InkWell(
                    onTap: () => setState(() => _selectedDay = day),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 46,
                      decoration: BoxDecoration(
                        color: selected ? t.accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(day.substring(0, 3), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: fg)),
                          const SizedBox(height: 3),
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: isToday ? (selected ? t.onAccent : t.accent) : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _buildExamBanner(DatesheetEvent exam, _Tones t) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: t.warningSoft, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            exam.type.trim().isEmpty ? 'Exam today' : '${exam.type.trim()} exam today',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: t.warning),
          ),
          const SizedBox(height: 4),
          Text(exam.courseName, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink)),
          const SizedBox(height: 2),
          Text(exam.time, style: TextStyle(fontSize: 13, color: t.muted)),
        ],
      ),
    );
  }

  Widget _buildHeroLiveCard(_ParsedDayClass ongoing, int currentMinutes, _ParsedDayClass? next) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = HeroCard.fill(isDark);
    const fg = HeroCard.fg;
    final soft = fg.withValues(alpha: 0.72);
    final duration = (ongoing.endMinutes - ongoing.startMinutes).clamp(1, 480);
    final elapsed = (currentMinutes - ongoing.startMinutes).clamp(0, duration);
    final remaining = ongoing.endMinutes - currentMinutes;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('In class now, ${_humanMinutes(remaining)} left', style: TextStyle(fontSize: 13, color: soft)),
          const SizedBox(height: 6),
          Text(
            ongoing.event.course,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.2, color: fg),
          ),
          const SizedBox(height: 14),
          _Facts(
            facts: [
              ('Room', ongoing.event.room.isNotEmpty ? ongoing.event.room : 'TBA'),
              ('Time', ongoing.event.time),
            ],
            label: soft,
            value: fg,
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: elapsed / duration,
              minHeight: 3,
              backgroundColor: fg.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation<Color>(fg),
            ),
          ),
          if (next != null) ...[
            const SizedBox(height: 12),
            Text(
              'Next: ${next.event.course} at ${next.event.time.split('-').first.trim()}',
              style: TextStyle(fontSize: 12, color: soft),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeroNextUpCard(_ParsedDayClass next, int currentMinutes) {
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Next class in ${_humanMinutes(next.startMinutes - currentMinutes)}',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: HeroCard.sub),
          ),
          const SizedBox(height: 6),
          Text(
            next.event.course,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.2, color: HeroCard.fg),
          ),
          const SizedBox(height: 14),
          _Facts(
            facts: [
              ('Room', next.event.room.isNotEmpty ? next.event.room : 'TBA'),
              ('Time', next.event.time),
              if (next.event.section.isNotEmpty) ('Section', next.event.section),
            ],
            label: HeroCard.sub,
            value: HeroCard.fg,
          ),
        ],
      ),
    );
  }

  Widget _buildQuietCard(_Tones t, IconData icon, String title, String body) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: t.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                const SizedBox(height: 2),
                Text(body, style: TextStyle(fontSize: 13, color: t.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyScheduleCard(_Tones t) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Icon(Icons.event_busy_outlined, size: 32, color: t.muted),
          const SizedBox(height: 10),
          Text('No classes on $_selectedDay', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
          const SizedBox(height: 2),
          Text('Pick another day above.', style: TextStyle(fontSize: 13, color: t.muted)),
        ],
      ),
    );
  }

  Widget _buildClassRow(_ParsedDayClass item, bool isActualToday, int currentMinutes, _Tones t) {
    final isOngoing = isActualToday && currentMinutes >= item.startMinutes && currentMinutes < item.endMinutes;
    final isDone = isActualToday && currentMinutes >= item.endMinutes;
    final parts = item.event.time.split('-');
    final start = parts.first.trim();
    final end = parts.length > 1 ? parts[1].trim() : '';
    final titleColor = isDone ? t.muted : t.ink;
    final details = [
      item.event.room.isNotEmpty ? item.event.room : 'Room TBA',
      if (item.event.section.isNotEmpty) item.event.section,
    ].join('   ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(start, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: titleColor)),
                if (end.isNotEmpty) Text(end, style: TextStyle(fontSize: 12, color: t.muted)),
              ],
            ),
          ),
          Container(
            width: 2,
            height: 38,
            margin: const EdgeInsets.only(right: 14),
            decoration: BoxDecoration(
              color: isOngoing ? t.accent : t.border,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.event.course, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.25, color: titleColor)),
                const SizedBox(height: 2),
                Text(details, style: TextStyle(fontSize: 12, color: t.muted)),
              ],
            ),
          ),
          if (isOngoing)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(999)),
              child: Text('Now', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: t.accent)),
            )
          else if (isDone)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Text('Done', style: TextStyle(fontSize: 12, color: t.muted)),
            ),
        ],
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
        warning = d ? AppPalette.dWarning : AppPalette.warningDeep,
        warningSoft = d ? AppPalette.dWarningSoft : AppPalette.warningSoft;

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, surface, fill, border, accent, accentSoft, onAccent, warning, warningSoft;
}

/// Small label-over-value facts laid out in a row.
class _Facts extends StatelessWidget {
  const _Facts({required this.facts, required this.label, required this.value});

  final List<(String, String)> facts;
  final Color label;
  final Color value;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 24,
      runSpacing: 8,
      children: [
        for (final (name, text) in facts)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: TextStyle(fontSize: 12, color: label)),
              const SizedBox(height: 2),
              Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: value)),
            ],
          ),
      ],
    );
  }
}

class _ParsedDayClass {
  final TimetableDayEvent event;
  final int startMinutes;
  final int endMinutes;

  _ParsedDayClass({
    required this.event,
    required this.startMinutes,
    required this.endMinutes,
  });
}
