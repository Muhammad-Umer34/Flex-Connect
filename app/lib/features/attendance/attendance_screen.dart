import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/attendance_models.dart';
import '../../models/course_bunk_status.dart';
import '../../services/attendance_storage.dart';
import '../../services/semester_selection.dart';
import '../../widgets/hero_card.dart';
import '../../widgets/threshold_bar.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/page_header.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  AttendanceScreenState createState() => AttendanceScreenState();
}

class AttendanceScreenState extends State<AttendanceScreen> {
  AttendanceSnapshot? _snapshot;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAttendance();
    SemesterSelection.code.addListener(_loadAttendance);
  }

  @override
  void dispose() {
    SemesterSelection.code.removeListener(_loadAttendance);
    super.dispose();
  }

  Future<void> reload() => _loadAttendance();

  Future<void> _loadAttendance() async {
    final prefs = await SharedPreferences.getInstance();
    final selectedSemester = prefs.getString('flex_selected_sync_semester');
    final snapshot = await AttendanceStorage.load(selectedSemester);
    if (!mounted) {
      return;
    }

    setState(() {
      _snapshot = snapshot;
      _isLoading = false;
    });
  }

  void _openCourse(AttendanceCourse course) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => CourseAttendanceScreen(course: course)));
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final hasData = _snapshot != null && _snapshot!.courses.isNotEmpty;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadAttendance,
                color: t.accent,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  children: [
                    PageHeader(
                      title: 'Attendance',
                      subtitle: [
                        if ((_snapshot?.semester?.name.trim() ?? '').isNotEmpty) _snapshot!.semester!.name.trim(),
                        '80% needed to sit the final',
                      ].join(' · '),
                    ),
                    if (!hasData) ...[
                      const SizedBox(height: 96),
                      const _EmptyAttendanceState(),
                    ] else ...[
                      const SizedBox(height: 24),
                      _Overview(snapshot: _snapshot!),
                      const SizedBox(height: 20),
                      Text(
                        'Your courses',
                        style: TextStyle(color: t.ink, fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                      ),
                      const SizedBox(height: 2),
                      Text('Closest to the limit first. Tap one to see every lecture.', style: TextStyle(color: t.muted, fontSize: 13)),
                      const SizedBox(height: 12),
                      _CourseSheet(
                        courses: _snapshot!.courses,
                        onOpen: _openCourse,
                      ),
                    ],
                  ],
                ),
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
        border = d ? AppPalette.dBorder : AppPalette.border,
        accent = AppPalette.accent(d),
        danger = d ? AppPalette.dDanger : AppPalette.danger,
        dangerSoft = d ? AppPalette.dDangerSoft : AppPalette.dangerSoft,
        warning = d ? AppPalette.dWarning : AppPalette.warning,
        warningSoft = d ? AppPalette.dWarningSoft : AppPalette.warningSoft,
        success = d ? AppPalette.dSuccess : AppPalette.success,
        successSoft = d ? AppPalette.dSuccessSoft : AppPalette.successSoft;

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, surface, border, accent, danger, dangerSoft, warning, warningSoft, success, successSoft;
}

class _Overview extends StatelessWidget {
  const _Overview({required this.snapshot});

  final AttendanceSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final withLectures = snapshot.courses.where((c) => c.totalLectures > 0).toList();
    final String big;
    final String note;
    var care = false;
    if (withLectures.isEmpty) {
      big = 'No lectures yet';
      note = 'Your courses will show here once lectures are marked';
    } else {
      final statuses = [for (final c in withLectures) CourseBunkStatus.calculate(c)];
      final below = statuses.where((s) => s.isBelow80).toList();
      if (below.isNotEmpty) {
        care = true;
        final worst = below.reduce((a, b) => a.minConsecutiveToAttend >= b.minConsecutiveToAttend ? a : b);
        big = below.length == 1 ? 'Not right now' : 'No, ${below.length} courses are short';
        final n = worst.minConsecutiveToAttend;
        note = 'Attend the next $n ${n == 1 ? 'class' : 'classes'} of ${worst.course.displayTitle} to get back above 80%';
      } else {
        final closest = statuses.reduce((a, b) => a.maxMissable <= b.maxMissable ? a : b);
        final n = closest.maxMissable;
        care = n == 0;
        big = n == 0 ? 'Not without falling short' : (n == 1 ? '1 absence left' : '$n absences left');
        note = n == 0
            ? "You're right at 80% in ${closest.course.displayTitle}"
            : 'In ${closest.course.displayTitle}, your closest course';
      }
    }

    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Can I miss a class?', style: TextStyle(color: HeroCard.sub, fontSize: 13)),
          const SizedBox(height: 6),
          Text(
            big,
            style: TextStyle(color: care ? HeroCard.care : HeroCard.fg, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.15),
          ),
          const SizedBox(height: 6),
          Text(note, style: TextStyle(color: HeroCard.sub, fontSize: 13, height: 1.4)),
        ],
      ),
    );
  }
}

class _CourseSheet extends StatelessWidget {
  const _CourseSheet({required this.courses, required this.onOpen});

  final List<AttendanceCourse> courses;
  final ValueChanged<AttendanceCourse> onOpen;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    // Closest to the 80% limit first; courses with no lectures last.
    int rank(AttendanceCourse c) {
      if (c.totalLectures == 0) return 1 << 20;
      final s = CourseBunkStatus.calculate(c);
      return s.isBelow80 ? -s.minConsecutiveToAttend : s.maxMissable;
    }
    final sorted = [...courses]..sort((a, b) => rank(a).compareTo(rank(b)));
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < sorted.length; i++) ...[
            if (i > 0) Divider(height: 1, color: t.border),
            _CourseRow(course: sorted[i], onTap: () => onOpen(sorted[i])),
          ],
        ],
      ),
    );
  }
}

/// Status tone, short status and full advice for a course, shared by the list and the course page.
(Color, String, String) _courseStatus(_Tones t, AttendanceCourse course) {
  final status = CourseBunkStatus.calculate(course);
  if (course.totalLectures == 0) {
    return (t.muted, 'No lectures yet', 'No lectures recorded yet');
  }
  final pct = '${course.attendancePercentage.toStringAsFixed(1)}%';
  if (status.isBelow80) {
    final n = status.minConsecutiveToAttend;
    return (t.danger, '$pct · short, attend the next $n', 'Attend the next $n ${n == 1 ? 'class' : 'classes'} to get back above 80%');
  }
  if (status.maxMissable == 0) {
    return (t.warning, "$pct · at the limit", "You're right at the limit. Don't miss the next class.");
  }
  final n = status.maxMissable;
  if (n == 1) return (t.warning, '$pct · careful', 'You can miss 1 more class and stay above 80%');
  return (t.success, '$pct · safe', 'You can miss $n more classes and stay above 80%');
}

class _CourseRow extends StatelessWidget {
  const _CourseRow({required this.course, required this.onTap});

  final AttendanceCourse course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final hasLectures = course.totalLectures > 0;
    final status = CourseBunkStatus.calculate(course);
    final (tone, note, _) = _courseStatus(t, course);
    final left = hasLectures && !status.isBelow80 ? status.maxMissable : 0;

    return Semantics(
      button: true,
      label: '${course.displayTitle}, ${hasLectures ? '$left absences left, $note' : note}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.displayTitle,
                      style: TextStyle(color: t.ink, fontSize: 15, fontWeight: FontWeight.w600, height: 1.25),
                    ),
                    const SizedBox(height: 3),
                    Text(note, style: TextStyle(color: tone, fontSize: 12, fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (hasLectures)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$left',
                      style: TextStyle(
                        color: tone == t.success ? t.ink : tone,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(left == 1 ? 'absence left' : 'absences left', style: TextStyle(color: t.muted, fontSize: 11)),
                  ],
                ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: t.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full page of one subject's attendance, opened from the course list.
class CourseAttendanceScreen extends StatelessWidget {
  const CourseAttendanceScreen({super.key, required this.course});

  final AttendanceCourse course;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final hasLectures = course.totalLectures > 0;
    final (tone, _, advice) = _courseStatus(t, course);
    final lectures = course.rows.reversed.toList();

    Widget count(String label, int value, Color fg, Color bg) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$value', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: fg)),
              Text(label, style: TextStyle(fontSize: 12, color: fg)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text(
          course.displayTitle,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink),
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          if (course.subtitle != null) ...[
            Text(course.subtitle!, style: TextStyle(fontSize: 13, color: t.muted)),
            const SizedBox(height: 16),
          ],
          HeroCard(
            child: Row(
              children: [
                ProgressRing(
                  value: hasLectures ? course.attendedCount / course.totalLectures : 0,
                  color: tone == t.muted ? HeroCard.fg : HeroCard.care,
                  track: HeroCard.track,
                  size: 104,
                  stroke: 4,
                  child: Text(
                    hasLectures ? '${course.attendancePercentage.toStringAsFixed(0)}%' : '—',
                    style: const TextStyle(color: HeroCard.fg, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.8),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        advice,
                        style: TextStyle(
                          color: tone == t.muted ? HeroCard.fg : HeroCard.care,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${course.attendedCount} of ${course.totalLectures} lectures attended',
                        style: TextStyle(color: HeroCard.sub, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              count('Present', course.presentCount, t.success, t.successSoft),
              const SizedBox(width: 8),
              count('Late', course.lateCount, t.warning, t.warningSoft),
              const SizedBox(width: 8),
              count('Absent', course.absentCount, t.danger, t.dangerSoft),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text('Lectures', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: t.ink)),
              ),
              if (lectures.isNotEmpty) Text('Newest first', style: TextStyle(fontSize: 13, color: t.muted)),
            ],
          ),
          const SizedBox(height: 12),
          if (lectures.isEmpty)
            Text('No lectures recorded for this course yet.', style: TextStyle(color: t.muted, fontSize: 13))
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < lectures.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: t.border),
                    _LectureTile(row: lectures[i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _LectureTile extends StatelessWidget {
  const _LectureTile({required this.row});

  final AttendanceRow row;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final (Color fg, Color bg) = row.isPresent
        ? (t.success, t.successSoft)
        : row.isLate
            ? (t.warning, t.warningSoft)
            : row.isAbsent
                ? (t.danger, t.dangerSoft)
                : (t.muted, t.border);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(row.lectureNo, style: TextStyle(color: t.muted, fontSize: 13)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.date, style: TextStyle(color: t.ink, fontSize: 13)),
                Text('${row.durationHours} hrs', style: TextStyle(color: t.muted, fontSize: 11)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
            child: Text(row.statusLabel, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}

class _EmptyAttendanceState extends StatelessWidget {
  const _EmptyAttendanceState();

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Column(
      children: [
        Icon(Icons.event_available_outlined, size: 40, color: t.muted),
        const SizedBox(height: 16),
        Text(
          'Your attendance shows up here',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.ink, fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          'Sync with the portal from Home to load this semester.',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.muted, fontSize: 13, height: 1.5),
        ),
      ],
    );
  }
}
